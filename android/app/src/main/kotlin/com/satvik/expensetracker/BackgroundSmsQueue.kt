package com.satvik.expensetracker

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject

object BackgroundSmsQueue {
    private const val PREFS_NAME = "khaata_bg_prefs"
    private const val KEY_QUEUE = "pending_bg_sms"
    private const val KEY_BG_ENABLED = "bg_service_enabled"
    private const val ALERT_CHANNEL_ID = "khaata_alert_channel"
    private const val ALERT_NOTIFICATION_ID = 4102

    @Volatile
    var liveListener: ((Map<String, Any>) -> Unit)? = null

    fun isBackgroundEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_BG_ENABLED, true)
    }

    fun setBackgroundEnabled(context: Context, enabled: Boolean) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_BG_ENABLED, enabled).apply()
    }

    fun enqueue(
        context: Context,
        sender: String,
        body: String,
        timestampMs: Long,
        source: String = "sms",
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }

        val obj = JSONObject().apply {
            put("smsId", "")
            put("source", source)
            put("sender", sender)
            put("body", body)
            put("timestampMs", timestampMs)
        }
        arr.put(obj)

        // Bound queue size to latest 100 messages
        val bounded = if (arr.length() > 100) {
            val next = JSONArray()
            for (i in (arr.length() - 100) until arr.length()) {
                next.put(arr.get(i))
            }
            next
        } else {
            arr
        }

        prefs.edit().putString(KEY_QUEUE, bounded.toString()).apply()
    }

    fun consumeAll(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
        prefs.edit().remove(KEY_QUEUE).apply()

        val result = mutableListOf<Map<String, Any>>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                result.add(
                    mapOf(
                        "smsId" to obj.optString("smsId", ""),
                        "source" to obj.optString("source", "sms"),
                        "sender" to obj.optString("sender", ""),
                        "body" to obj.optString("body", ""),
                        "timestampMs" to obj.optLong("timestampMs", 0L),
                    ),
                )
            }
        } catch (_: Exception) {
        }
        return result
    }

    fun looksLikeBankTransaction(body: String): Boolean {
        val lower = body.lowercase()
        if (Regex("""\b(otp|one[\s\-]?time[\s\-]?password|verification\s+code|login\s+code)\b""").containsMatchIn(lower)) {
            return false
        }
        if (Regex("""\b(failed|declined|unsuccessful|will\s+be\s+debited|is\s+due|minimum\s+due)\b""").containsMatchIn(lower)) {
            return false
        }
        val hasTxWord = Regex(
            """\b(debited|credited|spent|paid|sent|withdrawn|received|deposited|transferred|deducted|charged|purchase|using\s+your)\b""",
        ).containsMatchIn(lower)
        val hasCurrency = Regex("""(rs\.?|inr|₹)""").containsMatchIn(lower)
        return hasTxWord && hasCurrency
    }

    fun showTransactionDetectedNotification(context: Context, sender: String) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    ALERT_CHANNEL_ID,
                    "Transaction Alerts",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Alerts when a bank credit or debit SMS is caught"
                }
                nm.createNotificationChannel(channel)
            }

            val tapIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                ALERT_NOTIFICATION_ID,
                tapIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val notification = NotificationCompat.Builder(context, ALERT_CHANNEL_ID)
                .setSmallIcon(context.applicationInfo.icon)
                .setContentTitle("New transaction alert caught")
                .setContentText(
                    if (sender.isNotBlank()) "From $sender • Tap to add in Khaata" else "Tap to settle in Khaata",
                )
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            nm.notify(ALERT_NOTIFICATION_ID, notification)
        } catch (_: Exception) {
        }
    }
}

package com.satvik.expensetracker

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.satvik.expensetracker/sms"
        private const val EVENT_CHANNEL = "com.satvik.expensetracker/sms_events"
        private const val SMS_PERMISSION_REQUEST_CODE = 4091
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4092
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> {
                        result.success(hasSmsPermissions())
                    }
                    "requestPermission" -> {
                        if (hasSmsPermissions()) {
                            requestNotificationPermissionIfNeeded()
                            result.success(true)
                        } else {
                            if (pendingPermissionResult != null) {
                                result.error("ALREADY_REQUESTING", "Permission request already in progress", null)
                            } else {
                                pendingPermissionResult = result
                                val perms = mutableListOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS,
                                )
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                    perms.add(Manifest.permission.POST_NOTIFICATIONS)
                                }
                                ActivityCompat.requestPermissions(
                                    this,
                                    perms.toTypedArray(),
                                    SMS_PERMISSION_REQUEST_CODE,
                                )
                            }
                        }
                    }
                    "getRecentSms" -> {
                        if (!hasSmsPermissions()) {
                            result.success(emptyList<Map<String, Any>>())
                            return@setMethodCallHandler
                        }
                        val sinceMs = (call.argument<Number>("sinceTimestampMs"))?.toLong() ?: 0L
                        val limit = (call.argument<Number>("limit"))?.toInt() ?: 200
                        try {
                            result.success(readInboxSms(sinceMs, limit))
                        } catch (e: Exception) {
                            result.error("READ_SMS_ERROR", e.message, null)
                        }
                    }
                    "consumePendingBackgroundSms" -> {
                        result.success(BackgroundSmsQueue.consumeAll(this))
                    }
                    "startBackgroundService" -> {
                        BackgroundSmsQueue.setBackgroundEnabled(this, true)
                        requestNotificationPermissionIfNeeded()
                        try {
                            KhaataBackgroundService.start(this)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "stopBackgroundService" -> {
                        BackgroundSmsQueue.setBackgroundEnabled(this, false)
                        try {
                            KhaataBackgroundService.stop(this)
                        } catch (_: Exception) {
                        }
                        result.success(true)
                    }
                    "isBackgroundServiceEnabled" -> {
                        result.success(BackgroundSmsQueue.isBackgroundEnabled(this))
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "isNotificationAccessEnabled" -> {
                        val enabledListeners = Settings.Secure.getString(
                            contentResolver,
                            "enabled_notification_listeners",
                        ) ?: ""
                        result.success(enabledListeners.contains(packageName))
                    }
                    "openNotificationAccessSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    BackgroundSmsQueue.liveListener = { payload ->
                        runOnUiThread {
                            eventSink?.success(payload)
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    BackgroundSmsQueue.liveListener = null
                }
            })
    }

    private fun hasSmsPermissions(): Boolean {
        val readGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        val receiveGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECEIVE_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        return readGranted && receiveGranted
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    NOTIFICATION_PERMISSION_REQUEST_CODE,
                )
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERMISSION_REQUEST_CODE) {
            val readGranted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.READ_SMS,
            ) == PackageManager.PERMISSION_GRANTED
            val receiveGranted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.RECEIVE_SMS,
            ) == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(readGranted && receiveGranted)
            pendingPermissionResult = null
        }
    }

    private fun readInboxSms(sinceMs: Long, limit: Int): List<Map<String, Any>> {
        val messages = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = "${Telephony.Sms.DATE} > ?"
        val selectionArgs = arrayOf(sinceMs.toString())
        val sortOrder = "${Telephony.Sms.DATE} DESC"

        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            sortOrder,
        )?.use { cursor ->
            val idIdx = cursor.getColumnIndex(Telephony.Sms._ID)
            val addrIdx = cursor.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyIdx = cursor.getColumnIndex(Telephony.Sms.BODY)
            val dateIdx = cursor.getColumnIndex(Telephony.Sms.DATE)

            var count = 0
            while (cursor.moveToNext() && count < limit) {
                val smsId = if (idIdx >= 0) cursor.getString(idIdx) ?: "" else ""
                val sender = if (addrIdx >= 0) cursor.getString(addrIdx) ?: "" else ""
                val body = if (bodyIdx >= 0) cursor.getString(bodyIdx) ?: "" else ""
                val timestamp = if (dateIdx >= 0) cursor.getLong(dateIdx) else 0L

                if (body.isNotBlank()) {
                    messages.add(
                        mapOf(
                            "smsId" to smsId,
                            "sender" to sender,
                            "body" to body,
                            "timestampMs" to timestamp,
                        ),
                    )
                    count++
                }
            }
        }
        return messages
    }

    override fun onDestroy() {
        BackgroundSmsQueue.liveListener = null
        super.onDestroy()
    }
}

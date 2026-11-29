package com.satvik.expensetracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

class BackgroundSmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val msgs = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (msgs.isNullOrEmpty()) return

        val grouped = LinkedHashMap<String, StringBuilder>()
        var latestTimestamp = System.currentTimeMillis()
        for (sms in msgs) {
            val sender = sms.displayOriginatingAddress ?: sms.originatingAddress ?: ""
            val part = sms.displayMessageBody ?: sms.messageBody ?: ""
            grouped.getOrPut(sender) { StringBuilder() }.append(part)
            if (sms.timestampMillis > 0) {
                latestTimestamp = sms.timestampMillis
            }
        }

        val listener = BackgroundSmsQueue.liveListener
        for ((sender, bodyBuilder) in grouped) {
            val body = bodyBuilder.toString()
            if (body.isBlank()) continue

            if (listener != null) {
                listener.invoke(
                    mapOf(
                        "smsId" to "",
                        "source" to "sms",
                        "sender" to sender,
                        "body" to body,
                        "timestampMs" to latestTimestamp,
                    ),
                )
            } else {
                BackgroundSmsQueue.enqueue(context, sender, body, latestTimestamp, source = "sms")
                if (BackgroundSmsQueue.looksLikeBankTransaction(body)) {
                    BackgroundSmsQueue.showTransactionDetectedNotification(context, sender)
                }
            }
        }
    }
}

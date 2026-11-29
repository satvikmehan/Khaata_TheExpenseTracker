package com.satvik.expensetracker

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class KhaataNotificationListener : NotificationListenerService() {
    companion object {
        private val recentNotifHashes = LinkedHashMap<String, Long>()
        private val trustedPackages = setOf(
            // Email apps
            "com.google.android.gm",
            "com.microsoft.office.outlook",
            "com.samsung.android.email.provider",
            "com.yahoo.mobile.client.android.mail",
            "me.bluemail.mail",
            "com.fsck.k9",
            // UPI & Payment apps
            "com.google.android.apps.nbu.paisa.user",
            "com.phonepe.app",
            "net.one97.paytm",
            "in.org.npci.upiapp",
            "in.amazon.mShop.android.shopping",
            // Messaging / SMS apps
            "com.google.android.apps.messaging",
            "com.android.mms",
            "com.samsung.android.messaging",
            "com.oneplus.mms",
        )
        private val ignoredChatPackages = setOf(
            "com.whatsapp",
            "com.whatsapp.w4b",
            "org.telegram.messenger",
            "com.instagram.android",
            "com.facebook.orca",
            "com.snapchat.android",
            "com.discord",
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        if (ignoredChatPackages.contains(pkg)) return

        val notification = sbn.notification ?: return
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if ((notification.flags and Notification.FLAG_ONGOING_EVENT) != 0) return

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim() ?: ""
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim() ?: ""

        val bodyText = if (bigText.length > text.length) bigText else text
        val combined = listOf(title, bodyText).filter { it.isNotEmpty() }.joinToString("\n")
        if (combined.length < 10) return

        if (!BackgroundSmsQueue.looksLikeBankTransaction(combined)) return

        // Require either a known email/payment/SMS package or explicit bank account/UPI context
        val hasBankContext = Regex(
            """\b(a/c|ac|acct|account|card|bank|upi|vpa|neft|imps|rtgs|debited|credited)\b""",
            RegexOption.IGNORE_CASE,
        ).containsMatchIn(combined)
        if (!trustedPackages.contains(pkg) && !hasBankContext) return

        val dedupKey = "${sbn.key}_${combined.hashCode()}"
        val now = System.currentTimeMillis()
        synchronized(recentNotifHashes) {
            val prev = recentNotifHashes[dedupKey]
            if (prev != null && (now - prev) < 60_000L) return
            recentNotifHashes[dedupKey] = now
            if (recentNotifHashes.size > 120) {
                val firstKey = recentNotifHashes.keys.firstOrNull()
                if (firstKey != null) recentNotifHashes.remove(firstKey)
            }
        }

        val senderLabel = when {
            title.isNotEmpty() -> title
            subText.isNotEmpty() -> subText
            else -> friendlyAppName(pkg)
        }
        val postTime = if (sbn.postTime > 0) sbn.postTime else now

        val listener = BackgroundSmsQueue.liveListener
        if (listener != null) {
            listener.invoke(
                mapOf(
                    "smsId" to "",
                    "source" to "notification",
                    "sender" to senderLabel,
                    "body" to combined,
                    "timestampMs" to postTime,
                ),
            )
        } else {
            BackgroundSmsQueue.enqueue(
                this,
                sender = senderLabel,
                body = combined,
                timestampMs = postTime,
                source = "notification",
            )
        }
    }

    private fun friendlyAppName(pkg: String): String {
        return when (pkg) {
            "com.google.android.gm" -> "Gmail"
            "com.microsoft.office.outlook" -> "Outlook"
            "com.google.android.apps.nbu.paisa.user" -> "GPay"
            "com.phonepe.app" -> "PhonePe"
            "net.one97.paytm" -> "Paytm"
            else -> "Notification"
        }
    }
}

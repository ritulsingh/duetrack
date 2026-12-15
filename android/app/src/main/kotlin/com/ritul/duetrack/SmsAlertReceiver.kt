package com.ritul.duetrack

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Telephony
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject

/**
 * When a bank SMS says money left your account, shows "₹450 paid · HDFCBK,
 * tap to add it" right away. Only runs if bank SMS is turned on in the app.
 * The SMS never leaves the phone.
 */
class SmsAlertReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.duetrack.sms.on", false)) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        if (parts.isEmpty()) return
        val address = parts[0].originatingAddress ?: ""
        val body = parts.joinToString("") { it.messageBody ?: "" }
        val date = parts[0].timestampMillis.takeIf { it > 0 } ?: System.currentTimeMillis()
        if (!DEBIT.containsMatchIn(body) || NOT_SPEND.containsMatchIn(body)) return
        val amount = AMOUNT.find(body)?.groupValues?.get(1) ?: return
        val sender = address.split("-").let { if (it.size >= 2) it[1] else address }.uppercase()
        val merchant = merchantOf(body)
        // The app keeps "merchant → category" from your sheet here, so the
        // alert can offer the category you usually pick.
        val category = merchant?.let { categoryFor(prefs.getString("flutter.duetrack.merchantCats", null), it) }
        val title = if (merchant != null) "₹$amount · $merchant" else "₹$amount paid · $sender"
        show(context, address, body, date, title, category)
    }

    private fun show(context: Context, address: String, body: String, date: Long, title: String, category: String?) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Payments from bank SMS", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "A nudge to add a payment as soon as your bank texts you"
                }
            )
        }
        val id = (date % Int.MAX_VALUE).toInt()
        fun intent(save: Boolean) = Intent(context, MainActivity::class.java).apply {
            action = MainActivity.SMS_ACTION
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("address", address)
            putExtra("body", body)
            putExtra("date", date)
            putExtra("save", save)
            putExtra("nid", id)
        }
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val pending = PendingIntent.getActivity(context, id, intent(false), flags)
        val b = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFF0F766E.toInt())
            .setContentTitle(title)
            .setContentText(if (category != null) "$category? Tap Save, or tap here to change it" else "Tap to add it to your spending")
            .setContentIntent(pending)
            .setAutoCancel(true)
        if (category != null) {
            val save = PendingIntent.getActivity(context, id xor 0x5a5a, intent(true), flags)
            b.addAction(0, "Save as $category", save)
        }
        val n = b.build()
        try {
            NotificationManagerCompat.from(context).notify(id, n)
        } catch (_: SecurityException) {
            // Notifications are off for the app.
        }
    }

    companion object {
        /** Who got paid, from the usual bank SMS wordings (same rules as the app). */
        fun merchantOf(body: String): String? {
            for (p in MERCHANT) {
                for (m in p.findAll(body)) {
                    var s = m.groupValues[1].trim()
                    if (s.contains("@")) s = s.substringBefore("@")
                    s = s.replace(Regex("\\d{6,}"), "").replace(Regex("[._\\-*]+$"), "").trim()
                    val low = s.lowercase()
                    if (s.length < 2 || Regex("^(a/?c|ac|acct|account|card|your|bank|you|xx|x\\d+|\\*+\\d*)\\b").containsMatchIn(low)) continue
                    if (Regex("^\\d+$").matches(s)) continue
                    if (s.length > 32) s = s.substring(0, 32).trim()
                    return if (s == s.uppercase()) {
                        s.lowercase().split(" ").joinToString(" ") { w -> w.replaceFirstChar { it.uppercase() } }
                    } else s
                }
            }
            return null
        }

        /** The category usually picked for [merchant]: exact name first, then a close match. */
        fun categoryFor(json: String?, merchant: String): String? {
            if (json == null) return null
            val map = try { JSONObject(json) } catch (_: Exception) { return null }
            val key = merchant.lowercase().trim()
            if (map.has(key)) return map.optString(key).ifEmpty { null }
            val first = key.split(" ").firstOrNull()?.takeIf { it.length >= 4 } ?: return null
            for (k in map.keys()) if (k.split(" ").firstOrNull() == first) return map.optString(k).ifEmpty { null }
            return null
        }

        private val MERCHANT = listOf(
            Regex("upi/p2[mp]/\\d+/([A-Za-z0-9 &._\\-]+?)(?:\\s+not\\b|\\s*$|/)", RegexOption.IGNORE_CASE),
            Regex(";\\s*([A-Za-z0-9 &._\\-]+?)\\s+credited", RegexOption.IGNORE_CASE),
            Regex("\\bat\\s+([A-Za-z0-9 &._\\-*]+?)(?:\\s+on\\b|\\.\\s|,|\\s+not\\b|\\s+ref|\\s+avl|\\s+txn|\\s*$)", RegexOption.IGNORE_CASE),
            Regex("\\b(?:to|trf to|towards)\\s+([A-Za-z0-9 &._@\\-]+?)(?:\\s+on\\b|\\.\\s|,|\\s+ref|\\s+upi|\\s+not\\b|\\s+via|\\s*$)", RegexOption.IGNORE_CASE),
            Regex("\\binfo:?\\s*([A-Za-z0-9 &._\\-/]+?)(?:\\.\\s|,|\\s+avl|\\s*$)", RegexOption.IGNORE_CASE),
        )

        private const val CHANNEL = "bank_sms"
        private val DEBIT = Regex(
            "\\b(debited|spent|sent|paid|purchase|withdrawn|charged|txn of|transaction of|debit)\\b",
            RegexOption.IGNORE_CASE
        )
        private val NOT_SPEND = Regex(
            "\\b(otp|one[ -]time password|will be (debited|deducted|charged)|is due|amount due|minimum due|" +
                "total due|due date|declined|failed|reversed|refund(ed)?|cashback|collect request|requested|" +
                "auto ?pay (set|registered)|mandate)\\b",
            RegexOption.IGNORE_CASE
        )
        private val AMOUNT = Regex("(?:rs\\.?|inr|₹)\\s*([\\d,]+(?:\\.\\d{1,2})?)", RegexOption.IGNORE_CASE)
    }
}

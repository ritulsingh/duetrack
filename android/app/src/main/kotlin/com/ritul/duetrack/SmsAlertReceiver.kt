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
        show(context, address, body, date, "₹$amount paid · $sender")
    }

    private fun show(context: Context, address: String, body: String, date: Long, title: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Payments from bank SMS", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "A nudge to add a payment as soon as your bank texts you"
                }
            )
        }
        val id = (date % Int.MAX_VALUE).toInt()
        val open = Intent(context, MainActivity::class.java).apply {
            action = MainActivity.SMS_ACTION
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("address", address)
            putExtra("body", body)
            putExtra("date", date)
        }
        val pending = PendingIntent.getActivity(
            context, id, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFF0F766E.toInt())
            .setContentTitle(title)
            .setContentText("Tap to add it to your spending")
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(id, n)
        } catch (_: SecurityException) {
            // Notifications are off for the app.
        }
    }

    companion object {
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

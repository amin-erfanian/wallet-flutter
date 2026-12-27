package ir.poolato_co.app.twa

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject

/**
 * Port of SmsReaderBackgroundReceiver.java: a bank SMS that arrives, also
 * while the app is closed, is queued for the app and shown as a notification
 * that opens the messages page.
 */
class SmsReaderBackgroundReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val sms = SmsStore.readIntent(intent) ?: return
        val normalizedAddress = SmsStore.normalizeAddress(sms.address)
        if (normalizedAddress.isEmpty() || normalizedAddress !in SmsStore.trackedNumbers(context)) return

        val appContext = context.applicationContext
        // goAsync keeps the receiver alive while the Dart extractor runs
        val pendingResult = goAsync()
        SmsExtractor.extract(appContext, sms.body, SmsStore.walletContext(appContext, normalizedAddress)) { metadata ->
            try {
                handleSms(appContext, sms, metadata)
            } finally {
                pendingResult.finish()
            }
        }
    }

    private fun handleSms(context: Context, sms: IncomingSms, metadata: JSONObject?) {
        val amount = metadata?.optJSONObject("amount")

        // Same rule as the app's draft transactions: an SMS without an amount is not a
        // transaction. If the extractor could not run, queue it anyway and let the app decide.
        if (metadata != null && amount == null) return

        SmsStore.enqueue(context, sms)

        if (metadata != null && amount != null) {
            val type = if (metadata.isNull("type")) null else metadata.optString("type")
            showNotification(context, notificationText(type, amount))
        }
    }

    private fun notificationText(type: String?, amount: JSONObject): String {
        val digits = amount.optLong("value").toString()
        val grouped = digits.reversed().chunked(3).joinToString(",").reversed()
        val persian = grouped.map { if (it in '0'..'9') '\u06F0' + (it - '0') else it }.joinToString("")
        val formattedAmount = persian + " " + amount.optString("currency", "ریال")
        return when (type) {
            "income" -> "واریز مبلغ: "
            "expense" -> "برداشت مبلغ: "
            else -> "تراکنش بانکی مبلغ: "
        } + formattedAmount
    }

    private fun showNotification(context: Context, text: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, CHANNEL_NAME, NotificationManager.IMPORTANCE_DEFAULT)
            channel.description = "Shows when a new bank SMS is received."
            // does nothing when it exists
            context.getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }

        Handler(Looper.getMainLooper()).postDelayed({
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("poolato://tx-messages-list")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val notificationId = (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
            val pendingIntent = PendingIntent.getActivity(
                context,
                notificationId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val hint = "تا فراموش نکردی ثبتش کن.."
            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_notification)
                .setContentTitle(text)
                .setContentText(hint)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text + "\n" + hint))
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .build()
            try {
                NotificationManagerCompat.from(context).notify(notificationId, notification)
            } catch (_: SecurityException) {
                // the permission was taken back meanwhile
            }
        }, NOTIFICATION_DELAY_MS)
    }

    private companion object {
        const val CHANNEL_ID = "poolato_sms_reader_channel"
        const val CHANNEL_NAME = "SMS Reader"
        const val NOTIFICATION_DELAY_MS = 3000L
    }
}

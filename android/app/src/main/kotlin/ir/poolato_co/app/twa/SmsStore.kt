package ir.poolato_co.app.twa

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.provider.Telephony
import org.json.JSONArray
import org.json.JSONObject

/** One received SMS, its parts joined. */
class IncomingSms(val address: String, val body: String, val timestamp: Long)

/**
 * What the app and the background receiver share (the preferences of
 * SmsReaderPlugin.java, with the same names, so an update keeps them): the
 * numbers the wallets read, their wallets' bank info, and the queued SMS.
 */
object SmsStore {
    private const val PREF_NAME = "poolato_sms_reader_prefs"
    private const val PREF_TRACKED_NUMBERS = "tracked_numbers"
    private const val PREF_QUEUED_SMS = "queued_sms"
    private const val PREF_WALLET_CONTEXTS = "wallet_contexts"
    private const val MAX_QUEUED_SMS = 200

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    fun normalizeAddress(address: String?): String {
        if (address == null) return ""
        val trimmed = address.trim()
        var digits = trimmed.replace(Regex("[^0-9+]"), "")
        if (digits.startsWith("00")) digits = "+" + digits.substring(2)
        return digits.ifEmpty { trimmed.uppercase() }
    }

    fun readIntent(intent: Intent?): IncomingSms? {
        if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return null
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        // a malformed message leaves a null part
        val parts = messages?.filterNotNull().orEmpty()
        val first = parts.firstOrNull() ?: return null
        return IncomingSms(
            first.originatingAddress.orEmpty(),
            parts.joinToString("") { it.messageBody.orEmpty() },
            first.timestampMillis,
        )
    }

    fun trackedNumbers(context: Context): Set<String> =
        prefs(context).getStringSet(PREF_TRACKED_NUMBERS, null)?.toSet() ?: emptySet()

    fun saveTracked(context: Context, numbers: Set<String>, walletContexts: JSONObject) {
        prefs(context).edit()
            .putStringSet(PREF_TRACKED_NUMBERS, HashSet(numbers))
            .putString(PREF_WALLET_CONTEXTS, walletContexts.toString())
            .apply()
    }

    /** The JSON text of the sender's wallets (card number, ...), for the extractor. */
    fun walletContext(context: Context, normalizedAddress: String): String? = try {
        prefs(context).getString(PREF_WALLET_CONTEXTS, null)
            ?.let { JSONObject(it).optJSONObject(normalizedAddress)?.toString() }
    } catch (_: Exception) {
        null
    }

    private fun readQueue(context: Context): List<JSONObject> = try {
        val raw = JSONArray(prefs(context).getString(PREF_QUEUED_SMS, null) ?: "[]")
        (0 until raw.length()).mapNotNull { raw.optJSONObject(it) }
    } catch (_: Exception) {
        emptyList()
    }

    /** Newest first; the same message (the app and the receiver both see it) once. */
    @Synchronized
    fun enqueue(context: Context, sms: IncomingSms) {
        val normalizedAddress = normalizeAddress(sms.address)
        val body = sms.body.trim()
        if (normalizedAddress.isEmpty() || body.isEmpty()) return
        val timestamp = if (sms.timestamp in 1 until 1_000_000_000_000L) sms.timestamp * 1000 else sms.timestamp
        val key = "$normalizedAddress::$body::$timestamp"

        val queue = readQueue(context)
        if (queue.any { it.optString("key") == key }) return
        val item = JSONObject()
            .put("address", sms.address)
            .put("normalizedAddress", normalizedAddress)
            .put("body", body)
            .put("timestamp", timestamp)
            .put("key", key)
        val next = JSONArray()
        (listOf(item) + queue).take(MAX_QUEUED_SMS).forEach { next.put(it) }
        prefs(context).edit().putString(PREF_QUEUED_SMS, next.toString()).apply()
    }

    /** Takes every queued SMS out, without those whose number isn't read any more. */
    @Synchronized
    fun drain(context: Context): List<Map<String, Any>> {
        val tracked = trackedNumbers(context)
        val items = readQueue(context)
            .filter { it.optString("body").isNotEmpty() && it.optString("normalizedAddress") in tracked }
            .map {
                mapOf<String, Any>(
                    "address" to it.optString("address"),
                    "normalizedAddress" to it.optString("normalizedAddress"),
                    "body" to it.optString("body"),
                    "timestamp" to it.optLong("timestamp", System.currentTimeMillis()),
                )
            }
        prefs(context).edit().remove(PREF_QUEUED_SMS).apply()
        return items
    }
}

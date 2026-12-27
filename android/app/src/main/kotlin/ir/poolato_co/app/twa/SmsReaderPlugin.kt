package ir.poolato_co.app.twa

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import org.json.JSONObject
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Port of SmsReaderPlugin.java (Capacitor), with the same methods and
 * payloads; the Dart side is lib/plugins/sms_reader.dart.
 */
class SmsReaderPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    // Reading an inbox can take a while: off the main thread
    private lateinit var executor: ExecutorService
    private val mainHandler = Handler(Looper.getMainLooper())

    private var activityBinding: ActivityPluginBinding? = null
    private val pendingPermissionResults = mutableListOf<MethodChannel.Result>()
    private var isListening = false

    private val smsReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val sms = SmsStore.readIntent(intent) ?: return
            val normalized = SmsStore.normalizeAddress(sms.address)
            if (normalized !in SmsStore.trackedNumbers(context)) return
            SmsStore.enqueue(context, sms)
            channel.invokeMethod(
                "smsReceived",
                mapOf(
                    "address" to sms.address,
                    "normalizedAddress" to normalized,
                    "body" to sms.body,
                    "timestamp" to sms.timestamp,
                    "isTracked" to true,
                ),
            )
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        executor = Executors.newSingleThreadExecutor()
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stopListening()
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkPermissions" -> result.success(permissionStates())
            "requestPermissions" -> requestPermissions(result)
            "listConversations" -> whenGranted(Manifest.permission.READ_SMS, result) {
                inBackground(result, "Failed to read SMS inbox") {
                    mapOf("conversations" to listConversations(call.argument<Int>("limit") ?: 50))
                }
            }
            "listRecentMessages" -> whenGranted(Manifest.permission.READ_SMS, result) {
                inBackground(result, "Failed to read SMS messages") {
                    val since = call.argument<Number>("since")?.toLong() ?: 0L
                    mapOf("messages" to listRecentMessages(since, call.argument<Int>("limit") ?: 100))
                }
            }
            "startListening" -> whenGranted(Manifest.permission.RECEIVE_SMS, result) {
                startListening()
                result.success(mapOf("listening" to true))
            }
            "stopListening" -> {
                stopListening()
                result.success(mapOf("listening" to false))
            }
            "updateTrackedNumbers" -> updateTrackedNumbers(call, result)
            "drainQueuedSms" -> result.success(mapOf("messages" to SmsStore.drain(context)))
            else -> result.notImplemented()
        }
    }

    // ---- permissions

    private fun isGranted(permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    private fun permissionState(permission: String): String {
        if (isGranted(permission)) return "granted"
        val activity = activityBinding?.activity ?: return "prompt"
        return if (ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)) {
            "prompt-with-rationale"
        } else {
            "prompt"
        }
    }

    private fun permissionStates() = mapOf(
        "read" to permissionState(Manifest.permission.READ_SMS),
        "receive" to permissionState(Manifest.permission.RECEIVE_SMS),
    )

    private fun requestPermissions(result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null) {
            result.success(permissionStates())
            return
        }
        // one dialog answers every caller waiting for it
        pendingPermissionResults.add(result)
        if (pendingPermissionResults.size == 1) {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS),
                PERMISSION_REQUEST_CODE,
            )
        }
    }

    private fun answerPermissionRequests() {
        val results = pendingPermissionResults.toList()
        pendingPermissionResults.clear()
        results.forEach { it.success(permissionStates()) }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        answerPermissionRequests()
        return true
    }

    private fun whenGranted(permission: String, result: MethodChannel.Result, action: () -> Unit) {
        if (isGranted(permission)) action() else result.error("DENIED", "Permission $permission not granted", null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        // the answer can't come any more
        answerPermissionRequests()
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    // ---- the inbox

    private fun inBackground(result: MethodChannel.Result, failure: String, read: () -> Any) {
        executor.execute {
            try {
                val value = read()
                mainHandler.post { result.success(value) }
            } catch (error: Exception) {
                mainHandler.post { result.error("FAILED", failure, error.toString()) }
            }
        }
    }

    /** Newest first; [onMessage] returns false to stop. */
    private fun readInbox(since: Long, onMessage: (address: String?, body: String, timestamp: Long) -> Boolean) {
        val hasSince = since > 0
        context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            if (hasSince) "${Telephony.Sms.DATE} >= ?" else null,
            if (hasSince) arrayOf(since.toString()) else null,
            "${Telephony.Sms.DATE} DESC",
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                if (!onMessage(cursor.getString(0), cursor.getString(1).orEmpty(), cursor.getLong(2))) return
            }
        }
    }

    private fun listConversations(limit: Int): List<Map<String, Any>> {
        val conversations = LinkedHashMap<String, Map<String, Any>>()
        readInbox(0) { address, body, timestamp ->
            val normalized = SmsStore.normalizeAddress(address)
            if (normalized.isNotEmpty() && normalized !in conversations) {
                conversations[normalized] = mapOf(
                    "address" to (address ?: normalized),
                    "normalizedAddress" to normalized,
                    "displayAddress" to (address ?: normalized),
                    "lastMessage" to body,
                    "timestamp" to timestamp,
                )
            }
            conversations.size < limit
        }
        return conversations.values.toList()
    }

    private fun listRecentMessages(since: Long, limit: Int): List<Map<String, Any>> {
        val tracked = SmsStore.trackedNumbers(context)
        val messages = mutableListOf<Map<String, Any>>()
        if (tracked.isEmpty()) return messages
        readInbox(since) { address, body, timestamp ->
            val normalized = SmsStore.normalizeAddress(address)
            if (normalized in tracked) {
                messages.add(
                    mapOf(
                        "address" to address.orEmpty(),
                        "normalizedAddress" to normalized,
                        "body" to body,
                        "timestamp" to timestamp,
                    ),
                )
            }
            messages.size < limit
        }
        return messages
    }

    // ---- receiving

    private fun startListening() {
        if (isListening) return
        val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
        filter.priority = IntentFilter.SYSTEM_HIGH_PRIORITY
        // exported: the phone app sends it. Only the system may (BROADCAST_SMS).
        ContextCompat.registerReceiver(
            context,
            smsReceiver,
            filter,
            Manifest.permission.BROADCAST_SMS,
            null,
            ContextCompat.RECEIVER_EXPORTED,
        )
        isListening = true
    }

    private fun stopListening() {
        if (!isListening) return
        try {
            context.unregisterReceiver(smsReceiver)
        } catch (_: IllegalArgumentException) {
        }
        isListening = false
    }

    private fun updateTrackedNumbers(call: MethodCall, result: MethodChannel.Result) {
        val numbers = call.argument<List<Any?>>("phoneNumbers").orEmpty()
            .map { SmsStore.normalizeAddress(it?.toString()) }
            .filter { it.isNotEmpty() }
            .toSet()
        val contexts = JSONObject()
        call.argument<Map<String, Any?>>("walletContexts").orEmpty().forEach { (number, wallet) ->
            val normalized = SmsStore.normalizeAddress(number)
            if (normalized.isNotEmpty() && wallet is Map<*, *>) contexts.put(normalized, JSONObject(wallet))
        }
        SmsStore.saveTracked(context, numbers, contexts)
        result.success(mapOf("count" to numbers.size))
    }

    private companion object {
        const val CHANNEL = "poolato/sms_reader"
        const val PERMISSION_REQUEST_CODE = 7301
    }
}

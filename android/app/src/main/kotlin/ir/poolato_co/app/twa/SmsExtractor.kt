package ir.poolato_co.app.twa

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Runs the app's own SMS extractor (lib/utilities/sms_extracter) in a headless
 * Flutter engine, so background notifications extract exactly what the app
 * does. (The Capacitor app ran its JS bundle in QuickJS.) The engine loads no
 * plugins and is dropped once nothing waits for it. Main thread only.
 */
object SmsExtractor {
    private const val TAG = "SmsExtractor"
    private const val CHANNEL = "poolato/sms_extractor"
    private const val LIBRARY = "package:poolato/utilities/sms_extracter/native_entry.dart"
    private const val ENTRY_POINT = "smsExtractorMain"

    // a broadcast may keep its receiver for 10 seconds
    private const val TIMEOUT_MS = 8000L

    private class Request(val body: String, val walletContext: String?, var onResult: ((JSONObject?) -> Unit)?)

    private val handler = Handler(Looper.getMainLooper())
    private val requests = mutableListOf<Request>()
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var isReady = false

    /**
     * [onResult] gets the extractor's result (the map of extractSmsMetadata),
     * or null when the extractor could not run in time.
     */
    fun extract(context: Context, body: String, walletContext: String?, onResult: (JSONObject?) -> Unit) {
        val request = Request(body, walletContext, onResult)
        requests.add(request)
        handler.postDelayed({ finish(request, null) }, TIMEOUT_MS)
        try {
            if (engine == null) start(context.applicationContext) else if (isReady) send(request)
        } catch (error: Throwable) {
            Log.e(TAG, "Failed to start the extractor", error)
            finish(request, null)
        }
    }

    private fun start(context: Context) {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationComplete(context, null)
        val newEngine = FlutterEngine(context, null, false)
        engine = newEngine
        channel = MethodChannel(newEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "ready") {
                    result.success(null)
                    isReady = true
                    requests.toList().forEach(::send)
                } else {
                    result.notImplemented()
                }
            }
        }
        newEngine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), LIBRARY, ENTRY_POINT),
        )
    }

    private fun send(request: Request) {
        channel?.invokeMethod(
            "extract",
            mapOf("text" to request.body, "context" to request.walletContext),
            object : MethodChannel.Result {
                override fun success(result: Any?) = finish(request, parse(result))

                override fun error(code: String, message: String?, details: Any?) {
                    Log.e(TAG, "Failed to extract sms metadata: $message")
                    finish(request, null)
                }

                override fun notImplemented() = finish(request, null)
            },
        )
    }

    private fun parse(result: Any?): JSONObject? = try {
        (result as? String)?.let { JSONObject(it) }
    } catch (error: Exception) {
        Log.e(TAG, "Unreadable extractor result", error)
        null
    }

    private fun finish(request: Request, metadata: JSONObject?) {
        val onResult = request.onResult ?: return
        request.onResult = null
        requests.remove(request)
        onResult(metadata)
        // posted: an engine can't be destroyed inside its own channel's answer
        if (requests.isEmpty()) handler.post { if (requests.isEmpty()) stop() }
    }

    private fun stop() {
        channel?.setMethodCallHandler(null)
        channel = null
        isReady = false
        engine?.destroy()
        engine = null
    }
}

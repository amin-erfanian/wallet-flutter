package ir.poolato_co.app.twa

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedWriter
import java.io.ByteArrayInputStream
import java.io.File

/**
 * Reads what the Capacitor (Vue) version of this app saved: IndexedDB `walletDB` and localStorage of
 * the WebView's https://localhost origin. It is only readable from a page of that origin, so a WebView
 * that is never shown opens an empty one, runs [EXPORT_SCRIPT] in it and writes the answers to a file,
 * a JSON object per line:
 *   {"type":"localStorage","data":{key: value}}
 *   {"type":"stores","stores":[name]}             (no walletDB: an empty list)
 *   {"type":"records","store":name,"records":[…]} (up to 500 each)
 *   {"type":"done","counts":{store: count}}
 * modules/legacy_import/legacy_import.dart reads it. Nothing of the old data is changed or removed.
 */
class LegacyImportPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private val main = Handler(Looper.getMainLooper())
    private var export: Export? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "poolato/legacy_import")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        export?.close()
        export = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // not while an answer (done / skipped) is saved: it runs once
            "isNeeded" -> result.success(prefs().getString(KEY_STATE, null) == null && hasLegacyData())
            "export" -> {
                export?.close()
                export = Export(result).also { it.start() }
            }
            "setState" -> {
                // commit, not apply: the import must never run again over newer data
                val saved = prefs().edit().putString(KEY_STATE, call.arguments as String).commit()
                exportFile().delete()
                if (saved) result.success(null) else result.error("legacy_state", "Could not save the state", null)
            }
            "clear" -> {
                clearLegacyData()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun prefs() = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    private fun webViewDir() = File(context.applicationInfo.dataDir, "app_webview")

    // readable by this app only, and not part of Android's backups
    private fun exportFile() = File(context.noBackupFilesDir, "legacy-export.ndjson")

    // Default/IndexedDB/https_localhost_0.indexeddb.leveldb, without Default/ in old WebViews
    private fun hasLegacyData(): Boolean =
        webViewDir().walkTopDown().maxDepth(4).any { it.isDirectory && it.name.startsWith("https_localhost") }

    /** The user deleted their data: the copy the old version left goes too. */
    private fun clearLegacyData() {
        if (!webViewDir().exists()) return
        try {
            WebStorage.getInstance().deleteAllData()
        } catch (_: Throwable) {
            // no WebView on this device: the files below are all there is
        }
        webViewDir().walkTopDown().maxDepth(3)
            .filter { it.isDirectory && it.name in LEGACY_DIRS }
            .toList()
            .forEach { it.deleteRecursively() }
    }

    private inner class Export(private val result: MethodChannel.Result) {
        private var webView: WebView? = null
        private var writer: BufferedWriter? = null
        private var attempt = 0
        private var isClosed = false
        private val onTimeout = Runnable { attemptFailed(attempt, "timeout") }

        fun start() = nextAttempt()

        /**
         * First as inline HTML with the old origin as its base: no request is made, so the old app's
         * service worker (it answers every navigation with the old app) has no part in it. If that
         * WebView doesn't let such a page read the storage, as a real page of the origin.
         */
        @SuppressLint("SetJavaScriptEnabled")
        private fun nextAttempt() {
            attempt++
            val current = attempt
            try {
                destroyWebView()
                writer?.close()
                writer = exportFile().bufferedWriter()
                webView = WebView(context).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    @Suppress("DEPRECATION")
                    settings.databaseEnabled = true
                    // the page has nothing to load, and the old app must not reach its server
                    settings.blockNetworkLoads = true
                    addJavascriptInterface(Bridge(current), "PoolatoLegacy")
                    webViewClient = object : WebViewClient() {
                        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest) =
                            WebResourceResponse(
                                "text/html", "utf-8",
                                ByteArrayInputStream((if (request.isForMainFrame) PAGE else "").toByteArray()),
                            )

                        override fun onPageFinished(view: WebView, url: String?) {
                            view.evaluateJavascript(EXPORT_SCRIPT, null)
                        }
                    }
                    if (current == 1) loadDataWithBaseURL("$ORIGIN/", PAGE, "text/html", "utf-8", null)
                    else loadUrl("$ORIGIN/poolato-legacy-export.html")
                }
                restartTimer()
            } catch (error: Throwable) {
                // e.g. the device's WebView is missing or being updated
                attemptFailed(current, error.javaClass.simpleName)
            }
        }

        private fun restartTimer() {
            main.removeCallbacks(onTimeout)
            main.postDelayed(onTimeout, TIMEOUT_MS)
        }

        private fun attemptFailed(from: Int, reason: String) {
            if (isClosed || from != attempt) return
            if (attempt < MAX_ATTEMPTS) return nextAttempt()
            close()
            exportFile().delete()
            result.error("legacy_export", reason, null)
        }

        private fun finished() {
            if (isClosed) return
            close()
            result.success(exportFile().absolutePath)
        }

        fun close() {
            isClosed = true
            main.removeCallbacks(onTimeout)
            destroyWebView()
            try {
                writer?.close()
            } catch (_: Exception) {
            }
            writer = null
        }

        private fun destroyWebView() {
            webView?.apply {
                stopLoading()
                removeJavascriptInterface("PoolatoLegacy")
                destroy()
            }
            webView = null
        }

        /** What the script calls; on the main thread, in the order of the calls. */
        private inner class Bridge(private val from: Int) {
            private fun onMain(action: () -> Unit) = main.post {
                if (isClosed || from != attempt) return@post
                try {
                    action()
                } catch (error: Exception) {
                    // e.g. the storage is full
                    attemptFailed(from, error.javaClass.simpleName)
                }
            }

            @JavascriptInterface
            fun line(json: String) {
                onMain {
                    writer?.write(json)
                    writer?.write("\n")
                    restartTimer()
                }
            }

            @JavascriptInterface
            fun done() {
                onMain {
                    writer?.close()
                    writer = null
                    finished()
                }
            }

            @JavascriptInterface
            fun fail(reason: String) {
                onMain { attemptFailed(from, reason) }
            }
        }
    }

    private companion object {
        const val PREF_NAME = "poolato_legacy_import"
        const val KEY_STATE = "state"
        const val ORIGIN = "https://localhost"
        const val PAGE = "<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body></body></html>"
        const val MAX_ATTEMPTS = 2
        // since the last sign of life
        const val TIMEOUT_MS = 45_000L
        val LEGACY_DIRS = setOf("IndexedDB", "Local Storage", "Service Worker", "Session Storage")

        // Plain ES5: the device's WebView may be old. The open has no version, so it takes the
        // database as it is; when there is none, the one it would create is aborted.
        const val EXPORT_SCRIPT = """
(function () {
  if (window.__poolatoLegacyExport) return;
  window.__poolatoLegacyExport = true;
  var bridge = window.PoolatoLegacy;
  function fail(error) {
    bridge.fail(String((error && error.name) || 'unknown'));
  }
  function line(value) {
    bridge.line(JSON.stringify(value));
  }
  try {
    if (window.location.origin !== 'https://localhost') return bridge.fail('origin');
    var data = {};
    for (var i = 0; i < localStorage.length; i++) {
      var key = localStorage.key(i);
      data[key] = localStorage.getItem(key);
    }
    line({ type: 'localStorage', data: data });

    var isMissing = false;
    var request = indexedDB.open('walletDB');
    request.onupgradeneeded = function () {
      isMissing = true;
      request.transaction.abort();
    };
    request.onerror = function (event) {
      if (!isMissing) return fail(request.error);
      event.preventDefault();
      line({ type: 'stores', stores: [] });
      line({ type: 'done', counts: {} });
      bridge.done();
    };
    request.onsuccess = function () {
      try {
        readStores(request.result);
      } catch (error) {
        fail(error);
      }
    };
  } catch (error) {
    fail(error);
  }

  function readStores(db) {
    var stores = Array.prototype.slice.call(db.objectStoreNames);
    var counts = {};
    line({ type: 'stores', stores: stores });
    function finish() {
      line({ type: 'done', counts: counts });
      db.close();
      bridge.done();
    }
    if (!stores.length) return finish();
    // one transaction: everything as of the same moment
    var transaction = db.transaction(stores, 'readonly');
    transaction.onabort = function () {
      fail(transaction.error);
    };
    function readStore(index) {
      if (index === stores.length) return finish();
      var name = stores[index];
      var store = transaction.objectStore(name);
      counts[name] = 0;
      function readPage(range) {
        var page = store.getAll(range, 500);
        page.onsuccess = function () {
          try {
            var records = page.result;
            if (records.length) {
              counts[name] += records.length;
              line({ type: 'records', store: name, records: records });
            }
            if (records.length < 500) return readStore(index + 1);
            var last = records[records.length - 1][store.keyPath];
            readPage(IDBKeyRange.lowerBound(last, true));
          } catch (error) {
            fail(error);
          }
        };
      }
      readPage(null);
    }
    readStore(0);
  }
})();
"""
    }
}

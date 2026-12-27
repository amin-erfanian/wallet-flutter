package ir.poolato_co.app.twa

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Port of LocalBackupStoragePlugin.java (Capacitor), with the same methods and
 * payloads; the Dart side is lib/plugins/local_backup_storage.dart.
 *
 * Stores local backup files in a user selected folder using the Storage Access
 * Framework: the user picks a folder once and Android grants a persistent
 * read/write permission on it, so no broad storage permission is required.
 *
 * documentsPath and ensureStoragePermission stand in for @capacitor/filesystem:
 * the public Documents folder needs a permission up to Android 10.
 */
class LocalBackupStoragePlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private lateinit var executor: ExecutorService
    private val mainHandler = Handler(Looper.getMainLooper())

    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPick: MethodChannel.Result? = null
    private val pendingPermissionResults = mutableListOf<MethodChannel.Result>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        executor = Executors.newSingleThreadExecutor()
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickDirectory" -> pickDirectory(result)
            "hasDirectoryAccess" -> {
                val uri = call.argument<String>("uri")
                result.success(mapOf("granted" to (uri != null && hasPersistedPermission(Uri.parse(uri)))))
            }
            "writeFile" -> {
                val uri = call.argument<String>("uri")
                val name = call.argument<String>("name")
                val data = call.argument<String>("data")
                if (uri == null || name == null || data == null) {
                    result.error("FAILED", "uri, name and data are required", null)
                } else {
                    inBackground(result, "Failed to write file") { writeFile(Uri.parse(uri), name, data) }
                }
            }
            "listFiles" -> withUri(call, result, "Failed to list files", ::listFiles)
            "readFile" -> withUri(call, result, "Failed to read file", ::readFile)
            "deleteFile" -> withUri(call, result, "Failed to delete file") { uri ->
                check(DocumentsContract.deleteDocument(context.contentResolver, uri)) { "Not deleted" }
                emptyMap<String, Any>()
            }
            "documentsPath" -> result.success(
                mapOf(
                    "path" to Environment
                        .getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
                        .absolutePath,
                ),
            )
            "ensureStoragePermission" -> ensureStoragePermission(result)
            else -> result.notImplemented()
        }
    }

    private fun withUri(
        call: MethodCall,
        result: MethodChannel.Result,
        failure: String,
        action: (Uri) -> Map<String, Any?>,
    ) {
        val uri = call.argument<String>("uri")
        if (uri == null) {
            result.error("FAILED", "uri is required", null)
        } else {
            inBackground(result, failure) { action(Uri.parse(uri)) }
        }
    }

    private fun inBackground(result: MethodChannel.Result, failure: String, action: () -> Map<String, Any?>) {
        executor.execute {
            try {
                val value = action()
                mainHandler.post { result.success(value) }
            } catch (error: Exception) {
                mainHandler.post { result.error("FAILED", failure, error.toString()) }
            }
        }
    }

    // ---- picking the folder

    /** Opens the system folder picker and persists read/write permission on the selected folder. */
    private fun pickDirectory(result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null || pendingPick != null) {
            result.error("FAILED", "The folder picker can't be opened now", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
        )
        pendingPick = result
        try {
            activity.startActivityForResult(intent, PICK_REQUEST_CODE)
        } catch (error: ActivityNotFoundException) {
            pendingPick = null
            result.error("FAILED", "This device has no folder picker", error.toString())
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_REQUEST_CODE) return false
        val result = pendingPick ?: return true
        pendingPick = null

        val treeUri = data?.data
        if (resultCode != Activity.RESULT_OK || treeUri == null) {
            result.error("CANCELLED", "No directory selected", null)
            return true
        }
        try {
            context.contentResolver.takePersistableUriPermission(
                treeUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (error: SecurityException) {
            result.error("FAILED", "Failed to persist directory permission", error.toString())
            return true
        }
        result.success(mapOf("uri" to treeUri.toString(), "path" to readablePath(treeUri)))
        return true
    }

    private fun hasPersistedPermission(treeUri: Uri) = context.contentResolver.persistedUriPermissions.any {
        it.uri == treeUri && it.isReadPermission && it.isWritePermission
    }

    /** Converts a tree uri like "primary:Documents/Poolato" to "storage/Documents/Poolato". */
    private fun readablePath(treeUri: Uri): String {
        val parts = DocumentsContract.getTreeDocumentId(treeUri).split(":", limit = 2)
        val volume = if (parts[0] == "primary") "storage" else parts[0]
        val path = parts.getOrElse(1) { "" }
        return if (path.isEmpty()) volume else "$volume/$path"
    }

    // ---- files of the picked folder

    private fun writeFile(treeUri: Uri, name: String, data: String): Map<String, Any?> {
        val resolver = context.contentResolver
        val parentUri =
            DocumentsContract.buildDocumentUriUsingTree(treeUri, DocumentsContract.getTreeDocumentId(treeUri))
        val fileUri = checkNotNull(DocumentsContract.createDocument(resolver, parentUri, MIME_TYPE, name)) {
            "Failed to create file"
        }
        val bytes = data.toByteArray()
        checkNotNull(resolver.openOutputStream(fileUri, "w")) { "Cannot open output stream" }.use { it.write(bytes) }
        return mapOf(
            "uri" to fileUri.toString(),
            "name" to name,
            "size" to bytes.size,
            "modifiedAt" to System.currentTimeMillis(),
        )
    }

    private fun listFiles(treeUri: Uri): Map<String, Any?> {
        val files = mutableListOf<Map<String, Any?>>()
        context.contentResolver.query(
            DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, DocumentsContract.getTreeDocumentId(treeUri)),
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_SIZE,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
            ),
            null,
            null,
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                if (cursor.getString(4) == DocumentsContract.Document.MIME_TYPE_DIR) continue
                files.add(
                    mapOf(
                        "uri" to DocumentsContract.buildDocumentUriUsingTree(treeUri, cursor.getString(0)).toString(),
                        "name" to cursor.getString(1),
                        "size" to cursor.getLong(2),
                        "modifiedAt" to cursor.getLong(3),
                    ),
                )
            }
        }
        return mapOf("files" to files)
    }

    private fun readFile(uri: Uri): Map<String, Any?> {
        val input = checkNotNull(context.contentResolver.openInputStream(uri)) { "Cannot open input stream" }
        return mapOf("data" to input.bufferedReader().use { it.readText() })
    }

    // ---- the public Documents folder

    private fun hasStoragePermission() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ||
        STORAGE_PERMISSIONS.all {
            ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
        }

    private fun ensureStoragePermission(result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (hasStoragePermission() || activity == null) {
            result.success(mapOf("granted" to hasStoragePermission()))
            return
        }
        // one dialog answers every caller waiting for it
        pendingPermissionResults.add(result)
        if (pendingPermissionResults.size == 1) {
            ActivityCompat.requestPermissions(activity, STORAGE_PERMISSIONS, PERMISSION_REQUEST_CODE)
        }
    }

    private fun answerPermissionRequests() {
        val results = pendingPermissionResults.toList()
        pendingPermissionResults.clear()
        results.forEach { it.success(mapOf("granted" to hasStoragePermission())) }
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

    // ---- the activity

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    override fun onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges()
        // the answers can't come any more
        pendingPick?.error("CANCELLED", "No directory selected", null)
        pendingPick = null
        answerPermissionRequests()
    }

    private companion object {
        const val CHANNEL = "poolato/local_backup_storage"
        const val MIME_TYPE = "application/json"
        const val PICK_REQUEST_CODE = 7302
        const val PERMISSION_REQUEST_CODE = 7303
        val STORAGE_PERMISSIONS =
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE)
    }
}

package ir.poolato_co.app.twa

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// FlutterFragmentActivity: local_auth (biometric unlock) needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(SmsReaderPlugin())
        flutterEngine.plugins.add(LocalBackupStoragePlugin())
        flutterEngine.plugins.add(LegacyImportPlugin())
    }
}

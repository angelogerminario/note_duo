package com.angelogerminario.noteduo

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity: the vault lock's fingerprint prompt (local_auth) needs one.
class MainActivity : FlutterFragmentActivity() {
    // A folder as a vault (VaultAccess.kt): made with the activity, before it starts.
    private val vaultAccess = VaultAccess(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "noteduo/vault_access")
            .setMethodCallHandler(vaultAccess::handle)
    }
}

package com.dompetq.dompetq

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val securityChannel = "com.dompetq.dompetq/security"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            securityChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDeviceSecure" -> {
                    val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    result.success(keyguard.isDeviceSecure)
                }

                "openSecuritySettings" -> {
                    val opened = openSettingsIntent(Settings.ACTION_SECURITY_SETTINGS) ||
                        openSettingsIntent(Settings.ACTION_SETTINGS)
                    result.success(opened)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun openSettingsIntent(action: String): Boolean {
        return try {
            val intent = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}

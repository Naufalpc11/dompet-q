package com.dompetq.dompetq

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val securityChannel = "com.dompetq.dompetq/security"
    private val nativePrefsName = "dompetq_native_prefs"
    private val keyPrivacyEnabled = "privacy_screen_enabled"

    private var privacyOverlay: View? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Ensure privacy overlay view is ready to show synchronously on onPause.
        privacyOverlay = buildPrivacyOverlay()
    }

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

                "setPrivacyScreenEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    getSharedPreferences(nativePrefsName, Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean(keyPrivacyEnabled, enabled)
                        .apply()
                    if (!enabled) {
                        runOnUiThread { hidePrivacyOverlay() }
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onPause() {
        if (isPrivacyScreenEnabled()) {
            showPrivacyOverlay()
        }
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        hidePrivacyOverlay()
    }

    private fun isPrivacyScreenEnabled(): Boolean {
        return getSharedPreferences(nativePrefsName, Context.MODE_PRIVATE)
            .getBoolean(keyPrivacyEnabled, false)
    }

    private fun showPrivacyOverlay() {
        val root = window?.decorView as? ViewGroup ?: return
        val overlay = privacyOverlay ?: buildPrivacyOverlay().also { privacyOverlay = it }
        if (overlay.parent == null) {
            root.addView(
                overlay,
                FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                ),
            )
        }
        overlay.visibility = View.VISIBLE
        overlay.bringToFront()
    }

    private fun hidePrivacyOverlay() {
        privacyOverlay?.visibility = View.GONE
    }

    private fun buildPrivacyOverlay(): View {
        val density = resources.displayMetrics.density
        val iconSize = (92 * density).toInt()
        val gap = (16 * density).toInt()
        val cornerRadius = 22f * density

        val container = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#0F766E"))
            isClickable = true
            isFocusable = true
            visibility = View.GONE
        }

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        val iconView = ImageView(this).apply {
            setImageResource(R.mipmap.ic_launcher)
            scaleType = ImageView.ScaleType.CENTER_CROP
            clipToOutline = true
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                this.cornerRadius = cornerRadius
                setColor(Color.parseColor("#0B524D"))
            }
        }

        val labelView = TextView(this).apply {
            text = "DompetQ"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            letterSpacing = -0.02f
            gravity = Gravity.CENTER
        }

        column.addView(iconView, LinearLayout.LayoutParams(iconSize, iconSize))
        column.addView(
            labelView,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = gap },
        )

        container.addView(
            column,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ),
        )

        return container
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

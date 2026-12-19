package com.infinoralabs.ankora

import android.app.PictureInPictureParams
import android.os.Bundle
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // true while the in-app DApp browser is open: leaving the app with Home
    // turns it into a picture-in-picture window (like Chrome).
    private var browserMode = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Wallet screens must not appear in screenshots, screen recordings,
        // casting or the recent-apps preview.
        secure(true)
        super.onCreate(savedInstanceState)
    }

    private fun secure(on: Boolean) {
        if (on) {
            window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ankora/window").setMethodCallHandler { call, result ->
            when (call.method) {
                "browserMode" -> {
                    val on = call.arguments as? Boolean ?: false
                    browserMode = on
                    // web pages are not wallet secrets: allow PiP / screenshots there,
                    // back to secure as soon as the browser closes
                    secure(!on)
                    result.success(null)
                }
                "enterPip" -> result.success(enterPip())
                else -> result.notImplemented()
            }
        }
    }

    private fun enterPip(): Boolean = try {
        enterPictureInPictureMode(PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build())
    } catch (e: Exception) {
        false
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (browserMode) enterPip()
    }
}

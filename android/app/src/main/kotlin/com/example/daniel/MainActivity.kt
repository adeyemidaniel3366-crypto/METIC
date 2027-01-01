package com.example.daniel

import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Translucent background mode: show the real phone wallpaper
        // behind the app window, optionally frosted with blur-behind.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "metic/translucent_window")
            .setMethodCallHandler { call, result ->
                if (call.method == "apply") {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val blur = call.argument<Double>("blur") ?: 0.0
                    applyTranslucent(enabled, blur)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun applyTranslucent(enabled: Boolean, blurSigma: Double) {
        if (enabled) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WALLPAPER)
            window.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val wm = getSystemService(WindowManager::class.java)
                if (blurSigma > 0 && wm?.isCrossWindowBlurEnabled == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
                    val density = resources.displayMetrics.density
                    window.attributes = window.attributes.apply {
                        blurBehindRadius = (blurSigma * density).toInt()
                    }
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
                }
            }
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SHOW_WALLPAPER)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                window.clearFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
            }
            window.setBackgroundDrawable(null)
        }
    }
}

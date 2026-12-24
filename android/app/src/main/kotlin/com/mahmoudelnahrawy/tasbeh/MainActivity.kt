package com.mahmoudelnahrawy.tasbeh

import android.content.ClipData
import android.content.Intent
import android.os.Build
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import com.ryanheise.audioservice.AudioServiceActivity
import java.io.File

open class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Optional class exists only in src/debug. Register on this activity's
        // actual (possibly audio_service-owned) engine, never a separate engine.
        val tasmeePlugin = try {
            Class.forName("com.mahmoudelnahrawy.tasbeh.TasmeeDebugPlugin")
                .asSubclass(FlutterPlugin::class.java)
        } catch (_: ClassNotFoundException) {
            null
        }
        if (tasmeePlugin != null && !flutterEngine.plugins.has(tasmeePlugin)) {
            flutterEngine.plugins.add(tasmeePlugin.getDeclaredConstructor().newInstance())
        }

        // Radio Wi-Fi-only policy source. Registered with the main
        // application engine only; the Tasbeeh overlay engine never
        // reaches this path.
        RadioNetworkPlugin(this).attach(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tasbeh/radio_display",
        ).setMethodCallHandler { call, result ->
            if (call.method != "setDisplayMode") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val arguments = call.arguments as? Map<*, *>
            val immersive = arguments?.get("immersive") as? Boolean ?: false
            val keepScreenOn = arguments?.get("keepScreenOn") as? Boolean ?: false
            runOnUiThread {
                setRadioDisplayMode(immersive, keepScreenOn)
                result.success(null)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tasbeh/focus_mode",
        ).setMethodCallHandler { call, result ->
            if (call.method != "setKeepScreenOn") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val enabled = call.arguments as? Boolean ?: false
            runOnUiThread {
                if (enabled) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "maab/share",
        ).setMethodCallHandler { call, result ->
            if (call.method == "shareAyahImage") {
                val png = call.argument<ByteArray>("png")
                if (png == null || png.isEmpty() || png.size > 10 * 1024 * 1024) {
                    result.error("invalid_image", "Invalid share image", null)
                    return@setMethodCallHandler
                }
                try {
                    val directory = File(cacheDir, "quran-share").apply { mkdirs() }
                    val cutoff = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
                    directory.listFiles()?.filter { it.lastModified() < cutoff }
                        ?.forEach { it.delete() }
                    val image = File.createTempFile("maab-ayah-", ".png", directory)
                    image.writeBytes(png)
                    val uri = FileProvider.getUriForFile(this, "${packageName}.quran-share", image)
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri("Maab Quran", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(intent, null))
                    result.success(null)
                } catch (error: Exception) {
                    result.error("image_share_failed", error.message, null)
                }
                return@setMethodCallHandler
            }
            if (call.method != "shareText") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val text = call.argument<String>("text")
            if (text.isNullOrBlank()) {
                result.error("invalid_text", "Share text is empty", null)
                return@setMethodCallHandler
            }
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            startActivity(Intent.createChooser(intent, null))
            result.success(null)
        }
    }

    @Suppress("DEPRECATION")
    private fun setRadioDisplayMode(immersive: Boolean, keepScreenOn: Boolean) {
        if (keepScreenOn) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let { controller ->
                if (immersive) {
                    controller.hide(WindowInsets.Type.systemBars())
                    controller.systemBarsBehavior =
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                } else {
                    controller.show(WindowInsets.Type.systemBars())
                }
            }
            return
        }

        window.decorView.systemUiVisibility = if (immersive) {
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        } else {
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        }
    }
}

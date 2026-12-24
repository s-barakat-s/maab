package com.mahmoudelnahrawy.tasbeh

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Compiled exclusively from src/debug; no recording service or network calls. */
class TasmeeDebugPlugin : FlutterPlugin, ActivityAware, PluginRegistry.RequestPermissionsResultListener {
    private var activityBinding: ActivityPluginBinding? = null
    private val activity: Activity get() = checkNotNull(activityBinding?.activity) { "Tasmee activity is detached" }
    private val filesDir: File get() = activity.filesDir
    private val cacheDir: File get() = activity.cacheDir
    private val main = Handler(Looper.getMainLooper())
    private var messengerId = 0
    private fun runOnUiThread(action: () -> Unit) { main.post(action) }
    private fun checkSelfPermission(permission: String) = activity.checkSelfPermission(permission)
    private fun requestPermissions(permissions: Array<String>, code: Int) = activity.requestPermissions(permissions, code)
    private val lifecycle = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityPaused(owner: Activity) { if (owner === activityBinding?.activity) cancelCapture() }
        override fun onActivityCreated(owner: Activity, state: Bundle?) {}
        override fun onActivityStarted(owner: Activity) {}
        override fun onActivityResumed(owner: Activity) {}
        override fun onActivityStopped(owner: Activity) {}
        override fun onActivitySaveInstanceState(owner: Activity, state: Bundle) {}
        override fun onActivityDestroyed(owner: Activity) {}
    }
    private val worker = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null
    private var recorder: AudioRecord? = null
    private var captureThread: Thread? = null
    private var pcm: File? = null
    @Volatile private var capturing = false
    @Volatile private var captureError: String? = null
    @Volatile private var inferenceRunning = false
    @Volatile private var destroyed = false
    private var capturedModel = "whisper"

    private external fun nativeTranscribe(model: String, pcm: String, timings: LongArray): ByteArray

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        messengerId = System.identityHashCode(binding.binaryMessenger)
        Log.d("MaabTasmee", "registered channel=maab/debug_tasmee messenger=$messengerId")
        channel = MethodChannel(binding.binaryMessenger, "maab/debug_tasmee").also {
            it.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "permission" -> {
                            Log.d("MaabTasmee", "permission messenger=$messengerId activity=${activity.javaClass.simpleName}")
                            if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                                result.success(true)
                            } else if (permissionResult != null) {
                                result.error("busy", "Permission request pending", null)
                            } else {
                                permissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 7201)
                            }
                        }
                        "start" -> { startCapture(call.argument<String>("model") ?: "whisper"); result.success(null) }
                        "stopAndTranscribe" -> finishCapture(result)
                        "cancel" -> { cancelCapture(); result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    if (permissionResult === result) permissionResult = null
                    cancelCapture()
                    result.error("tasmee", e.message, null)
                }
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != 7201) return false
        val pending = permissionResult ?: return false
        permissionResult = null
        val index = permissions.indexOf(Manifest.permission.RECORD_AUDIO)
        val granted = index >= 0 && grantResults.getOrNull(index) == PackageManager.PERMISSION_GRANTED
        Log.d("MaabTasmee", "permission callback messenger=$messengerId granted=$granted")
        pending.success(granted)
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
        binding.activity.application.registerActivityLifecycleCallbacks(lifecycle)
        File(cacheDir, "tasmee").apply { mkdirs(); listFiles()?.forEach { it.delete() } }
        Log.d("MaabTasmee", "attached messenger=$messengerId activity=${activity.javaClass.simpleName}")
    }

    private fun detachActivity() {
        cancelCapture()
        permissionResult?.success(false); permissionResult = null
        activityBinding?.let {
            it.removeRequestPermissionsResultListener(this)
            it.activity.application.unregisterActivityLifecycleCallbacks(lifecycle)
        }
        activityBinding = null
    }

    override fun onDetachedFromActivityForConfigChanges() = detachActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivity() = detachActivity()

    private fun startCapture(selectedModel: String) {
        check(!inferenceRunning && recorder == null) { "A session is already active" }
        check(checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) { "Microphone permission required" }
        check(selectedModel == "whisper" || selectedModel == "nvidia") { "Unknown Tasmee model" }
        if (selectedModel == "nvidia") {
            NvidiaTasmeeEngine(activity).verifyInstalled(File(filesDir, "tasmee/nvidia"), hashes = false)
        } else {
            val model = File(filesDir, "tasmee/ggml-tiny-ar-quran-q5_0.bin")
            check(model.isFile && model.length() == 29875721L) { "Install the external Q5_0 model with tool/tasmee/push_model.py first" }
        }
        capturedModel = selectedModel
        val minimum = AudioRecord.getMinBufferSize(16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        check(minimum > 0) { "16 kHz mono PCM recording unavailable" }
        val audio = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, 16000,
            AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(minimum, 8192))
        if (audio.state != AudioRecord.STATE_INITIALIZED) { audio.release(); error("AudioRecord initialization failed") }
        recorder = audio
        val file = File.createTempFile("recitation-", ".pcm", File(cacheDir, "tasmee"))
        pcm = file
        captureError = null
        audio.startRecording()
        check(audio.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "Microphone did not start" }
        capturing = true
        captureThread = Thread({
            try {
                FileOutputStream(file).use { output ->
                    val buffer = ByteArray(8192)
                    var total = 0
                    while (capturing && total < 16000 * 2 * 60) {
                        val count = audio.read(buffer, 0, minOf(buffer.size, 16000 * 2 * 60 - total))
                        if (count < 0) { if (capturing) error("AudioRecord read failed: $count"); break }
                        if (count == 0) continue
                        output.write(buffer, 0, count); total += count
                    }
                }
            } catch (e: Exception) { captureError = e.message ?: "Capture failed" }
            finally { capturing = false; runCatching { audio.stop() } }
        }, "tasmee-pcm").also { it.start() }
    }

    private fun stopRecorder(): File? {
        capturing = false
        recorder?.let { runCatching { it.stop() } }
        captureThread?.join(2000)
        check(captureThread?.isAlive != true) { "Capture thread did not stop" }
        captureThread = null
        recorder?.release(); recorder = null
        return pcm.also { pcm = null }
    }

    private fun finishCapture(result: MethodChannel.Result) {
        check(!inferenceRunning) { "Inference already running" }
        val file = stopRecorder() ?: error("No recording")
        val captureFailure = captureError
        if (captureFailure != null || file.length() < 32000) {
            file.delete(); error(captureFailure ?: "Record at least one second")
        }
        val selectedModel = capturedModel
        val modelDirectory = filesDir
        val nvidia = if (selectedModel == "nvidia") NvidiaTasmeeEngine(activity.applicationContext) else null
        inferenceRunning = true
        worker.execute {
            try {
                val payload: Map<String, Any>
                if (nvidia != null) {
                    val directory = File(modelDirectory, "tasmee/nvidia")
                    nvidia.verifyInstalled(directory, hashes = true)
                    payload = nvidia.transcribe(directory, file)
                } else {
                    val model = File(modelDirectory, "tasmee/ggml-tiny-ar-quran-q5_0.bin")
                    val digest = MessageDigest.getInstance("SHA-256")
                    model.inputStream().use { input ->
                        val buffer = ByteArray(65536)
                        while (true) { val count = input.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
                    }
                    check(digest.digest().joinToString("") { "%02x".format(it) } ==
                        "3c739c6e19e72d61cbe3f130a4340f4f1a4d6d4732f7f25b985ecccee75b9df9") { "Model SHA-256 mismatch" }
                    System.loadLibrary("maab_tasmee")
                    val timings = LongArray(2)
                    val raw = String(nativeTranscribe(model.absolutePath, file.absolutePath, timings), Charsets.UTF_8)
                    payload = mapOf("text" to raw, "model" to "whisper", "loadMs" to timings[0], "inferenceMs" to timings[1])
                }
                runOnUiThread { if (!destroyed) result.success(payload) }
            } catch (e: Throwable) {
                runOnUiThread { if (!destroyed) result.error("inference", e.message, null) }
            } finally { file.delete(); inferenceRunning = false }
        }
    }

    private fun cancelCapture() {
        runCatching { stopRecorder()?.delete() }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        destroyed = true; detachActivity()
        channel?.setMethodCallHandler(null); channel = null; worker.shutdown()
    }
}

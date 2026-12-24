package com.mahmoudelnahrawy.tasbeh

import android.content.Context
import android.os.SystemClock
import com.k2fsa.sherpa.onnx.FeatureConfig
import com.k2fsa.sherpa.onnx.OfflineModelConfig
import com.k2fsa.sherpa.onnx.OfflineRecognizer
import com.k2fsa.sherpa.onnx.OfflineRecognizerConfig
import com.k2fsa.sherpa.onnx.OfflineTransducerModelConfig
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest

/** Exact pinned export only. Takes PCM and model paths, never Quran text. */
internal class NvidiaTasmeeEngine(context: Context) {
    private val manifest = JSONObject(context.assets.open("tasmee/nvidia-export.json").bufferedReader().use { it.readText() })

    fun verifyInstalled(directory: File, hashes: Boolean) {
        val files = manifest.getJSONArray("files")
        for (i in 0 until files.length()) {
            val spec = files.getJSONObject(i)
            val file = File(directory, spec.getString("name"))
            check(file.isFile && file.length() == spec.getLong("size")) {
                "Install NVIDIA with python tool/tasmee/push_model.py --model nvidia (${file.name})"
            }
            if (hashes) {
                val digest = MessageDigest.getInstance("SHA-256")
                file.inputStream().use { input ->
                    val buffer = ByteArray(65536)
                    while (true) { val count = input.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
                }
                check(digest.digest().joinToString("") { "%02x".format(it) } == spec.getString("sha256")) {
                    "NVIDIA artifact checksum mismatch: ${file.name}"
                }
            }
        }
    }

    fun transcribe(directory: File, pcm: File): Map<String, Any> {
        val bytes = pcm.readBytes()
        check(bytes.size in 32000..1920000 && bytes.size % 2 == 0) { "Invalid 16 kHz mono PCM" }
        val shorts = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val samples = FloatArray(shorts.remaining()) { shorts.get().toFloat() / 32768.0f }
        val config = OfflineRecognizerConfig(
            featConfig = FeatureConfig(sampleRate = 16000, featureDim = 80, dither = 0.0f),
            modelConfig = OfflineModelConfig(
                transducer = OfflineTransducerModelConfig(
                    encoder = File(directory, "encoder.int8.onnx").absolutePath,
                    decoder = File(directory, "decoder.int8.onnx").absolutePath,
                    joiner = File(directory, "joiner.int8.onnx").absolutePath),
                tokens = File(directory, "tokens.txt").absolutePath,
                modelType = "nemo_transducer", provider = "cpu", numThreads = 1, debug = false),
            decodingMethod = "greedy_search")
        System.loadLibrary("sherpa-onnx-jni")
        val loadStarted = SystemClock.elapsedRealtime()
        val recognizer = OfflineRecognizer(config = config)
        val loadMs = SystemClock.elapsedRealtime() - loadStarted
        try {
            val stream = recognizer.createStream()
            try {
                val inferenceStarted = SystemClock.elapsedRealtime()
                stream.acceptWaveform(samples, 16000)
                recognizer.decode(stream)
                val raw = recognizer.getResult(stream).text
                val inferenceMs = SystemClock.elapsedRealtime() - inferenceStarted
                return mapOf("text" to raw, "model" to "nvidia", "loadMs" to loadMs, "inferenceMs" to inferenceMs)
            } finally { stream.release() }
        } finally { recognizer.release() }
    }
}

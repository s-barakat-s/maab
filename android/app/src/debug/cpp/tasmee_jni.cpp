#include <jni.h>
#include <whisper.h>
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

extern "C" JNIEXPORT jbyteArray JNICALL
Java_com_mahmoudelnahrawy_tasbeh_TasmeeDebugPlugin_nativeTranscribe(
        JNIEnv *env, jobject, jstring model_path, jstring pcm_path, jlongArray timings) {
    try {
        auto read_string = [env](jstring value) {
            const char *chars = env->GetStringUTFChars(value, nullptr);
            if (!chars) throw std::runtime_error("Cannot read path");
            std::string result(chars); env->ReleaseStringUTFChars(value, chars); return result;
        };
        const auto model = read_string(model_path), pcm = read_string(pcm_path);
        std::ifstream file(pcm, std::ios::binary | std::ios::ate);
        if (!file) throw std::runtime_error("PCM unavailable");
        const auto size = static_cast<size_t>(file.tellg());
        if (size < 32000 || size > 1920000 || size % 2) throw std::runtime_error("Invalid 16 kHz PCM length");
        std::vector<uint8_t> bytes(size); file.seekg(0);
        if (!file.read(reinterpret_cast<char *>(bytes.data()), size)) throw std::runtime_error("PCM read failed");
        std::vector<float> samples(size / 2);
        for (size_t i = 0; i < samples.size(); ++i) {
            const auto value = static_cast<int16_t>(bytes[2*i] | (static_cast<uint16_t>(bytes[2*i+1]) << 8));
            samples[i] = static_cast<float>(value) / 32768.0f;
        }
        auto config = whisper_context_default_params(); config.use_gpu = false;
        const auto load_started = std::chrono::steady_clock::now();
        std::unique_ptr<whisper_context, decltype(&whisper_free)> ctx(
            whisper_init_from_file_with_params(model.c_str(), config), whisper_free);
        const auto load_finished = std::chrono::steady_clock::now();
        if (!ctx) throw std::runtime_error("Q5_0 model load failed");
        if (whisper_model_n_audio_state(ctx.get()) != 384 || whisper_model_n_vocab(ctx.get()) != 51865)
            throw std::runtime_error("Expected multilingual tiny checkpoint");
        auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        params.n_threads = 4;
        params.language = "ar";
        params.translate = false;
        params.no_context = true;
        params.no_timestamps = true;
        params.print_progress = false; params.print_realtime = false;
        params.print_timestamps = false; params.print_special = false;
        params.initial_prompt = nullptr; params.prompt_tokens = nullptr; params.prompt_n_tokens = 0;
        params.temperature = 0; params.temperature_inc = 0;
        // This API accepts only model/audio paths. No expected Quran text enters inference.
        const auto inference_started = std::chrono::steady_clock::now();
        if (whisper_full(ctx.get(), params, samples.data(), static_cast<int>(samples.size())) != 0)
            throw std::runtime_error("Local transcription failed");
        const auto inference_finished = std::chrono::steady_clock::now();
        const jlong elapsed[2] = {
            std::chrono::duration_cast<std::chrono::milliseconds>(load_finished - load_started).count(),
            std::chrono::duration_cast<std::chrono::milliseconds>(inference_finished - inference_started).count()
        };
        if (!timings || env->GetArrayLength(timings) != 2) throw std::runtime_error("Expected load/inference timing pair");
        env->SetLongArrayRegion(timings, 0, 2, elapsed);
        std::string text;
        for (int i = 0; i < whisper_full_n_segments(ctx.get()); ++i)
            text += whisper_full_get_segment_text(ctx.get(), i);
        auto output = env->NewByteArray(static_cast<jsize>(text.size()));
        if (output) env->SetByteArrayRegion(output, 0, static_cast<jsize>(text.size()), reinterpret_cast<const jbyte *>(text.data()));
        return output;
    } catch (const std::exception &e) {
        env->ThrowNew(env->FindClass("java/lang/IllegalStateException"), e.what());
        return nullptr;
    }
}

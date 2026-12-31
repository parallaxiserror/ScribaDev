#include <whisper.h>
#include <ggml-backend.h>
#include <algorithm>
#include <cstring>
#include <cstdint>
#include <thread>
#include <filesystem>
#include <fstream>
#include <mutex>
#ifdef _WIN32
#include <windows.h>
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

// Small, versioned C ABI over whisper.cpp. File management, preprocessing,
// decoding policy, speaker attribution and presentation stay in Blood.
API int scriba_whisper_v1(const char *cuda_path) noexcept {
    try {
#if defined(SCRIBA_CUDA)
        static std::once_flag initialized;
        if (cuda_path && *cuda_path)
            std::call_once(initialized, [=] {
                // The Blood loader already holds the app-local image. Only take
                // another reference to that same module. Avoid ANSI path loss.
                const auto path = std::filesystem::u8path(cuda_path);
                const auto loaded = GetModuleHandleW(path.c_str());
                if (loaded && loaded == GetModuleHandleW(L"ggml-cuda.dll"))
                    ggml_backend_load("ggml-cuda.dll");
            });
#else
        (void)cuda_path;
#endif
        for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
            auto dev = ggml_backend_dev_get(i);
            auto type = ggml_backend_dev_type(dev);
            if (type != GGML_BACKEND_DEVICE_TYPE_GPU && type != GGML_BACKEND_DEVICE_TYPE_IGPU) continue;
            const char *name = ggml_backend_reg_name(ggml_backend_dev_backend_reg(dev));
            if (std::strcmp(name, "CUDA") == 0) return 1;
            if (std::strcmp(name, "Metal") == 0 || std::strcmp(name, "METAL") == 0) return 2;
        }
    } catch (...) {}
    return 0;
}

API int scriba_vram_mb() noexcept {
    for (size_t i = 0; i < ggml_backend_dev_count(); ++i) {
        auto dev = ggml_backend_dev_get(i);
        if (ggml_backend_dev_type(dev) != GGML_BACKEND_DEVICE_TYPE_GPU) continue;
        if (std::strcmp(ggml_backend_reg_name(ggml_backend_dev_backend_reg(dev)), "CUDA")) continue;
        size_t available = 0, total = 0;
        ggml_backend_dev_memory(dev, &available, &total);
        return int(total / 1048576);
    }
    return 0;
}

API int scriba_cores() noexcept { return int(std::thread::hardware_concurrency()); }

API whisper_context *scriba_open(const char *path, int gpu) noexcept {
    try {
        auto p = whisper_context_default_params();
        p.use_gpu = gpu != 0;
        if (!path || !*path) return nullptr;
        std::ifstream file(std::filesystem::u8path(path), std::ios::binary);
        if (!file) return nullptr;
        whisper_model_loader loader{};
        loader.context = &file;
        loader.read = [](void *ptr, void *data, size_t size) -> size_t {
            auto &in = *static_cast<std::ifstream *>(ptr);
            in.read(static_cast<char *>(data), static_cast<std::streamsize>(size));
            return static_cast<size_t>(in.gcount());
        };
        loader.eof = [](void *ptr) { return static_cast<std::ifstream *>(ptr)->eof(); };
        loader.close = [](void *ptr) { static_cast<std::ifstream *>(ptr)->close(); };
        return whisper_init_with_params(&loader, p);
    } catch (...) { return nullptr; }
}

API void scriba_close(whisper_context *model) noexcept { whisper_free(model); }

API int scriba_infer(whisper_context *model, const float *samples, int count,
                     int threads, int beam, const char *language, const char *prompt,
                     const char *vad, float threshold, int silence) noexcept {
    if (!model || !samples || count <= 0 || threads < 1 || beam < 1 || beam > 8) return -1;
    try {
        if (*language && strcmp(language, "auto") && whisper_lang_id(language) < 0) return -1;
        auto p = whisper_full_default_params(beam == 1 ? WHISPER_SAMPLING_GREEDY : WHISPER_SAMPLING_BEAM_SEARCH);
        p.n_threads = threads;
        p.beam_search.beam_size = beam;
        if (beam == 1) p.greedy.best_of = 1;
        p.language = *language ? language : "auto";
        p.initial_prompt = *prompt ? prompt : nullptr;
        p.no_context = true;
        p.print_progress = p.print_realtime = p.print_timestamps = p.print_special = false;
        if (*vad) {
            p.vad = true;
            p.vad_model_path = vad;
            if (threshold > 0) p.vad_params.threshold = std::min(1.f, threshold);
            if (silence > 0) p.vad_params.min_silence_duration_ms = silence;
        }
        if (whisper_full(model, p, samples, count)) return -1;
        return whisper_full_n_segments(model);
    } catch (...) { return -1; }
}

API int scriba_segment(whisper_context *model, int index, int64_t *t0, int64_t *t1,
                       char *out, int cap) noexcept {
    if (!model || index < 0 || index >= whisper_full_n_segments(model) || cap < 0) return -1;
    *t0 = whisper_full_get_segment_t0(model, index);
    *t1 = whisper_full_get_segment_t1(model, index);
    const auto *text = whisper_full_get_segment_text(model, index);
    const size_t n = std::strlen(text);
    if (n > size_t(cap)) return -1;
    std::memcpy(out, text, n);
    return int(n);
}

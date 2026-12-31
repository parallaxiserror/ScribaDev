#include "../../native/speech_archive.hpp"
#include "../../native/speech_archive_write.hpp"

#ifdef _WIN32
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

using scriba::archive::Reader;

API Reader *scriba_codec_open(const char *path, int flac, uint64_t *hz, uint64_t *channels,
                              uint64_t *frames) noexcept {
    try {
        auto reader = std::make_unique<Reader>(path, flac != 0);
        *hz = reader->format.rate;
        *channels = reader->format.channels;
        *frames = reader->format.frames;
        return reader.release();
    } catch (...) { return nullptr; }
}
API int64_t scriba_codec_read(Reader *reader, char *dest, int64_t n) noexcept {
    try { return reader->read(dest,n); } catch (...) { return -1; }
}
API void scriba_codec_close(Reader *reader) noexcept { delete reader; }

API uint64_t scriba_codec_encode(const char *src, const char *dest, int flac) noexcept {
    try { return scriba::archive::encodeRecording(src,dest,flac != 0); }
    catch (...) { return 0; }
}

API int scriba_codec_split(const char *source, const char *a, const char *b, int flac,
                           double offset, double *left, double *right) noexcept {
    try {
        const auto result = scriba::archive::splitRecording(source,a,b,flac != 0,offset);
        *left = double(result.pivot) / result.source.rate;
        *right = double(result.source.frames - result.pivot) / result.source.rate;
        return 1;
    } catch (...) { return 0; }
}

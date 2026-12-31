#include "../../native/diarization_core.hpp"
#include <cstring>

#ifdef _WIN32
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

namespace {
struct Api {
#define SCRIBA_BIND(method, name) static constexpr auto method = &SherpaOnnx##name
    SCRIBA_BIND(version, GetVersionStr);
    SCRIBA_BIND(create, CreateOfflineSpeakerDiarization);
    SCRIBA_BIND(destroy, DestroyOfflineSpeakerDiarization);
    SCRIBA_BIND(rate, OfflineSpeakerDiarizationGetSampleRate);
    SCRIBA_BIND(configure, OfflineSpeakerDiarizationSetConfig);
    SCRIBA_BIND(process, OfflineSpeakerDiarizationProcess);
    SCRIBA_BIND(freeResult, OfflineSpeakerDiarizationDestroyResult);
    SCRIBA_BIND(segments, OfflineSpeakerDiarizationResultSortByStartTime);
    SCRIBA_BIND(freeSegments, OfflineSpeakerDiarizationDestroySegment);
    SCRIBA_BIND(segmentCount, OfflineSpeakerDiarizationResultGetNumSegments);
    SCRIBA_BIND(speakerCount, OfflineSpeakerDiarizationResultGetNumSpeakers);
    SCRIBA_BIND(extractor, CreateSpeakerEmbeddingExtractor);
    SCRIBA_BIND(freeExtractor, DestroySpeakerEmbeddingExtractor);
    SCRIBA_BIND(dimension, SpeakerEmbeddingExtractorDim);
    SCRIBA_BIND(stream, SpeakerEmbeddingExtractorCreateStream);
    SCRIBA_BIND(freeStream, DestroyOnlineStream);
    SCRIBA_BIND(accept, OnlineStreamAcceptWaveform);
    SCRIBA_BIND(finish, OnlineStreamInputFinished);
    SCRIBA_BIND(ready, SpeakerEmbeddingExtractorIsReady);
    SCRIBA_BIND(compute, SpeakerEmbeddingExtractorComputeEmbedding);
    SCRIBA_BIND(freeEmbedding, SpeakerEmbeddingExtractorDestroyEmbedding);
#undef SCRIBA_BIND
};
struct Options { int speakers, minSpeakers, maxSpeakers, threads, chunkSeconds; };
using Batch = scriba::acoustic::VoiceBatch;
}

API Batch *scriba_diarize(const float *audio, int n, double offset, int speakers, int low,
                          int high, int chunk, const char *segment, const char *embedding) noexcept {
    if (!audio || n < 1 || !segment || !embedding) return nullptr;
    try {
        if (std::strcmp(Api::version(),"1.13.8")) return nullptr;
        Options settings{speakers,low,high,2,chunk};
        return new Batch(scriba::acoustic::analyze(Api{},std::span(audio,size_t(n)),offset,
                                                  settings,segment,embedding));
    } catch (...) { return nullptr; }
}
API int scriba_region(Batch *batch, int index, double *start, double *end, int *speaker) noexcept {
    if (!batch || index < 0 || size_t(index) >= batch->regions.size()) return 0;
    *start = batch->regions[index].first;
    *end = batch->regions[index].second;
    *speaker = batch->owners[index];
    return 1;
}
API int scriba_voice(Batch *batch, int owner, float *out, int limit) noexcept {
    if (!batch || owner < 0 || size_t(owner) >= batch->voices.size() || limit != 256) return 0;
    auto &v = batch->voices[owner];
    if (v.size() != 256) return 0;
    std::copy(v.begin(),v.end(),out);
    return 1;
}
API void scriba_release_voices(Batch *batch) noexcept { delete batch; }

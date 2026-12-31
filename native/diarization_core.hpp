#pragma once
#include "timeline.hpp"
#include "voices.hpp"
#include <c-api.h>
#include <map>
#include <memory>
#include <set>
#include <span>
#include <limits>

namespace scriba::acoustic {
constexpr int sampleRate = 16000;
constexpr int embeddingSize = 256;
constexpr double relinkThreshold = 0.50;

template<class T, class F> auto owned(const T* value, F destroy) {
    if (!value) throw std::runtime_error("O motor local de diarização não retornou dados.");
    return std::unique_ptr<const T, F>(value, destroy);
}

// Extract from unambiguous portions only. Keep a bounded length per speaker
// so a long monologue cannot inflate the feature matrix for enrollment.
using Interval = std::pair<int, int>;
using Regions = std::map<int, std::vector<Interval>>;
inline Regions isolatedSpeech(const SherpaOnnxOfflineSpeakerDiarizationSegment* segments, int count, int n) {
    std::map<int, std::vector<std::pair<int,int>>> events;
    for (int i = 0; i < count; ++i) {
        const auto& segment = segments[i];
        const int start = std::clamp(int(segment.start * sampleRate), 0, n);
        const int end = std::clamp(int(segment.end * sampleRate), 0, n);
        if (start >= end) continue;
        events[start].emplace_back(segment.speaker, 1);
        events[end].emplace_back(segment.speaker, -1);
    }
    Regions regions;
    std::map<int,int> active;
    int start = 0;
    for (const auto& [end, changes] : events) {
        if (active.size() == 1 && end > start)
            regions[active.begin()->first].emplace_back(start, end);
        for (auto [speaker, delta] : changes)
            if (!(active[speaker] += delta)) active.erase(speaker);
        start = end;
    }
    return regions;
}

inline Embedding embed(const auto& lib, const SherpaOnnxSpeakerEmbeddingExtractor* extractor,
                const float* input, std::vector<Interval> regions) {
    std::stable_sort(regions.begin(), regions.end(), [](auto a, auto b) {
        return a.second - a.first > b.second - b.first;
    });
    const auto stream = owned(lib.stream(extractor), lib.freeStream);
    int length = 0;
    constexpr int maxLength = sampleRate * 15;
    for (auto [start, end] : regions) {
        const int n = std::min(end - start, maxLength - length);
        if (n <= 0) break;
        lib.accept(stream.get(), sampleRate, input + start, n);
        length += n;
    }
    if (length < sampleRate / 2) return {};
    lib.finish(stream.get());
    if (!lib.ready(extractor, stream.get())) return {};
    const auto data = lib.compute(extractor, stream.get());
    if (!data) return {};
    const auto guard = owned(data, lib.freeEmbedding);
    Embedding result(data, data + embeddingSize);
    if (!std::all_of(result.begin(), result.end(), [](float v) { return std::isfinite(v); }) ||
        !(cosine(result, result) > 0)) return {};
    return result;
}

struct VoiceBatch {
    std::vector<Span> regions;
    std::vector<int> owners;
    std::vector<Embedding> voices;
    std::vector<int> weights;
    int unknown = -1;

    // Different local identities in the same block are relinked at most once
    // each to identities from earlier blocks. No prior meeting is needed.
    void add(const auto& lib, const SherpaOnnxSpeakerEmbeddingExtractor* extractor,
             const float* input, int n, double start,
             const SherpaOnnxOfflineSpeakerDiarizationResult* result) {
        const int count = lib.segmentCount(result);
        if (count < 1) return;
        const auto handle = owned(lib.segments(result), lib.freeSegments);
        const auto segments = handle.get();
        const auto available = int(voices.size());
        std::map<int,int> remap;
        std::set<int> used;
        for (auto& [speaker, spans] : isolatedSpeech(segments, count, n)) {
            auto sample = embed(lib, extractor, input, std::move(spans));
            if (sample.empty()) continue;
            double best = relinkThreshold;
            int index = -1;
            for (int i = 0; i < available; ++i) {
                if (used.contains(i)) continue;
                const auto score = cosine(sample, voices[i]);
                if (score >= best) { best = score; index = i; }
            }
            if (index < 0) {
                index = int(voices.size());
                voices.push_back(std::move(sample));
                weights.push_back(1);
            } else {
                voices[index] = combine(voices[index], weights[index], sample, 1);
                ++weights[index];
            }
            remap[speaker] = index;
            used.insert(index);
        }
        for (int i = 0; i < count; ++i) {
            const auto& s = segments[i];
            const auto end = std::min(double(s.end), double(n) / sampleRate);
            if (end <= s.start) continue;
            if (!remap.count(s.speaker)) remap[s.speaker] = unknown--;
            owners.push_back(remap.at(s.speaker));
            regions.emplace_back(start + std::max(0.f, s.start), start + end);
        }
    }

    void cap(int maxSpeakers) {
        if (maxSpeakers < 1 || int(voices.size()) <= maxSpeakers) return;
        const auto merged = reduce(voices, weights, maxSpeakers);
        for (auto& owner : owners)
            if (owner >= 0) owner = merged[owner];
    }

};

inline VoiceBatch analyze(const auto& lib, std::span<const float> samples, double offset,
                          const auto& options, const char* segmentPath, const char* embeddingPath) {
    const auto maxSpeakers = options.speakers > 0 ? options.speakers :
                             (options.maxSpeakers > 1 ? options.maxSpeakers : 0);
    const auto minSpeakers = std::min(std::max(1, options.minSpeakers),
                                      maxSpeakers > 0 ? maxSpeakers : 1000);
    // Keep a short tail with its predecessor whenever possible.
    const size_t block = options.chunkSeconds > 0 ? size_t(options.chunkSeconds) * sampleRate : samples.size();
    const bool chunked = samples.size() > block;
    const int fixed = chunked ? 0 : std::max(0, options.speakers);

    SherpaOnnxOfflineSpeakerDiarizationConfig cfg{};
    cfg.segmentation.pyannote.model = segmentPath;
    cfg.embedding.model = embeddingPath;
    cfg.segmentation.num_threads = cfg.embedding.num_threads = std::clamp(options.threads, 1, 8);
    cfg.segmentation.provider = cfg.embedding.provider = "cpu";
    cfg.clustering.num_clusters = fixed;
    cfg.clustering.threshold = .5f;
    cfg.min_duration_on = .3f;
    cfg.min_duration_off = .5f;
    const auto engine = owned(lib.create(&cfg), lib.destroy);
    const auto extractor = owned(lib.extractor(&cfg.embedding), lib.freeExtractor);
    if (lib.dimension(extractor.get()) != embeddingSize || lib.rate(engine.get()) != sampleRate)
        throw std::runtime_error("Modelo de voz incompatível com a gravação.");

    VoiceBatch meeting;
    for (size_t pos = 0; pos < samples.size();) {
        const size_t remaining = samples.size() - pos;
        const size_t length = remaining < block + sampleRate * 5 ? remaining : block;
        if (length > size_t(std::numeric_limits<int32_t>::max()))
            throw std::runtime_error("Áudio muito longo para processar sem dividir em blocos.");
        const auto input = samples.data() + pos;
        auto run = [&](int clusters) {
            if (clusters != cfg.clustering.num_clusters) {
                cfg.clustering.num_clusters = clusters;
                lib.configure(engine.get(), &cfg);
            }
            return owned(lib.process(engine.get(), input, int(length)), lib.freeResult);
        };
        auto result = run(fixed);
        const int count = lib.speakerCount(result.get());
        // Bounds in automatic mode trigger a second clustering pass only
        // when violated. Never force every speaker to occur in every chunk.
        if (!fixed && count > 0) {
            if (maxSpeakers > 0 && count > maxSpeakers) result = run(maxSpeakers);
            else if (!chunked && count < minSpeakers) result = run(minSpeakers);
        }
        meeting.add(lib, extractor.get(), input, int(length), offset + double(pos) / sampleRate, result.get());
        pos += length;
    }
    meeting.cap(maxSpeakers);
    return meeting;
}
} // namespace scriba::acoustic

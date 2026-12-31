#include "diarization.hpp"
#include "diarization_core.hpp"
#include <c-api.h>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLibrary>
#include <QMap>
#include <QSet>
#include <limits>
#include <map>
#include <memory>
#include <mutex>
#include <numeric>

namespace scriba::pure {
namespace {
using acoustic::embeddingSize;
constexpr double enrollmentThreshold = 0.55;

[[noreturn]] void fail(const QString& message) {
    throw std::runtime_error(message.toStdString());
}

const QDir& models() {
#ifdef Q_OS_MACOS
    static const QDir dir(QCoreApplication::applicationDirPath() + "/../Resources/models/diarization");
#else
    static const QDir dir(QCoreApplication::applicationDirPath() + "/models/diarization");
#endif
    return dir;
}
const auto voiceName = QStringLiteral("wespeaker_en_voxceleb_resnet34_LM.onnx");
const auto segmentationName = QStringLiteral("model.onnx");

void verifyModel(const QString& name, const QByteArray& expected) {
    const auto path = models().filePath(name);
    const QFileInfo info(path);
    if (!info.isFile() || !info.isReadable()) fail("Modelo de diarização ausente: " + name);
    // Hash once per model revision. The settings panel and worker may check
    // the same files concurrently.
    static std::mutex mutex;
    static QMap<QString, std::pair<qint64, QDateTime>> verified;
    const auto stamp = std::make_pair(info.size(), info.lastModified());
    const std::lock_guard guard(mutex);
    if (verified.value(path) == stamp) return;
    QFile file(path);
    QCryptographicHash hash(QCryptographicHash::Sha256);
    if (!file.open(QIODevice::ReadOnly) || !hash.addData(&file) || hash.result().toHex() != expected)
        fail("Modelo de diarização inválido: " + name);
    verified.insert(path, stamp);
}

// Delay-load both libraries by absolute path, so the remainder of the app
// still starts if an installation loses its optional diarization component.
struct Runtime {
    QLibrary ort, sherpa;

    static void open(QLibrary& library, const QString& name) {
        library.setFileName(QDir(QCoreApplication::applicationDirPath()).absoluteFilePath(name));
        library.setLoadHints(QLibrary::PreventUnloadHint);
        if (!library.load()) fail("Não foi possível abrir " + name + ": " + library.errorString());
    }
    Runtime() {
#ifdef Q_OS_MACOS
        open(ort, "../Frameworks/libonnxruntime.dylib");
        open(sherpa, "../Frameworks/libsherpa-onnx-c-api.dylib");
#else
        open(ort, "onnxruntime.dll");
        open(sherpa, "sherpa-onnx-c-api.dll");
#endif
    }

    template<class F> F symbol(const char* name) {
        const auto address = sherpa.resolve(name);
        if (!address) fail("API de diarização incompatível: " + QString::fromLatin1(name));
        return reinterpret_cast<F>(address);
    }
};

struct Api : Runtime {
#define SCRIBA_BIND(method, name) decltype(&SherpaOnnx##name) method = symbol<decltype(&SherpaOnnx##name)>("SherpaOnnx" #name)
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
    Api() {
        if (QByteArray(version()) != "1.13.8") fail("Versão incompatível do sherpa-onnx.");
    }
};

const Api& api() {
    verifyModel(segmentationName, "220ad67ca923bef2fa91f2390c786097bf305bceb5e261d4af67b38e938e1079");
    verifyModel(voiceName, "ce2c5db3fb2c438f1d58de35577c951bc27ea0d41ef74968de4a480a1a59e39b");
    static const Api runtime;
    return runtime;
}

struct VoiceStore {
    std::vector<Embedding> entries;
    QStringList names;
    explicit VoiceStore(const QString& profile) {
        if (profile.isEmpty()) return;
        QFile file(QDir(profile).filePath("speakers.json"));
        if (!file.open(QIODevice::ReadOnly)) return;
        const auto records = QJsonDocument::fromJson(file.readAll()).array();
        for (const auto record : records) {
            const auto person = record.toObject();
            const auto name = person["name"].toString().trimmed();
            const auto values = person["embedding"].toArray();
            if (name.isEmpty() || values.size() != embeddingSize) continue;
            Embedding vector;
            for (const auto value : values) {
                if (!value.isDouble() || !std::isfinite(float(value.toDouble()))) break;
                vector.push_back(float(value.toDouble()));
            }
            if (vector.size() != embeddingSize) continue;
            entries.push_back(std::move(vector));
            names.push_back(name);
        }
    }
};

QJsonObject apply(const acoustic::VoiceBatch& batch, std::vector<Turn>& turns, const QString& profile) {
        const auto& regions = batch.regions;
        const auto& owners = batch.owners;
        const auto& voices = batch.voices;
        std::vector<Span> remote;
        for (const auto& turn : turns)
            if (turn.speaker == "Participantes") remote.emplace_back(turn.start, turn.end);
        const auto matches = assign(remote, regions);
        std::map<int, QString> labels;
        std::vector<int> order;
        QSet<QString> reserved{"eu", "participantes"};
        for (const auto match : matches) {
            if (match < 0) continue;
            const auto owner = owners[match];
            if (labels.count(owner)) continue;
            order.push_back(owner);
            labels[owner] = QString("Participante %1").arg(order.size());
            reserved.insert(labels[owner].toCaseFolded());
        }
        const VoiceStore store(profile);
        QJsonObject json;
        for (const auto owner : order) {
            if (owner < 0) continue;
            auto& label = labels.at(owner);
            const auto& vector = voices[owner];
            const auto [index, score] = nearest(vector, store.entries);
            const auto name = index < 0 ? QString() : store.names.at(index);
            const bool automatic = !name.isEmpty() && score >= enrollmentThreshold &&
                                   !reserved.contains(name.toCaseFolded());
            if (automatic) {
                label = name;
                reserved.insert(name.toCaseFolded());
            }
            QJsonArray embedding;
            for (auto value : vector) embedding.push_back(value);
            json.insert(label, QJsonObject{{"embedding", embedding}, {"auto", automatic},
                        {"score", index < 0 ? 0. : std::round(score * 1000.) / 1000.}});
        }
        // Commit after all allocations, so a failed inference leaves the
        // original speaker labels intact and the notes can still be built.
        std::vector<std::string> replacements;
        replacements.reserve(matches.size());
        for (const auto i : matches)
            replacements.push_back(i < 0 ? std::string() : labels.at(owners[i]).toStdString());
        size_t k = 0;
        for (auto& turn : turns) {
            if (turn.speaker != "Participantes") continue;
            auto& name = replacements[k++];
            if (!name.empty()) turn.speaker.swap(name);
        }
        return json;
}
} // namespace

QString diarizationError() {
    try {
        api();
        return {};
    } catch (const std::exception& e) {
        return QString::fromUtf8(e.what());
    } catch (...) {
        return "Falha ao verificar os componentes de diarização.";
    }
}

QJsonObject diarizeRemote(const std::vector<float>& samples, double offset,
                         std::vector<Turn>& turns, const DiarizationOptions& options) {
    if (samples.empty() || std::none_of(turns.begin(), turns.end(),
            [](const Turn& t) { return t.speaker == "Participantes"; })) return {};
    const auto& lib = api();
    const auto segmentPath = models().filePath(segmentationName).toUtf8();
    const auto embeddingPath = models().filePath(voiceName).toUtf8();
    const auto batch = acoustic::analyze(lib, samples, offset, options, segmentPath.constData(), embeddingPath.constData());
    return apply(batch, turns, options.profile);
}
} // namespace scriba::pure

#pragma once

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <array>
#include <stdexcept>

namespace scriba::pure::tiny {

// Digests are part of the desktop, never taken from the download server.
// Only this fixed set of files can be installed. Bump both identifiers when
// shipping different assets, so an old client never loads the new ABI.
inline constexpr char revision[] = "api10-r1";
inline constexpr char baseUrl[] = "https://github.com/parallaxiserror/ScribaDev/releases/download/tinyasr-api10-r1/";
struct Asset {
    const char* name;
    qint64 size;
    const char* sha;
    qint64 packed = 0;
    const char* packedSha = nullptr;
    QString remote() const { return QString::fromLatin1(name)+(packed ? ".qz" : ""); }
    qint64 downloadSize() const { return packed ? packed : size; }
};

inline constexpr std::array<Asset,6> assets{{
#ifdef Q_OS_MACOS
    {"libtinyasr.dylib", 2640448, "ea2bc02e23ba8e45e2ecfba9efbeb218ff8a9daa3af402d3bfe888b95114e6b9"},
#else
    {"tinyasr.dll", 1186816, "26029e0d8dff70ded9cab27db2644fe014864a4f2126ee897042ee9a3cfedb49"},
#endif
    {"en-es-it-pt.tzf",36923569,"93d31b5893148bc52012611ad0075fd84d1b51eee5b32bac8fca39fa1c8afdf3",
        32125012,"6f8570d1475c8a39aa26243d131e65a8cbd8a34dc1d5f1f2224f2a38fd1a3e7f"},
    {"silero_vad.onnx",2204103,"f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31",
        1949708,"667188597df2616dc547c4a1ee216f613bcb6ae51685f5483210ff4f2613d68b"},
    {"tinylid.bin",4443098,"fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc",
        3853472,"162b852b2eace89e49607a28b83219b03f4960518ee08258a25b794172915f23"},
    {"LICENSE",11358,"cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"},
    {"silero.LICENSE",1095,"9cb98d261a9f2dfd347ee43b314343c68fe063ecc7f31514e24b248b1be727c6"}
}};

inline QString folder(const QString& profile) {
    return QDir(profile).absoluteFilePath(QStringLiteral("plugins/tinyasr/")+revision);
}
inline QString modelFile(const QString& dir) {
    return QDir(dir).filePath(assets[1].name);
}
inline bool validFile(const QString& dir,const Asset& asset,bool verify) {
    const QFileInfo info(dir, QString::fromLatin1(asset.name));
    if (!info.isFile() || info.isSymLink() || info.size()!=asset.size) return false;
    if (!verify) return true;
    QFile input(info.absoluteFilePath());
    QCryptographicHash hash(QCryptographicHash::Sha256);
    return input.open(QIODevice::ReadOnly) && hash.addData(&input) && hash.result().toHex()==asset.sha;
}
inline QString installed(const QString& profile,bool verify=false) {
    const auto dir=folder(profile);
    if (QFileInfo(dir).isSymLink()) return {};
    for (const auto& asset : assets)
        if (!validFile(dir,asset,verify)) return {};
    return modelFile(dir);
}
inline QString verifiedLibrary(const QString& modelPath) {
    const auto dir=QFileInfo(modelPath).absolutePath();
    if (QFileInfo(modelPath).absoluteFilePath()!=modelFile(dir) || QFileInfo(dir).isSymLink())
        throw std::runtime_error("Caminho de modelo TinyASR inválido.");
    for (const auto& asset : assets)
        if (!validFile(dir,asset,true))
            throw std::runtime_error(std::string("Arquivo TinyASR ausente ou alterado: ")+asset.name+
                ". Reinstale com scribadev components --model tinyasr.");
    return QDir(dir).filePath(assets[0].name);
}
} // namespace scriba::pure::tiny

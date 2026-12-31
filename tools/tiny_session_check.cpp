#include "speech.hpp"
#include "live_preview.hpp"
#include <QThread>
#include "tiny_plugin.hpp"
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QDateTime>
#include <QTemporaryDir>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <algorithm>
#include <future>
#include <iostream>
#include <vector>

using namespace scriba::pure;

static void check(bool ok,const char* message) {
    if (!ok) throw std::runtime_error(message);
}

// Feed the recorder's own reader two growing files. Keep a non-block-aligned
// tail and close immediately, as a user stopping in mid-sentence would do.
static void testLive(const QDir& fixture,const QString& model,SpeechOptions options,bool shortAuto) {
    QTemporaryDir rec;
    check(rec.isValid(),"live folder");
    QFile input(fixture.filePath("mic.wav"));
    check(input.open(QIODevice::ReadOnly),"live fixture");
    const auto wav=input.read(shortAuto?44+88000:input.size());
    check(wav.size()>44,"live fixture empty");
    QFile mic(rec.filePath("mic.wav")),loop(rec.filePath("loopback.wav"));
    for (auto* output:{&mic,&loop}) {
        check(output->open(QIODevice::WriteOnly),"live WAV");
        check(output->write(wav.constData(),44)==44 && output->flush(),"live header");
    }
    options.language=shortAuto?"auto":"pt";
    QElapsedTimer clock;
    clock.start();
    LivePreview preview(QDir(rec.path()),model,options,{"mic",16000,1,0},{"loopback",16000,1,0.75});
    qint64 firstPartial=-1;
    bool cliPartial=false;
    for (qsizetype pos=44;pos<wav.size();pos+=6400) {
        const qsizetype n=std::min<qsizetype>(6400,wav.size()-pos);
        for (auto* output:{&mic,&loop}) {
            if (shortAuto && output==&loop) continue;
            check(output->write(wav.constData()+pos,n)==n && output->flush(),"live data");
        }
        if (shortAuto || pos+n==wav.size()) continue;
        QThread::msleep(25);
        auto observe=[&](const auto& lines) {
            int local=0,remote=0;
            for (const auto& line:lines)
                if (line.partial) ++(line.stream=="mic"?local:remote);
            check(local<=1 && remote<=1,"duplicated live hypothesis");
            return local+remote>0;
        };
        if (observe(preview.snapshot()) && firstPartial<0) firstPartial=clock.elapsed();
        cliPartial|=observe(readLiveLines(rec.path(),options));
    }
    mic.close();
    loop.close();
    preview.finish();
    preview.finish();
    if (!preview.failure().isEmpty()) throw std::runtime_error(preview.failure().toStdString());
    const auto final=readLiveLines(rec.path(),options);
    QList<LiveLine> local,remote;
    for (const auto& line:final) {
        check(!line.partial && !line.text.isEmpty() && line.start<=line.end,"invalid live commit");
        auto& track=line.stream=="mic"?local:remote;
        if (!track.empty()) check(line.start!=track.back().start || line.text!=track.back().text,"repeated commit");
        track.append(line);
    }
    for (const auto& stream:QStringList{"mic","loopback"}) {
        check(!QFile::exists(rec.filePath(stream+".live.partial.json")),"stale live hypothesis");
        QFile json(rec.filePath(stream+".live.jsonl"));
        check(json.open(QIODevice::ReadOnly),"live history");
        check(json.readAll().endsWith("{\"done\":true}\n"),"missing done marker");
    }
    check(!local.empty(),"no live text");
    std::cout<<"live language="<<options.language.toStdString()<<" commits="<<local.size()
             <<" elapsed_ms="<<clock.elapsed()<<" first_partial_ms="<<firstPartial
             <<" last="<<local.back().text.toStdString()<<'\n';
    if (shortAuto) {
        check(remote.empty(),"silent channel generated text");
        return;
    }
    check(firstPartial>=0 && cliPartial,"missing partial before stop");
    check(local.size()==remote.size(),"missing channel");
    for (qsizetype i=0;i<local.size();++i) {
        check(local[i].text==remote[i].text,"channel mismatch");
        check(qAbs(local[i].start+0.75-remote[i].start)<0.001,"channel offset");
    }
}

// Test-only transport for the same two-track replay used by the Blood CLI.
// It cannot load an arbitrary library. LivePreview verifies all components.
static int replay(const QStringList& args) {
    const QDir dir(args[2]);
    auto metadata=[&] {
        QFile meta(dir.filePath("meta.json"));
        return meta.open(QIODevice::ReadOnly)?QJsonDocument::fromJson(meta.readAll()).object():QJsonObject{};
    };
    const auto state=metadata();
    check(state["status"].toString()=="recording","expected an active recording");
    const auto streams=state["streams"].toObject();
    auto track=[&](const QString& name) {
        return LiveSource{name,16000,1,streams[name].toObject()["offset_seconds"].toDouble()};
    };
    SpeechOptions options;
    options.language=args[4];
    options.device="cpu";
    LivePreview worker(dir,args[3],options,track("mic"),track("loopback"));
    QElapsedTimer clock;
    clock.start();
    for (;;) {
        const auto status=metadata()["status"].toString();
        if (status=="recorded" || !worker.failure().isEmpty()) break;
        check(clock.elapsed()<90000,"timed out waiting for recording to close");
        QThread::msleep(40);
    }
    worker.finish();
    if (!worker.failure().isEmpty()) throw std::runtime_error(worker.failure().toStdString());
    return 0;
}

int main(int argc,char** argv) {
    QCoreApplication app(argc,argv);
    try {
        const auto args=app.arguments();
        if (args.size()==5 && args[1]=="--stream-preview") return replay(args);
        if (args.size()!=3) return 2;
        QTemporaryDir home;
        check(home.isValid(),"temporary directory");
        const auto package=tiny::folder(home.path());
        check(QDir().mkpath(package),"plugin directory");
        for (const auto& a : tiny::assets)
            check(QFile::copy(QDir(args[2]).filePath(a.name),QDir(package).filePath(a.name)),"copy component");
        const auto path=tiny::modelFile(package);
        SpeechOptions opts;
        opts.cache=createSpeechCache();
        opts.device="cpu";
        opts.language="pt";
        QElapsedTimer clock;
        clock.start();
        std::async(std::launch::async,[&]{prepareTinySpeech(path,opts);}).get();
        std::cout<<"preload_ms="<<clock.elapsed()<<'\n';
        QByteArray reference;
        auto run=[&] {
            QTemporaryDir rec;
            check(rec.isValid(),"create recording");
            for (const auto name:{"mic.wav","meta.json"})
                check(QFile::copy(QDir(args[1]).filePath(name),rec.filePath(name)),"copy input");
            clock.restart();
            transcribe(rec.path(),path,opts);
            const auto ms=clock.nsecsElapsed()/1e6;
            QFile transcript(rec.filePath("transcript.json"));
            check(transcript.open(QIODevice::ReadOnly),"read transcript");
            auto bytes=transcript.readAll();
            check(!QJsonDocument::fromJson(bytes).array().isEmpty(),"empty transcript");
            if (reference.isEmpty()) reference=bytes;
            check(reference==bytes,"different transcript after reuse");
            return ms;
        };
        std::cout<<"first_after_preload_ms="<<run()<<'\n';
        std::vector<double> warm;
        for (int i=0;i<5;++i) warm.push_back(run());
        std::sort(warm.begin(),warm.end());
        std::cout<<"warm_ms="<<warm[2]<<" min_ms="<<warm.front()<<" max_ms="<<warm.back()<<'\n';

        testLive(QDir(args[1]),path,opts,false);
        testLive(QDir(args[1]),path,opts,true);

        // Even fixed-language sessions require all components intact. Restore
        // mtime after writing the same number of bytes to exercise change time.
        QFile file(QDir(package).filePath("tinylid.bin"));
        check(file.open(QIODevice::ReadWrite),"open private copy");
        auto stamp=file.fileTime(QFileDevice::FileModificationTime);
        auto original=file.read(1);
        auto replace=[&](char byte){
            check(file.seek(0) && file.putChar(byte) && file.flush(),"write test byte");
            check(file.setFileTime(stamp,QFileDevice::FileModificationTime),"restore modification time");
            file.close();
        };
        check(original.size()==1,"read test byte");
        replace(original.at(0)^1);
        bool rejected=false;
        try { prepareTinySpeech(path,opts); }
        catch (const std::exception&) { rejected=true; }
        check(rejected,"modified component reused");
        check(file.open(QIODevice::ReadWrite),"reopen component");
        replace(original.at(0));
        opts.language="auto";
        run();
        opts.language="pt-BR";
        run();
        std::cout<<"cache invalidation, language switch and transcript OK\n";
    } catch (const std::exception& ex) {
        std::cerr<<ex.what()<<'\n';
        return 1;
    }
}

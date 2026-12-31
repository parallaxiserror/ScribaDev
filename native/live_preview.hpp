#pragma once
#include "speech.hpp"
#include <QDir>
#include <atomic>
#include <condition_variable>
#include <mutex>
#include <thread>

namespace scriba::pure {

// A value snapshot of the WAV format. The reader never owns audio devices
// or borrows their buffers, so tests can feed it real growing WAV files.
struct LiveSource {
    QString name;
    unsigned rate = 48000, channels = 2;
    double offset = 0;
};

class LivePreview {
    mutable std::mutex mutex;
    std::condition_variable wake;
    std::atomic<bool> cancelled{false};
    QList<LiveLine> lines;
    QString error;
    QByteArray language, prompt;
    std::shared_ptr<SpeechCache> cache;
    bool vocabFix = true;
    int threads = 0;
    std::thread worker;
    void run(const QDir&, const QString&, const LiveSource&, const LiveSource&);
public:
    LivePreview(const QDir&, const QString&, const SpeechOptions&, LiveSource mic, LiveSource loop);
    ~LivePreview() { finish(); }
    // Signal only after the recorder has drained and closed both WAV writers.
    void finish() {
        cancelled.store(true);
        wake.notify_one();
        if (worker.joinable()) worker.join();
    }
    QList<LiveLine> snapshot() const {
        std::lock_guard lock(mutex);
        return lines;
    }
    QString failure() const {
        std::lock_guard lock(mutex);
        return error;
    }
};
}

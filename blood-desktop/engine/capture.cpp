// Device and sample-clock boundary only. The recording session, profiles,
// device selection, file naming, metadata and recovery are owned by Blood.
#include <cstring>
#include <memory>
#include <string>
#include <vector>
#ifdef _WIN32
#include <audiopolicy.h>
#else
#include <unistd.h>
#endif
#include "../../native/capture.hpp"
#ifdef __APPLE__
#include "../../native/mac_capture.hpp"
#define API extern "C" __attribute__((visibility("default")))
#else
#define API extern "C" __declspec(dllexport)
#endif

namespace {
using namespace scriba;

struct Inputs {
    std::vector<capture::Endpoint> items;
    Inputs() = default;
    explicit Inputs(bool output) {
#ifdef __APPLE__
        auto selector = output ? kAudioHardwarePropertyDefaultOutputDevice
                               : kAudioHardwarePropertyDefaultInputDevice;
        AudioDeviceID preferred = 0;
        mac::read(kAudioObjectSystemObject, selector, preferred);
        auto addr = mac::property(kAudioDevicePropertyStreams, output ?
            kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput);
        for (auto id : mac::objects(kAudioHardwarePropertyDevices)) {
            UInt32 size = 0;
            if (AudioObjectGetPropertyDataSize(id, &addr, 0, nullptr, &size) || !size) continue;
            auto name = mac::stringProperty(id, kAudioObjectPropertyName);
            if (!name.empty()) items.push_back({mac::uid(id), name, id == preferred});
        }
#else
        items = capture::endpoints(output);
#endif
    }
};

struct Input {
#ifdef __APPLE__
    mac::SystemTap tap;
#endif
    std::unique_ptr<CaptureWriter> writer;
#ifdef __APPLE__
    std::unique_ptr<mac::Queue> device;
#else
    std::unique_ptr<capture::Input> device;
#endif
};
}

API Inputs *scriba_inputs(int output) noexcept {
    try { return new Inputs(output != 0); } catch (...) { return nullptr; }
}
API void scriba_inputs_free(Inputs *list) noexcept { delete list; }
API int scriba_input_name(Inputs *list, int i, int id, char *out, int cap, int *preferred) noexcept {
    if (!list || i < 0 || cap < 0) return -1;
    if (size_t(i) >= list->items.size()) return 0;
    auto &item = list->items[i];
    const auto &s = id ? item.id : item.name;
    *preferred = item.preferred;
    if (s.size() >= size_t(cap)) return -1;
    memcpy(out, s.c_str(), s.size()+1);
    return int(s.size()+1);
}
API Input *scriba_input_start(Inputs *list, int index, const char *file, int output,
                              int *rate, int *channels) noexcept {
    try {
        if (!list || index < 0 || size_t(index) >= list->items.size()) return nullptr;
        auto &item = list->items[index];
        auto track = std::make_unique<Input>();
#ifdef __APPLE__
        std::string name = item.name;
        if (output) {
            mac::Owned<CFUUIDRef> uuid(CFUUIDCreate(nullptr));
            mac::Owned<CFStringRef> key(CFUUIDCreateString(nullptr,uuid.value));
            char text[64]{};
            if (!CFStringGetCString(key.value,text,sizeof text,kCFStringEncodingUTF8)) return nullptr;
            name = std::string("ScribaDev-")+text;
            track->tap.open(name,std::string("com.scribadev.")+text,item.id);
        }
        *rate = 48000;
        *channels = output ? 2 : 1;
#else
        auto format = capture::format(item.id);
        *rate = int(format.rate);
        *channels = int(format.channels);
#endif
        // An empty path selects the capture engine's meter-only mode.
        if (!file) return nullptr;
        if (*file) track->writer = std::make_unique<CaptureWriter>(file,*rate,*channels,0.,output != 0,0.5);
#ifdef __APPLE__
        track->device = std::make_unique<mac::Queue>(track->writer.get());
        track->device->open(name,*rate,*channels);
#else
        track->device = std::make_unique<capture::Input>(item.id,output != 0,*rate,*channels,track->writer.get());
#endif
        return track.release();
    } catch (...) { return nullptr; }
}
API int scriba_input_active(Input *input) noexcept { return input && input->device->active(); }
API double scriba_input_level(Input *input) noexcept {
    return input && !input->writer ? input->device->level() : 0.;
}
API int64_t scriba_input_stop(Input *input) noexcept {
    if (!input) return -1;
    std::unique_ptr<Input> owned(input);
    try {
        input->device->close();
        if (!input->writer) return 0;
        input->writer->close();
        return int64_t(input->writer->count());
    } catch (...) { return -1; }
}
// Return microphone session identities only. The Blood caller applies the
// user's application filters and decides whether a meeting is in progress.
#ifdef _WIN32
static std::vector<capture::Endpoint> activeSessions() {
    using capture::ComPtr;
    capture::Apartment apartment;
    auto enumerator = capture::enumerator();
    ComPtr<IMMDeviceCollection> endpoints;
    capture::check(enumerator->EnumAudioEndpoints(eCapture, DEVICE_STATE_ACTIVE, &endpoints),
                   "EnumAudioEndpoints");
    UINT count = 0;
    capture::check(endpoints->GetCount(&count), "GetCount");
    std::vector<capture::Endpoint> result;
    std::vector<wchar_t> path(32768);
    for (UINT i = 0; i < count; ++i) {
        ComPtr<IMMDevice> device;
        ComPtr<IAudioSessionManager2> manager;
        ComPtr<IAudioSessionEnumerator> sessions;
        int size = 0;
        // An input may disappear at any point, e.g. a disconnected headset.
        if (FAILED(endpoints->Item(i, &device)) ||
            FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_INPROC_SERVER,
                   nullptr, reinterpret_cast<void**>(manager.GetAddressOf()))) ||
            FAILED(manager->GetSessionEnumerator(&sessions)) ||
            FAILED(sessions->GetCount(&size))) continue;
        for (int j = 0; j < size; ++j) {
            ComPtr<IAudioSessionControl> session;
            ComPtr<IAudioSessionControl2> control;
            AudioSessionState state;
            DWORD pid = 0;
            if (FAILED(sessions->GetSession(j, &session)) ||
                FAILED(session->GetState(&state)) || state != AudioSessionStateActive ||
                FAILED(session.As(&control)) || FAILED(control->GetProcessId(&pid)) ||
                !pid || pid == GetCurrentProcessId()) continue;
            HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
            if (!process) continue;
            DWORD length = DWORD(path.size());
            const auto ok = QueryFullProcessImageNameW(process, 0, path.data(), &length);
            CloseHandle(process);
            if (ok && length < path.size()) {
                path[length] = 0;
                auto name = std::wcsrchr(path.data(), L'\\');
                result.push_back({std::to_string(pid), capture::utf8(name ? name+1 : path.data()), false});
            }
        }
    }
    return result;
}
#endif

API Inputs *scriba_audio_sessions() noexcept {
    try {
        auto list = std::make_unique<Inputs>();
#ifdef _WIN32
        list->items = std::async(std::launch::async, activeSessions).get();
#else
        for (const auto &entry : mac::inputs())
            if (entry.running && entry.pid != getpid())
                list->items.push_back({std::to_string(entry.pid), entry.bundle, false});
#endif
        return list.release();
    } catch (...) { return nullptr; }
}
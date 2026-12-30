# ScribaDev · Native desktop

[**Download v1.4.28-native.1 preview**](https://github.com/parallaxiserror/ScribaDev/releases/tag/v1.4.28-native.1) · [Build guide in Portuguese](docs/desktop-nativo.md) · [Validation and limitations](docs/resultado-cpp9.md) · [Português](README.md)

This fork provides a desktop app and CLI built with **C++20, Qt 6 and whisper.cpp**. The standard package ships without transcription weights and requires no Python runtime. On Windows x64, extract the entire ZIP and run `ScribaDevApp.exe`. For macOS, check the release page for available packages and see the [build instructions](docs/desktop-nativo.md#macos).

The setup wizard recommends a model based on CPU, memory and GPU. It downloads the selected model and preserves existing preferences. The default for an unconfigured profile is `large-v3-turbo`. Install the model before starting live transcription or working offline.

> **Use a separate test account.** Both apps share a profile. Review retention, audio archiving and cloud settings before opening real recordings. Obtain the required consent before recording.

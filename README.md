# ScribaDev · Desktop nativo

[**Baixar a pré-release v1.4.28-native.1**](https://github.com/parallaxiserror/ScribaDev/releases/tag/v1.4.28-native.1) · [Guia nativo](docs/desktop-nativo.md) · [Testes e limitações](docs/resultado-cpp9.md) · [English](README.en.md)

Este fork oferece o aplicativo e a CLI em **C++20, Qt 6 e whisper.cpp**. O pacote padrão não inclui pesos de transcrição nem exige Python. No Windows x64, extraia o ZIP inteiro e abra `ScribaDevApp.exe`. No macOS, consulte o [guia de compilação](docs/desktop-nativo.md#macos) e o estado dos pacotes na página da versão.

O assistente recomenda um modelo conforme a CPU, a memória e a GPU. Ele baixa o modelo escolhido e preserva a escolha existente. O padrão sem configuração é `large-v3-turbo`. Instale o modelo antes de usar a prévia ao vivo ou de trabalhar sem internet.

> **Antes de testar**, use uma conta separada. As duas versões compartilham configurações e gravações. Confira as [opções de retenção, arquivamento e nuvem](docs/desktop-nativo.md#uso-e-diagnóstico) antes de abrir dados reais. Grave somente com a autorização necessária.

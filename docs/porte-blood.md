# Porte experimental para Blood

A [revisão r11](blood/desktop26.md) otimiza o TinyASR Live. O relatório compara a primeira parcial e a chegada do mesmo texto nos dois canais, com o modelo recém-carregado e residente.

A [revisão r10](blood/desktop24.md) compara as 47 telas e estados com o C++/Qt em quatro temas e duas escalas. Inclui a validação do TinyASR Live com duas faixas de áudio e as limitações conhecidas.

A branch `port/blood` parte de `cef122f`, depois do lançamento v1.5. A compilação padrão sem `SCRIBA_BLOOD` continua disponível para comparar o comportamento. O [desktop em Blood r9](blood/desktop23.md) tem build próprio sem Qt, edições Windows x64 com CUDA embarcado ou CPU e Metal integrado no macOS ARM64. O relatório compara Python, C++/Qt e Blood e detalha a correção da regressão CUDA da [r8](blood/desktop22.md) em relação à [r6](blood/desktop14.md). A [r7](blood/desktop21.md) documenta o experimento com CUDA sob demanda. As seções a seguir documentam as implementações anteriores com Qt. A v1.5 estável permanece inalterada.

A [terceira etapa do porte](blood/ledger.md) traz apontamentos e planilhas em Blood, vocabulário ao vivo, temas, testes de Whisper e medições atualizadas.

A [segunda etapa do porte](blood/cli.md) inclui a CLI independente, a validação das 376 capturas em quatro temas e os novos benchmarks. As medições ao fim deste documento são o histórico da primeira etapa.

## O que roda em Blood

| Parte | Implementação usada no build experimental |
| --- | --- |
| Iniciador gráfico Windows | [Código Blood](../blood/windows/main.blood.in) com Win32, argumentos Unicode, caminho absoluto, busca restrita da DLL, ícone e subsistema gráfico. A janela é criada pela função `scriba_start` do Qt. |
| Inspeção e reparo WAV | [CLI](../blood/wave_cli.blood) e [cabeçalho](../blood/wave.blood). Acesso direto aos primeiros 44 bytes e aos dois campos de tamanho. O reparo recusa outros formatos e estouro RIFF. |
| Captura e transcrição | [PCM16 e reamostragem](../blood/audio.blood) usam blocos de até um segundo, processados sobre buffers emprestados. Caminhos específicos para 16 kHz mono, 44,1 e 48 kHz estéreo. O arquivo completo continua sujeito ao particionamento do motor original. |
| Diarização | [Similaridade e combinação de vetores](../blood/voices.blood) e [atribuição por sobreposição](../blood/timeline.blood). A extração de vetores continua em Sherpa-ONNX. |
| Chamadas, modelos e horas | [Transições](../blood/calls.blood), [recomendação por hardware, limites de threads e beam](../blood/hardware.blood), [arredondamento e sugestão de horários](../blood/hours.blood). |
| Integração | [CMake](../native/blood.cmake) gera o cabeçalho C da mesma revisão que produz a biblioteca. O código de integração verifica o erro da última chamada no próprio thread. |

A [CLI em Blood](../blood-cli/main.blood) implementa versão, ajuda, busca, exibição, reconstrução do índice, leitura de transcrição ao vivo e os [comandos de apontamento e planilhas](blood/ledger.md). O iniciador do macOS foi migrado no código e aguarda validação no Mac. Continuam em C++ as janelas, controles, atalhos, bandeja, edição de configurações, edição gráfica de horas, relatórios, integrações, captura do sistema e coordenação dos motores. O TinyASR continua como plugin opcional. O Whisper Tiny só aparece nos testes de inferência. A referência de produção continua a recomendar modelos conforme o hardware.

## Portes pesquisados

- [Vein, porte de Leech](https://github.com/TryWorld2026/vein) usa Win32 e uma interface gráfica para Windows. Adotei as chamadas Win32 diretamente no iniciador. A renderização do Vein é específica do Windows, sem comprovar equivalência com Qt no Mac.
- [Hemodiff, porte de Difftastic](https://github.com/drobson03/hemodiff) mantém as gramáticas e o Tree-sitter nativos. Apliquei a mesma separação entre regras da aplicação e bibliotecas externas. A fronteira C recebe blocos inteiros de áudio, evitando uma chamada externa por amostra.
- [Batatui, porte experimental de Ratatui](https://github.com/orhun/batatui) mantém implementações próximas para comparar resultados. A suíte [diferencial](../native/blood_check.cpp) invoca a referência C++ e a ABI Blood no mesmo processo.
- [uv-blood](https://github.com/wired-layer-co-labs/uv-blood) separa testes unitários e aceitação com o programa original. Aqui o teste do pacote e o doctor complementam os testes do núcleo. Os números de desempenho publicados pelos outros projetos não foram usados para estimar os do ScribaDev.

## Como compilar

Use [Blood da Anomaly 0.0.28](https://github.com/anomalyco/blood/releases/tag/v0.0.28). O compilador está em pré-alfa. A distribuição Windows requer Clang 16 ou posterior, MSVC e o SDK do Windows. Os testes locais utilizaram Clang 21.1.8 e MSVC 19.52. O SDK Apple Silicon declara macOS 15 ou posterior para o compilador. A compatibilidade do app experimental com o mínimo histórico 14.2 ainda precisa de verificação.

Em PowerShell 7 com as ferramentas de desenvolvimento x64 no PATH, na raiz deste worktree, use

```powershell
cmake -P tools/blood-sdk.cmake
$env:PATH = "$(Get-Content build/blood-bin.txt);$env:PATH"
cmake -P tools/qt-sdk.cmake
cmake -DSCRIBA_SPEECH_TESTS=ON -P tools/speech_model.cmake
./tools/native-windows.ps1 -Blood -Stage dist/blood
```

No macOS ARM64, use

```bash
cmake -P tools/blood-sdk.cmake
export PATH="$(cat build/blood-bin.txt):$PATH"
cmake -P tools/qt-sdk.cmake
cmake -DSCRIBA_SPEECH_TESTS=ON -P tools/speech_model.cmake
SCRIBA_BLOOD=ON BUILD_DIR=build/blood-metal STAGE_DIR=dist/blood-macos bash tools/native-macos.sh
```

O compilador 0.0.28 recusou `--emit staticlib` para `x86_64-pc-windows-msvc`. O Windows usa `scriba_blood.dll` ao lado de `scriba_desktop.dll`. O macOS está configurado para `staticlib`. O [workflow experimental](../.github/workflows/blood.yml) não publica artefatos ou releases. Os pacotes carregam os [avisos e licenças](../native/vendor/blood) do SDK.

Para repetir o comparativo no Windows, prepare os codecs e os modelos de diarização com os scripts de build acima. Use diretórios separados e o mesmo Qt nas duas compilações. No Developer PowerShell com Ninja, execute

```powershell
$qt = (Resolve-Path build/qt/6.11.3/msvc2022_64).Path
foreach ($mode in 'cpp','port') {
    $blood = if ($mode -eq 'port') {'ON'} else {'OFF'}
    cmake -S native -B "build/$mode" -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_PREFIX_PATH=$qt" -DBUILD_TESTING=ON -DSCRIBA_DIARIZATION=ON "-DSCRIBA_BLOOD=$blood"
    cmake --build "build/$mode" -j 6
    ctest --test-dir "build/$mode" -j 3 --output-on-failure
}
./build/port/check-blood.exe --bench
./tools/bench-blood.ps1 -Reference build/cpp -Candidate build/port -Rounds 5
```

Para separar o efeito das opções do compilador C++ no build Blood, use `-DSCRIBA_COMPACT_UI=OFF` em outro diretório. O modo compacto usa `/O1` na interface no Windows. A nova CLI Blood usa `--opt z`. Os motores de áudio e de inferência mantêm a otimização de velocidade. O aplicativo de referência usa `/O2`.

## Histórico da primeira etapa no Windows x64

Windows 11, Qt 6.11.3, Ninja, seis tarefas, CPU, modo Release, SDKs locais. A referência é o checkout limpo de `cef122f` anterior às edições. O candidato é o build híbrido com interface compacta. Os motores são os mesmos. A suíte CTest passou em 16/16 e 20/20, respectivamente. Os quatro testes adicionais cobrem a comparação C++/Blood, reparo em arquivo, testes Blood do núcleo e caminho do iniciador.

| Medição | C++ | Blood com C++ e Qt |
| --- | ---: | ---: |
| Configuração limpa CMake | 58,14 s | 50,32 s |
| Compilação limpa, incluindo alvos de teste | 69,32 s | 62,28 s |
| Iniciador gráfico | 162.816 B | 126.976 B |
| CLI principal | 162.816 B | 148.992 B |
| Utilitário WAV | 42.496 B | 179.200 B |
| Biblioteca do desktop | 4.289.536 B | 4.051.968 B |
| Biblioteca Blood | — | 75.264 B |
| Total dos binários próprios | 4.657.664 B | 4.582.400 B |
| Pacote Windows CPU extraído | 90.931.054 B | 90.886.820 B |
| ZIP com compressão Optimal do .NET | 54.638.130 B | 54.650.618 B |

A compilação foi 10,1% mais curta nesta execução. Há uma única amostra de cada build limpo, com caches de sistema e de compilador em estados diferentes. A otimização do C++ e a troca de um iniciador também influem. O resultado não estabelece vantagem intrínseca da linguagem. No build intermediário com interface em /O2, a DLL do desktop tinha 4.288.000 B, contra 4.051.968 B após /O1. O maior custo do ZIP continua nas bibliotecas e nos modelos externos ao código portado.

### Execução e memória

Mediana de cinco execuções medidas, após uma de aquecimento, alternando a ordem dos processos e isolando os perfis. O tempo inclui criar o processo e aguardar sua saída. O pico de memória é o conjunto de trabalho do processo informado pelo Windows, sem somar processos filhos. O teste da interface é offscreen. O de fala usa o `check-speech` com Whisper Tiny local, áudio sintético e as verificações de uma e duas trilhas. [Amostras individuais](blood/windows.csv).

| Operação | C++ | Candidato | Pico C++ | Pico candidato |
| --- | ---: | ---: | ---: | ---: |
| Inspeção WAV | 58,25 ms | 56,69 ms | 11,27 MiB | 11,17 MiB |
| doctor --ui | 166,26 ms | 161,94 ms | 31,43 MiB | 31,43 MiB |
| Iniciador gráfico --check-runtime | 1.383,88 ms | 1.367,92 ms | 65,62 MiB | 65,53 MiB |
| Transcrição e validação | 2.840,54 ms | 2.842,57 ms | 189,59 MiB | 189,57 MiB |

Na transcrição, a diferença de 2,03 ms é inferior a 0,1% e fica dentro da variação entre rodadas. Não há ganho geral demonstrado de desempenho ou memória. O utilitário WAV tem um executável significativamente maior. A versão híbrida mantém o custo de carregar o Qt e os modelos.

### Conversão PCM isolada

Cada série processa 400 blocos de um segundo. O microteste inclui preparação da saída e o cálculo, sem leitura de disco ou inferência. O lado C++ reproduz o algoritmo original em memória. O lado Blood chama a DLL. A comparação usa a mediana de cinco séries de cada implementação. [Dados e somas de controle](blood/pcm.csv).

| Entrada | C++ | Blood | Razão dos tempos C++ / Blood |
| --- | ---: | ---: | ---: |
| 16 kHz mono | 23,326 ms | 7,460 ms | 3,13× |
| 44,1 kHz estéreo | 84,058 ms | 55,548 ms | 1,51× |
| 48 kHz estéreo | 73,255 ms | 42,195 ms | 1,74× |

A melhoria inclui especializações algorítmicas. Em 44,1 kHz o código usa a razão exata 441/160. Em 48 kHz agrupa três quadros estéreo por amostra. Em 16 kHz mono basta normalizar o PCM. O teste diferencial verifica cada amostra em 144 combinações de taxa, canais e comprimento, contando blocos vazios e parciais. Também compara 10.240 combinações de estados de chamada, 1.440 minutos com 8 intervalos de arredondamento e 1.000 casos de vozes e segmentos. O teste de integridade recusou um diretório Qt sem a DLL Blood antes de executar qualquer teste dependente dela.

### Limites da validação

Das 47 capturas do tema Claude, 46 PNGs foram idênticos. A captura `settings-5.png` exibe o caminho variável do perfil temporário na aba Pastas. A comparação usa o desktop C++ atual como referência. Não cobre os demais temas ou uma reunião real. A validação foi local em Windows x64 CPU. macOS ARM64, Metal, CUDA, o plugin opcional, permissões de microfone e chamadas reais ficaram sem execução neste experimento. A integração do macOS ainda precisa de compilação e teste no próprio sistema.

A etapa seguinte iniciou a migração da CLI e dos contratos SQLite. O gerenciamento de sessões e a camada de apresentação continuam pendentes. As dependências de maior impacto em tamanho e RAM são o Qt e os motores de inferência. Qualquer tentativa de substituir a interface deve ser comparada com as mesmas capturas e os fluxos de teclado, acessibilidade, bandeja e permissões em ambas as plataformas.

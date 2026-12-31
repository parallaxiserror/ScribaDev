# ScribaDev Desktop em Blood

> Relatório histórico da primeira versão independente. Consulte a [revisão seguinte](desktop11.md) para o estado da interface, os testes e os novos benchmarks.

O novo [projeto CMake](../../blood-desktop/CMakeLists.txt) gera a interface e a CLI diretamente em Blood 0.0.28. O ZIP experimental de Windows x64 para CPU não distribui Qt, Python, PySide6, PyInstaller nem o módulo antigo de desktop. A versão publicada v1.5 permanece inalterada.

## Estado do porte

O trabalho continua experimental. O diretório `native` permanece no worktree com o aplicativo Qt de referência, as implementações dos motores e os testes diferenciais. O novo alvo não invoca o desktop antigo. A remoção desse código do repositório antes da equivalência funcional eliminaria os únicos fluxos completos de algumas ferramentas.

| Área | O que foi implementado e como foi verificado |
| --- | --- |
| Interface | O pacote `ui` do Blood fornece janelas, desenho e entrada. Há quatro temas, zoom, configuração inicial, nove abas, notas, horas, registro de eventos, perfil, vozes e controles de gravação. O Windows usa Direct3D e DirectWrite. A configuração Apple usa Metal e CoreText. |
| Comandos e armazenamento | A CLI, o perfil, os metadados, o índice SQLite, a busca, as tarefas, os apontamentos e as planilhas são processados em Blood. O comparador verificou 69 chamadas e a reversão do índice após falha. |
| Notas | Seleção por data, título e cliente, busca dentro da nota, consulta da transcrição, edição de Markdown por linha, resumo, pergunta e exportação. A gravação mantém backup e verifica alterações externas. O assistente de perfil tem cinco modelos, vocabulário e validação de respostas da IA. |
| Áudio | A sessão, seleção de dispositivos, metadados e divisão por horário ficam em Blood. O motor de captura usa WASAPI ou CoreAudio. O teste de integração reprocessou WAV, FLAC e Opus, dividiu gravações na virada do dia e verificou o SHA-256 do arquivo de origem. |
| Reconhecimento | Whisper com seleção por hardware e padrão Large V3 Turbo, plugin opcional TinyASR com TinyLID e verificação de integridade, além de provedor remoto mediante configuração explícita. Nenhum peso de transcrição é incluído. A tabela de WER/CER preserva os dados da [referência](../../native/preferences_fleurs.hpp). Os identificadores SHA-256 dos modelos constam do [catálogo](../../blood-desktop/models.blood) e do [repositório de pesos](https://huggingface.co/ggerganov/whisper.cpp/tree/main). |
| Diarização | O pacote inclui VAD, Sherpa-ONNX e os modelos de separação de vozes. Nos testes de ambos os motores, uma faixa de microfone e outra com dois locutores produziram três rótulos. O teste recusou duplicatas e verificou o nome confirmado na nota, na transcrição e no cadastro de vozes. |
| Integrações | O teste em loopback exercitou resumo e conversa com Ollama e com a API compatível com OpenAI, além de transcrição por multipart, com dados sintéticos. No Windows houve leitura de chave protegida por DPAPI e verificação da remoção do áudio temporário. O teste não mede provedores comerciais. |

A fronteira C++ do novo build inclui [Whisper](../../blood-desktop/engine/whisper.cpp), [captura](../../blood-desktop/engine/capture.cpp), [codecs](../../blood-desktop/engine/codecs.cpp) e [diarização](../../blood-desktop/engine/diarization.cpp). A interface, os eventos e as operações do perfil usam Blood. O SDK e as bibliotecas de terceiros também possuem componentes de plataforma nativos.

## Limites de paridade

- O teste estrutural usa 26 estados por tema e dois níveis de zoom, totalizando 208 montagens. Ele verifica que cada cena gera controles. A validação por pixels usa outro conjunto. Em escala de 100% no Windows foram renderizadas 25 das 47 cenas de referência nos quatro temas. As 100 comparações apresentaram diferenças e 88 referências ficaram sem imagem correspondente. A segunda escala e o macOS ainda não têm comparação visual equivalente. Os 376 resultados da [etapa híbrida](ledger.md) ainda usavam Qt.
- No tema Claude, após o ajuste das colunas e cores, os pixels RGB diferentes na tela de notas caíram de 493.543 para 70.384 de 598.400. No log caíram de 388.370 para 46.512 de 480.000. Conteúdo dos exemplos, tipografia, ícones e posicionamento afetam a comparação. O [CSV por cena](desktop-visual.csv) inclui as ausências.
- A edição de Markdown é por linha. Ainda há diferenças em diálogos, filtros, ações de horas, bandeja, sobreposição de gravação, captura de tela, atualizações, recuperação, relatórios, configurações de credenciais e integração com o sistema. O comando `live` lê transcrições já geradas. A produção contínua desses trechos durante a captura ainda está pendente. A ajuda herdada ainda lista `purge`, `autostart` e `shortcut`, sem implementação equivalente no novo alvo.
- Não houve validação interativa com microfone, chamadas reais, atalhos globais em conflito, CUDA, Metal ou Keychain. O build Windows deste relatório é para CPU. No Windows, a verificação do código para Apple Silicon passou pelo compilador Blood e pelo Clang, que gerou 172 objetos Mach-O ARM64. A ligação com o SDK da Apple, o empacotamento, a execução e os benchmarks em hardware Apple continuam sem resultado. O [workflow](../../.github/workflows/blood-desktop.yml) está preparado para esses testes e para coletar o dispositivo efetivamente usado. O script exige Apple Silicon.

## Medições do Windows x64

A [coleta bruta](windows5.csv) tem 150 observações. Usei Windows 11, 22 processadores lógicos, Release para CPU e a referência C++/Qt `cef122f`. A candidata foi executada na pasta de distribuição montada para o ZIP. Cada tarefa teve um par de aquecimento descartado e cinco pares alternados. A tabela mostra as medianas do tempo de criação até o encerramento do processo e do pico do conjunto de trabalho individual. Valores negativos indicam redução. O pico do processo não soma processos filhos nem representa memória privada.

| Operação | C++ ms | Blood ms | Δ tempo | C++ MiB | Blood MiB | Δ memória |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 56,20 | 62,49 | 11,20% | 11,39 | 13,00 | 14,13% |
| Reindexar 100 reuniões | 129,82 | 90,47 | -30,31% | 22,77 | 14,73 | -35,33% |
| Buscar em 100 reuniões | 80,77 | 82,70 | 2,39% | 12,36 | 14,20 | 14,88% |
| Ler transcrição em JSON | 100,45 | 74,20 | -26,13% | 22,37 | 14,11 | -36,95% |
| Ler trechos ao vivo | 81,06 | 60,07 | -25,89% | 21,80 | 13,58 | -37,71% |
| Lançar horas | 89,82 | 69,09 | -23,09% | 22,82 | 14,40 | -36,89% |
| Listar horas | 81,35 | 59,78 | -26,52% | 22,52 | 14,49 | -35,63% |
| Sincronizar horas | 147,28 | 84,32 | -42,75% | 22,73 | 14,45 | -36,42% |
| Backup de horas | 89,46 | 68,13 | -23,84% | 22,51 | 14,42 | -35,94% |
| Exportar XLSX | 100,49 | 76,94 | -23,43% | 22,95 | 14,43 | -37,15% |
| Simular importação XLSX | 85,04 | 64,97 | -23,59% | 22,78 | 14,62 | -35,83% |
| Whisper Tiny em CPU | 895,14 | 876,01 | -2,14% | 166,23 | 158,30 | -4,77% |
| TinyASR com TinyLID | 558,75 | 556,25 | -0,45% | 108,71 | 106,52 | -2,02% |
| Doctor com UI¹ | 160,15 | 81,81 | -48,92% | 31,41 | 15,25 | -51,45% |
| Verificação da interface¹ | 1329,28 | 79,46 | -94,02% | 65,66 | 14,69 | -77,63% |

¹ Os diagnósticos têm coberturas diferentes. O teste de Blood monta cenas em ambiente simulado e o de Qt executa o verificador da versão anterior. Estes números não medem o tempo até a primeira janela interativa. A auditoria RGB separada renderiza com o backend gráfico.

Os dois aplicativos produziram o mesmo texto para cada motor no [áudio de teste em português](../../tests/fixtures/reuniao_exemplo/mic.wav). A configuração usou seis threads, busca com largura 1 e VAD desativado nas preferências do Whisper. A medição inclui leitura, carregamento do motor e modelo, transcrição e gravação dos arquivos. Uma amostra e cinco pares não demonstram superioridade geral, sobretudo para diferenças pequenas. Os tempos não representam Large V3 Turbo, GPU ou reuniões longas. O teste de busca e o de versão tiveram regressão de tempo e de memória.

| Distribuição para CPU | Referência | Blood | Variação |
| --- | ---: | ---: | ---: |
| ZIP | 54.638.130 B | 43.448.863 B | -20,48% |
| Extraído | 90.931.054 B | 63.757.316 B | -29,88% |
| Executáveis e DLLs próprios | 4.657.664 B | 8.270.848 B | 77,58% |

A ausência do runtime Qt reduz o pacote. Há duas cópias de 3.092.480 bytes do programa, uma para o terminal e outra para a interface gráfica, com subsistemas PE distintos. Somam-se 2.035.712 bytes de `scriba_whisper.dll` e 50.176 de `scriba_voices.dll`. A distribuição inclui as bibliotecas de execução, os modelos de VAD e diarização, e as licenças.

O build limpo em diretório novo, com SDK e dependências em cache, levou **52,37 s de configuração e 31,74 s de compilação** com Ninja e seis tarefas. A [medição histórica](ledger.md) da referência foi 58,14 s e 69,32 s. Os alvos, os testes, os caches e a carga concorrente diferem. Esta comparação não isola o efeito da linguagem. O CTest levou 14,85 s para os cinco grupos aprovados, incluindo 36 testes Blood executados sem cache e a integração com os dois motores.

O SHA-256 do arquivo local `ScribaDev-Blood-Windows-x64-CPU.zip` é `c1982ea74dbf88d15f3f4a56504d2b72e9b5ddc6b783072b2819c522d4911981`.

## Como reproduzir

O [workflow do desktop](../../.github/workflows/blood-desktop.yml) prepara o SDK e os codecs. No Windows, execute no PowerShell 7 com o ambiente MSVC x64, CMake e Ninja. O diretório indicado em `build/blood-bin.txt` deve estar no PATH depois de instalar o SDK.

```powershell
cmake -P tools/blood-sdk.cmake
$env:PATH = "$(Get-Content build/blood-bin.txt);$env:PATH"
cmake -DSCRIBA_SPEECH_TESTS=ON -P tools/speech_model.cmake
cmake -P tools/speech_archives.cmake
cmake -S blood-desktop -B build/desk -G Ninja -DCMAKE_BUILD_TYPE=Release -DSCRIBA_DIARIZATION=ON -DSCRIBA_DIARIZATION_TEST=ON -DSCRIBA_WHISPER_TEST_DIR=build/speech
cmake --build build/desk --parallel 6
ctest --test-dir build/desk --output-on-failure -j 3
./tools/test-blood-ai.ps1
./tools/package-blood.ps1
```

Para incluir o teste do plugin, forneça `-DSCRIBA_TINY_TEST_PACKAGE=<pasta dos arquivos oficiais>`. A instalação usa o perfil temporário do teste. A opção `-DSCRIBA_BLOOD_OFFLINE=ON` usa o cache do SDK. Ela não controla os downloads de outras dependências. Para CUDA, use `-DSCRIBA_CUDA=ON` com o kit de desenvolvimento correspondente. No Mac, o workflow usa ARM64, implantação mínima 14.2 e `-DSCRIBA_METAL=ON`. Os scripts de [empacotamento](../../tools/package-blood.sh) e [medição no Mac](../../tools/bench-blood-macos.sh) passaram pela análise de sintaxe do Bash no Windows.

O [empacotador Windows](../../tools/package-blood.ps1) cria uma pasta nova, verifica as dependências dos executáveis e DLLs com `dumpbin` e chama `doctor --ui` nas duas entradas com o PATH limitado ao pacote e ao sistema. Descompacte o ZIP inteiro. A interface abre por `ScribaDevApp.exe` e a CLI por `scribadev.exe`. O perfil padrão é compartilhado com a versão nativa. Para avaliar a versão experimental sem modificar o perfil real, use outra conta de teste ou inicie o executável com `LOCALAPPDATA` e `HOME` apontando para uma pasta temporária.

Os [benchmarks](../../tools/bench-blood.ps1) exigem a referência C++ compilada em `build/cpp` e o modelo de teste em `build/speech`. O exemplo usa uma pasta de distribuição Windows já extraída. Para a auditoria visual, o comparador espera as referências do desktop Qt em `build/ui-four/cpp/reference`.

```powershell
./tools/compare-blood-cli.ps1 -Candidate build/desk
./tools/bench-blood.ps1 -Desktop -Candidate dist/extracted -TinyPlugin build/plugin/api10-r1 -Rounds 5 -Output build/bench.csv
$frames = New-Item -Type Directory "build/frames-$([guid]::NewGuid())"
build/desk/scribadev.exe --capture-set $frames.FullName
./tools/audit-blood-desktop.ps1 -Frames $frames.FullName
```

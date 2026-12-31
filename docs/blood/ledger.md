# Blood no ScribaDev · apontamentos, planilhas, temas e reconhecimento de voz

A terceira etapa foi feita em `port/blood`. O pacote Windows para CPU ainda tem o desktop em C++ e Qt. Os [resultados anteriores](cli.md) descrevem a segunda etapa. A versão pública v1.5 continua inalterada.

## O que já roda sem abrir o desktop

- A [CLI de apontamentos](../../blood-cli/ledger.blood) implementa `list`, `add`, `suggest`, `sync`, `backup`, `export` e `import`. A [inicialização do SQLite](../../blood-cli/ledger_schema.blood) cria e migra as tabelas até a versão 4 e recusa uma versão futura. A [gravação](../../blood-cli/ledger_write.blood) resolve nomes de clientes e apelidos. A [sincronização](../../blood-cli/ledger_sync.blood) preserva lançamentos já confirmados e usa as mesmas regras de arredondamento do núcleo.
- O [exportador XLSX](../../blood-cli/xlsx.blood) e a [importação](../../blood-cli/xlsx_import.blood) funcionam com o formato de apontamento do ScribaDev. O [leitor](../../blood-cli/xlsx_read.blood) aceita arquivos armazenados ou compactados e textos compartilhados. Há simulação com `--dry-run`, tratamento de duplicatas e limite de 200 mil linhas. O escopo se limita ao layout de apontamentos.
- A leitura de transcrições ao vivo aplica o [vocabulário do usuário](../../blood-cli/vocabulary.blood), inclusive em JSON. Os testes abrangem acentos, siglas, separação de palavras e códigos técnicos. A equivalência para todas as normalizações Unicode e entradas malformadas continua em aberto.
- O [despachante](../../blood-cli/main.blood) ainda pode recorrer ao desktop em opções e configurações sem cobertura. A CLI isolada precisa do SQLite do sistema. As telas de edição de horas ainda usam a implementação do desktop.

## Interface

O [módulo de temas](../../blood/theme.blood) fornece as quatro paletas, calcula o zoom e aplica os valores às folhas de estilo. O [adaptador](../../native/pure_theme.cpp) usa a ABI gerada na compilação. Qt continua responsável pelas janelas, controles e renderização. A auditoria compara 47 estados em quatro temas e duas escalas, 100% e 150%, no Windows em modo offscreen. Ela não cobre teclado, acessibilidade, bandeja, dispositivos, gestos ou o comportamento do gerenciador de janelas do macOS.

Ainda dependem de C++ e Qt partes da configuração, editor, relatórios, atalhos, bandeja, captura, integração com o sistema, processamento de reuniões e orquestração dos motores. Remover essas dependências agora desativaria recursos. O build de referência continua disponível para os testes diferenciais.

## Alternativas para o Whisper

O [whisper.blood](https://github.com/Heman10x-NGU/whisper.blood) usa Metal em Apple Silicon e documenta modelos em inglês. O [VoiceHub](https://github.com/guidodr27/VoiceHub) mostra o uso do Large V3 Turbo com Metal. São referências para o Mac. Nenhum dos dois demonstra o conjunto de requisitos do ScribaDev em Windows e macOS. O [dictation-b](https://github.com/joaovictorlongo/dictation-b) também combina uma aplicação Blood com motores externos.

O [Phonema](https://github.com/tedin7/phonema/tree/7c1e18fc6c8f8f58772042ec27255cb751caef42) permite experimentar Whisper multilíngue em CPU. A revisão está [fixada com hash](../../blood-asr/package.lock). A biblioteca usa decodificação gulosa e não oferece CUDA, Metal, busca em feixe ou VAD integrado. O [executável de laboratório](../../blood-asr/main.blood) recebe WAV PCM16, reamostra para 16 kHz, reutiliza o modelo para vários arquivos e emite os segmentos em JSON. Há um [teste](../../blood-asr/test.cmake) com duas entradas no mesmo processo. Os blocos de até cinco minutos podem cortar falas nas bordas. Não há avaliação de reuniões longas ou de qualidade em corpus.

Por isso o aplicativo mantém whisper.cpp, diarização com Sherpa-ONNX, seleção por hardware e TinyASR como plugin opcional. O experimento fica fora do ZIP e o modelo Whisper Tiny é usado apenas nos testes. Não há troca de modelo padrão.

### Reprodução

Use os [pré-requisitos do porte](../porte-blood.md#como-compilar), Blood 0.0.28 e CMake. No Windows, o alvo opcional de inferência usa x86-64-v3 e requer uma CPU compatível. Para CPUs mais antigas, acrescente `-DSCRIBA_ASR_CPU=generic` na configuração do experimento. O alvo Apple Silicon usa `apple-m1`. Para usar o cache já preenchido, acrescente `-DSCRIBA_BLOOD_OFFLINE=ON`.

```sh
cmake -S blood-cli -B build/cli-only
cmake --build build/cli-only --config Release
ctest --test-dir build/cli-only -C Release --output-on-failure
cmake -DSCRIBA_SPEECH_TESTS=ON -P tools/speech_model.cmake
cmake -S blood-asr -B build/asr-only
cmake --build build/asr-only --config Release
ctest --test-dir build/asr-only -C Release --output-on-failure
```

O [workflow experimental](../../.github/workflows/blood.yml) inclui o teste de inferência nos dois sistemas quando disparado manualmente com `phonema` habilitado. Não houve disparo remoto nem publicação nesta etapa.

## Verificação desta revisão

No Windows x64 passaram 22 de 22 testes da compilação completa, 2 de 2 na recompilação isolada da CLI e 2 de 2 no experimento de voz. A suíte completa já inclui os dois testes da CLI. A referência havia passado em 16 de 16. O [comparador](../../tools/compare-blood-cli.ps1) confirmou 69 chamadas equivalentes sem o módulo do desktop ao lado da CLI candidata, além da reversão do índice após erro. Os [376 quadros](visual2.csv) coincidiram pixel a pixel com a referência. O CSV da nova execução tem o mesmo SHA-256 do arquivo já versionado. O pacote de CPU passou no teste de interface e no doctor. O perfil novo indicou Large V3 Turbo e ausência do arquivo de pesos.

No Windows, o manifesto macOS da CLI passou em `blood check`. Foram gerados 67 objetos Mach-O ARM64 a partir do IR para `aarch64-apple-darwin`. Isso verifica a geração de código para essa arquitetura. Faltam a ligação com o SDK da Apple e a execução no Mac. O [comparador de quadros](../../tools/compare-blood-frames.cmake) adicionado ao fluxo macOS executa as duas versões no mesmo sistema e compara os PNGs completos, incluindo metadados. O mesmo script confirmou 376 PNGs idênticos no Windows. O resultado em Apple Silicon, a compatibilidade com a versão mínima do macOS e o uso real de Metal permanecem sem validação.

## Desempenho no Windows

Windows 11 x64, 22 processadores lógicos, Qt 6.11.3 e builds Release para CPU. A referência é o build C++ de `cef122f`. A candidata usa Blood na CLI e no núcleo, com o desktop Qt compilado para tamanho. O [coletor](../../tools/bench-blood.ps1) alternou a ordem dos programas, descartou um par de aquecimento por tarefa e registrou cinco pares por tarefa. As medianas abaixo incluem o tempo de criação e encerramento do processo e o pico do conjunto de trabalho. Os [160 registros](windows4.csv) incluem a experiência de voz em tabela separada. Uma variação negativa indica menos tempo na candidata.

| Tarefa | C++ em ms | Candidata em ms | Variação | C++ em MiB | Candidata em MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Versão | 78,88 | 84,33 | 6,92% | 11,39 | 11,22 |
| Reindexar 100 reuniões | 163,84 | 127,59 | -22,13% | 22,77 | 12,73 |
| Buscar nas 100 reuniões | 85,26 | 81,52 | -4,38% | 12,37 | 12,20 |
| Exibir uma nota | 108,71 | 91,87 | -15,49% | 22,38 | 12,13 |
| Ler transcrição ao vivo | 109,81 | 81,34 | -25,92% | 21,80 | 11,58 |
| Adicionar horas | 127,09 | 94,99 | -25,26% | 22,81 | 12,36 |
| Listar horas | 119,97 | 89,50 | -25,40% | 22,52 | 12,42 |
| Sincronizar horas | 195,60 | 108,64 | -44,46% | 22,73 | 12,44 |
| Salvar backup | 139,50 | 105,02 | -24,72% | 22,50 | 12,43 |
| Exportar XLSX | 152,66 | 117,07 | -23,32% | 22,95 | 12,41 |
| Simular importação XLSX | 121,11 | 91,69 | -24,30% | 22,79 | 12,44 |
| Inspecionar WAV | 75,75 | 82,83 | 9,35% | 11,27 | 11,17 |
| Verificar a interface | 1929,20 | 1924,92 | -0,22% | 65,85 | 66,16 |
| Doctor com UI | 358,88 | 306,21 | -14,68% | 31,45 | 31,66 |
| Teste integrado de fala | 4502,56 | 3943,84 | -12,41% | 189,58 | 189,49 |

Os ganhos mais claros foram nas operações de horas que dispensam a carga do desktop. A sincronização usa 100 reuniões sintéticas com o mesmo horário de início e mede também o tratamento de conflitos. A exportação compara os hashes dos dois XLSX. A importação simula a leitura do arquivo exportado, com duplicatas. Os tempos de versão e inspeção de WAV pioraram. Verificar a interface por inteiro com `--check-runtime` teve variação de apenas 0,22%. Esse teste captura diversas janelas e não mede o tempo até a primeira janela interativa. O teste integrado de fala usa o mesmo motor C++ nas duas versões. A dispersão entre rodadas e as [medições anteriores](cli.md) impedem atribuir a diferença a uma aceleração do motor.

### Inferência isolada em português

O arquivo [mic.wav](../../tests/fixtures/reuniao_exemplo/mic.wav) contém 20,26 s de áudio. O ensaio usou o mesmo Whisper Tiny multilíngue em GGML, seis threads solicitadas, português e decodificação gulosa. A referência foi configurada sem VAD. O tempo inclui leitura do modelo.

| Caminho | Mediana | Intervalo observado | Pico mediano | Tempo / duração |
| --- | ---: | ---: | ---: | ---: |
| Aplicativo com whisper.cpp, gravação da transcrição e metadados | 1.474,39 ms | 1.110–1.895 ms | 163,09 MiB | 0,073 |
| Phonema em Blood, WAV para JSON no terminal | 2.251,12 ms | 2.210–2.261 ms | 117,06 MiB | 0,111 |

O processo experimental gastou 52,7% mais tempo e teve pico de memória 28,2% menor. Os caminhos incluem quantidades diferentes de trabalho. O custo da interface e da persistência faz parte do primeiro. Só o segundo usa o alvo x86-64-v3 específico do experimento. Na rodada de aquecimento os textos diferiram no nome do produto, com “dos cribas” e “dos Criba”. Esse único trecho não serve para calcular qualidade em FLEURS ou generalizar para Large V3 Turbo. Os motores CUDA, Metal e TinyASR não foram medidos aqui.

### Conversão PCM16

O [ensaio de conversão](pcm3.csv) alterna cinco amostras de cada implementação no mesmo processo. Cada amostra processa 400 blocos de um segundo. As somas de controle coincidiram por frequência. Essa medida exclui leitura do disco e inferência.

| Entrada | C++ em ms | Blood em ms | Razão C++ / Blood |
| --- | ---: | ---: | ---: |
| 16 kHz mono | 29,136 | 3,367 | 8,65× |
| 44,1 kHz estéreo | 86,324 | 61,324 | 1,41× |
| 48 kHz estéreo | 83,297 | 48,606 | 1,71× |

### Binários e tempo de compilação

| Item | C++ | Candidata |
| --- | ---: | ---: |
| Iniciador gráfico | 162.816 B | 126.976 B |
| CLI | 162.816 B | 993.792 B |
| Utilitário WAV | 42.496 B | 179.200 B |
| Biblioteca do desktop | 4.289.536 B | 4.042.240 B |
| Biblioteca Blood | — | 186.368 B |
| Total dos binários próprios | 4.657.664 B | 5.528.576 B |
| Pacote extraído | 90.931.054 B | 91.832.996 B |
| ZIP para CPU | 54.638.130 B | 55.156.990 B |

A otimização na ligação da CLI Windows (`--lto full`) reduziu 1.078.272 B para 993.792 B com as mesmas funcionalidades. Os binários próprios em conjunto cresceram 18,70% e o ZIP cresceu 0,95% em relação à referência. Ainda há código duplicado para as janelas e a CLI. Os 844.288 B do experimento de voz não fazem parte do pacote.

A compilação limpa com Ninja e seis tarefas levou 77,81 s para configurar e 82,72 s para compilar. O histórico da referência foi de 58,14 s e 69,32 s respectivamente. Houve outros testes simultâneos e as duas compilações têm alvos diferentes. Não se demonstrou redução de tempo do build completo. A CLI isolada com dependências em cache levou 0,65 s para configurar e 11,48 s para compilar em diretório novo. O SHA-256 coincidiu com o da CLI integrada.

### Comandos de medição

Depois de preparar os builds de referência e candidato e o experimento de voz, execute em PowerShell 7 na raiz do worktree. Use uma pasta de saída nova a cada auditoria visual.

```powershell
./tools/compare-blood-cli.ps1 -Reference build/cpp -Candidate build/port4/cli
./tools/compare-blood-ui.ps1 -ReferencePackage build/cpp -Candidate build/port4
cmake -Dreference=build/cpp -Dcandidate=build/port4 -Doutput=build/frames -P tools/compare-blood-frames.cmake
./tools/bench-blood.ps1 -Reference build/cpp -Candidate build/port4 -ExperimentalASR build/asr-only/scriba-asr.exe -Rounds 5 -Output build/measurements.csv
./build/port4/check-blood.exe --bench
```

# ScribaDev em Blood · revisão r9

A [r9](https://github.com/parallaxiserror/ScribaDev/commit/06a130bba6edf275601bb29391f790c876b1c5ac) corrige a regressão de transcrição da r8. Mantém dois ZIPs Windows x64, CPU e CUDA embarcado, e o aplicativo macOS ARM64 com Metal. A [v1.5 estável](https://github.com/parallaxiserror/ScribaDev/releases/tag/v1.5) continua separada. Veja [como escolher e verificar a edição](desktop22.md#verificação-no-windows).

O [relatório interativo](desempenho23.html) compara a mediana e o intervalo de tempo e memória das implementações e das revisões de Blood. Baixe o HTML e abra-o localmente. Ele funciona sem conexão.

## Regressão CUDA

O [carregador do Windows](../../blood-desktop/windows/cuda.blood) da r8 chamava `cuInit` antes de carregar o runtime CUDA e o backend multiarquitetura do ggml. Na RTX 4070 testada, isso frequentemente atrasava a primeira alocação do modelo. Para isolar o efeito, rodei o executável e o motor da r6 com as DLLs multiarquitetura, troquei apenas o motor da r8 pelo da r6 e testei a r8 em pastas com e sem acentos. A lentidão acompanhou a ordem de carga do executável. Trocar apenas o motor ou o caminho não a eliminou.

Na r9, o aplicativo confere e bloqueia os arquivos locais, carrega as quatro DLLs e só então inicializa o driver e verifica o hardware antes de ativar o backend. Os hashes das quatro DLLs coincidem com os da r8. A compatibilidade com SM 7.5 ou superior, os alvos nativos SM 8.6 e 8.9, o PTX, a seleção automática e o retorno para CPU continuam ativos. A verificação completa por SHA-256 está disponível na interface e na CLI. Para exigi-la a cada carga, use `SCRIBA_VERIFY_CUDA=1`. A conferência rápida de rotina não detecta todas as alterações de mesmo tamanho.

A coluna `AllocationIntervalMs` nos [dados da regressão](regression23.csv) mede o intervalo entre as mensagens `n_langs` e `CUDA0 total size` de whisper.cpp. Inclui outras operações e o tempo de entrega do log. Entre 18 transcrições por revisão, a mediana caiu de 526 ms na r8 para 68,5 ms na r9, perto dos 73 ms da r6. O intervalo superou 500 ms em 12 das 18 execuções da r8 e em nenhuma da r9.

| Operação | r6 · SM 8.9 | r8 · multi | r9 · multi | r9 vs. r6 | r9 vs. r8 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Carga CUDA isolada | 335,5 ms | 213,6 ms | 338,9 ms | +1,0% | +58,7% |
| Transcrever 20,3 s | 858,2 ms | 1.333,8 ms | 790,6 ms | −7,9% | −40,7% |
| Transcrever 81,0 s | 1.400,6 ms | 1.816,5 ms | 1.362,0 ms | −2,8% | −25,0% |
| Transcrever 324,1 s | 2.870,3 ms | 2.891,2 ms | 2.804,4 ms | −2,3% | −3,0% |

A carga isolada usa `components --cuda`. O novo fluxo recuperou a velocidade de transcrição da r6 e aumentou o tempo do comando isolado frente à r8. O texto concatenado de cada duração foi idêntico nas três revisões. Os intervalos se sobrepõem, sobretudo nas gravações mais longas. Diferenças pequenas são compatíveis com a variação observada.

## Python, C++/Qt e Blood

Esta série foi executada em separado, com as três implementações alternadas. As medianas da r9 variam entre as séries. Valores percentuais negativos indicam menor tempo ou menor uso de memória.

### Tempo de processo em milissegundos

| Operação | Python | C++/Qt | Blood r9 | r9 vs. Python | r9 vs. C++/Qt |
| --- | ---: | ---: | ---: | ---: | ---: |
| Exibir versão | 145,4 | 55,1 | 61,4 | -57,8% | +11,4% |
| Reindexar 100 reuniões | 870,1 | 187,1 | 115,0 | -86,8% | -38,5% |
| Buscar e devolver 20 reuniões | 171,7 | 66,9 | 73,5 | -57,2% | +9,8% |
| Ler nota e transcrição | 155,9 | 107,1 | 60,1 | -61,4% | -43,9% |
| Diagnóstico com `doctor` | 1222,8 | 345,0 | 308,7 | -74,8% | -10,5% |
| CPU · 20,3 s | 1199,3 | 904,5 | 848,9 | -29,2% | -6,2% |
| CUDA · 20,3 s | 1932,3 | 850,0 | 809,8 | -58,1% | -4,7% |
| CUDA · 81,0 s | 2756,5 | 1298,6 | 1207,7 | -56,2% | -7,0% |
| CUDA · 324,1 s | 3281,3 | 3159,8 | 2995,1 | -8,7% | -5,2% |

### Memória de pico em MiB

| Operação | Python | C++/Qt | Blood r9 | r9 vs. Python | r9 vs. C++/Qt |
| --- | ---: | ---: | ---: | ---: | ---: |
| Exibir versão | 26,1 | 11,4 | 13,3 | -49,2% | +16,7% |
| Reindexar 100 reuniões | 26,1 | 27,5 | 15,0 | -42,5% | -45,3% |
| Buscar e devolver 20 reuniões | 24,0 | 12,4 | 14,4 | -39,8% | +16,7% |
| Ler nota e transcrição | 24,9 | 26,4 | 13,7 | -45,0% | -48,1% |
| Diagnóstico com `doctor` | 88,8 | 209,3 | 199,3 | +124,4% | -4,8% |
| CPU · 20,3 s | 261,7 | 171,1 | 158,7 | -39,4% | -7,3% |
| CUDA · 20,3 s | 717,1 | 455,5 | 445,9 | -37,8% | -2,1% |
| CUDA · 81,0 s | 772,7 | 512,1 | 501,6 | -35,1% | -2,0% |
| CUDA · 324,1 s | 1007,2 | 540,6 | 530,6 | -47,3% | -1,8% |

A r9 levou menos tempo que o Python nas nove operações e menos que C++/Qt em sete. A versão Qt teve os melhores resultados para `--version` e busca. O diagnóstico Python usa bem menos RAM que os diagnósticos nativos. Cada implementação faz verificações diferentes no `doctor`.

As transcrições da r9 e do C++/Qt coincidiram em todos os cenários medidos. O texto da versão Python coincidiu no trecho CUDA de 20,3 s e variou nos outros três. Verificamos a frase inicial, o dispositivo efetivo e o SHA-256 do texto concatenado. A comparação não mede WER, CER, marcações de tempo ou qualidade de diarização.

### Método

- Windows 11 x64, Core Ultra 9 185H, GeForce RTX 4070 Laptop com 8 GB e API CUDA 13.5. Testes de GPU física limitados à SM 8.9.
- [Python original 1.4.28](https://github.com/allanrmartins/ScribaDev/commit/a1b684ea1d4d2c7ddfa2d4a972c9a60eacd9237a) com CPython 3.12.16, faster-whisper 1.2.1, CTranslate2 4.9.5 e [Whisper Tiny convertido](https://huggingface.co/Systran/faster-whisper-tiny/tree/d90ca5fe260221311c53c58e660288d3deb8d356). O coletor inicia diretamente o intérprete do ambiente isolado para medir o processo real. Não inclui PyInstaller.
- C++20/Qt 6.11.3 do ZIP CUDA da v1.5 e Blood r9 do ZIP CUDA local usam whisper.cpp e o mesmo arquivo GGML Tiny. O empacotamento final da r9 adicionou os termos da NVIDIA em `licenses`. Uma comparação por SHA-256 confirmou que os binários e modelos testados permaneceram idênticos.
- Português, seis threads de CPU, beam 1, lote Python 1, VAD e diarização desligados. O [WAV em português](../../tests/fixtures/reuniao_exemplo/mic.wav) foi usado uma vez ou repetido quatro e dezesseis vezes. O modelo Tiny é externo ao pacote. Outros modelos ou reuniões reais podem ter resultados diferentes.
- Um processo por amostra, seis ordens de execução por tarefa e um aquecimento descartado para cada versão. [162 amostras das implementações](versions23.csv) e [72 das revisões](regression23.csv). Memória é a mediana dos picos do conjunto de trabalho de cada processo, sem VRAM nem soma dos processos-filhos. As medições incluem abertura e encerramento, sem instalação nem download.

### Tamanho dos artefatos

| Windows x64 | ZIP | Arquivos extraídos |
| --- | ---: | ---: |
| Ambiente Python de teste com PySide6 e CUDA | — | 2.916,60 MiB |
| C++/Qt v1.5 CUDA | 448,86 MiB | 610,92 MiB |
| Blood r9 CUDA | 483,36 MiB | 629,09 MiB |
| Blood r9 CPU | 40,10 MiB | 58,27 MiB |

O ambiente Python soma fonte, intérprete e ambiente virtual, excluindo `__pycache__`, o alias do intérprete e o modelo. A medição é de uma instalação de desenvolvimento. Os demais valores são de pacotes de distribuição. A edição CUDA da r9 ocupa 34,50 MiB a mais no ZIP que a v1.5. A DLL multiarquitetura `ggml-cuda.dll` tem 90.574.848 bytes, contra 41.613.824 bytes no ZIP Qt. Manter CUDA embarcado e cobrir mais GPUs tem um custo em disco.

## Interface e paridade funcional

- **Editor e notas** — histórico incremental com até 100 operações e orçamento de 4 MiB por pilha. Funciona para texto, inclusão e remoção de linhas e substituição em lote. Atalhos de salvar, buscar, desfazer e refazer, navegação reversa e atualização da lista de notas. A prévia compartilhada interpreta títulos, listas, tarefas, citações, separadores e blocos de código.
- **Recuperação de áudio** — a recuperação recompõe os metadados dos WAV a partir dos frames completos, respeita o início deslocado de cada faixa e dispensa uma faixa que só tenha o cabeçalho. Preserva os originais e cria uma pasta separada. Testamos uma gravação com o microfone válido e a segunda entrada vazia.
- **Atalhos e macOS** — suporte a teclas especiais, Print Screen/F13, identificação da aplicação dona da janela quando o áudio vem de um processo auxiliar do navegador e verificação prévia de permissão para captura. O menu zera a ação pendente ao inicializar.
- **Auditoria visual** — renderizamos novamente 47 estados em quatro temas, nas escalas de 100% e 150%. Os 376 pares têm dimensões iguais e alguma diferença RGB frente ao Qt. Os arquivos de métricas coincidiram byte a byte com os de [100%](visual21-100.csv) e [150%](visual21-150.csv) da r7. Os pixels divergentes somaram 21,85% e 28,03%, respectivamente, ponderados pelo tamanho das telas. A galeria não cobre todos os estados de edição e não mede o funcionamento de atalhos. O [comparador](compare21.ps1) aceita `-Revision r9` com as capturas desta revisão.

### Validação

- Windows CPU e CUDA passaram em 5/5 suítes CTest por edição, com 59 testes unitários em cada uma, 18 executados e 41 recuperados do cache. Passaram também os cinco cenários com serviços de IA simulados por edição e 27 verificações de distribuição no total. O diagnóstico `doctor --ui` dos ZIPs extraídos detectou a RTX 4070 na edição CUDA e selecionou CPU na outra.
- O [build do desktop Windows CPU](https://github.com/parallaxiserror/ScribaDev/actions/runs/52991887327/job/164076253933) e a [validação Windows da branch](https://github.com/parallaxiserror/ScribaDev/actions/runs/52991887294/job/164076253868) passaram no GitHub Actions. O [workflow de empacotamento atualizado](https://github.com/parallaxiserror/ScribaDev/actions/runs/52992946057) inclui os termos da NVIDIA na pasta `licenses`. Em builds locais, use `./tools/package-blood.ps1 -Build build/desk -CudaToolkit CAMINHO_DO_SDK` se os termos estiverem fora de `build/cuda135`.
- O [job do macOS](https://github.com/parallaxiserror/ScribaDev/actions/runs/52991887297/job/164077100853) compilou e vinculou a aplicação ARM64, conferiu dependências e assinatura ad hoc e executou o teste AppKit em um processo temporário Intel. Foram 42 ações em quatro estados de gravação e apontamento de horas. O ZIP produzido contém somente o aplicativo ARM64. Conferimos a arquitetura do executável e das quatro bibliotecas dinâmicas no arquivo baixado.
- **Validações pendentes** — executar a aplicação em [Apple Silicon](https://github.com/parallaxiserror/ScribaDev/actions/runs/52992946057/job/164079886982), testar Metal, permissões, dispositivos físicos, suspensão e retomada, detecção em chamadas reais e múltiplos monitores. O editor segue estruturado em linhas, com Markdown parcial. Recuperar o áudio após uma falha não retoma a sessão de captura. Persistem diferenças de fontes, ícones, foco e disposição dos controles e cenários avançados de apontamentos a validar.

## Reprodução dos testes

Use PowerShell 7 na raiz do worktree e prepare o ambiente Python em sessão separada. Extraia o pacote CUDA v1.5 em `build/qt23/scribadev` e os pacotes Blood nas pastas indicadas. Todos os testes usam perfis isolados. Os pacotes nativos usam `build/speech/ggml-tiny.bin` obtido pelo script de teste do projeto.

```powershell
pwsh -NoProfile -File docs/blood/prepare-python23.ps1
cmake -DSCRIBA_SPEECH_TESTS=ON -P tools/speech_model.cmake
./docs/blood/bench23.ps1 -Blood build/r9 -Regression -R6 build/r6 -R8 build/r8 -Output build/regression23.csv
./docs/blood/bench23.ps1 -Blood build/r9 -Output build/versions23.csv
./docs/blood/check23.ps1 -Regression build/regression23.csv -Versions build/versions23.csv -FailOnSlowdown
```

O [validador](check23.ps1) confere quantidade e unicidade das amostras, tempos, memória, dispositivo e igualdade do texto entre revisões de Blood. O limite opcional de 10% sobre a r6 serve de alerta para repetir o ensaio em condições controladas. O [coletor](bench23.ps1) não executa transcrições concorrentes na mesma GPU. O [ambiente Python](prepare-python23.ps1) é descartável e serve somente para medir a implementação anterior.

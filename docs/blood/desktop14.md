# ScribaDev em Blood para Windows e Apple Silicon

**Revisão experimental r6, código [2b9ac18](https://github.com/parallaxiserror/ScribaDev/commit/2b9ac18b4f6081136eab9839f6d609a5ee7d9e88).** O [desktop independente](../../blood-desktop/CMakeLists.txt) usa Blood 0.0.28 para a interface, CLI, persistência e orquestração. O C++ fica nos motores de áudio, captura, transcrição, codecs e diarização. Os pacotes dispensam Qt, Python, Cython, PySide6 e PyInstaller. A referência C++/Qt foi mantida no repositório para comparação. A versão estável v1.5 segue inalterada.

## Uso

No Windows, extraia o ZIP inteiro em uma pasta própria e abra `ScribaDevApp.exe`. A CLI é `scribadev.exe`. A variante CPU é menor. A variante CUDA inclui bibliotecas adicionais para a arquitetura **SM 8.9**, testada em uma GeForce RTX 4070 Laptop. Os pacotes não incluem um modelo de transcrição. O assistente permite escolher e baixar um modelo. TinyASR e TinyLID permanecem opcionais, com verificação de integridade.

O perfil padrão é compartilhado com a versão estável. Para separar os testes, execute no PowerShell dentro da pasta extraída.

```powershell
$perfil = New-Item -ItemType Directory -Path (Join-Path $env:TEMP "scribadev-$([guid]::NewGuid())")
$env:LOCALAPPDATA = $env:HOME = $perfil.FullName
./scribadev.exe doctor --ui
./ScribaDevApp.exe
```

## Mudanças desde [cad7770](desktop11.md)

- **Bandeja e barra de menus.** Integração com Shell_NotifyIconW e NSStatusBar. O menu permite abrir notas, pendências, apontamentos, log e configurações, iniciar ou interromper uma gravação, dividir a chamada, capturar a tela e voltar à janela. `--tray` e `--minimized` ocultam a janela se o menu estiver disponível e a configuração inicial tiver sido concluída. Use a ação de ocultar para manter o aplicativo ativo.
- **Transcrição.** Seletores de motor, idioma, modelo e dispositivo. A aba mostra WER e CER do FLEURS em português para o modelo escolhido. A opção de comparação abre a tabela ordenável com controles de download. A seção avançada reúne os parâmetros locais. A configuração de nuvem mostra o endpoint, a chave e o modelo remoto.
- **Credenciais.** O botão de colagem lê a área de transferência quando acionado. Novas chaves passam pelo DPAPI no Windows ou pelas Chaves do macOS. O formulário mantém as chaves existentes ocultas e salva o valor protegido ao confirmar. Não limpa a área de transferência nem migra chaves antigas automaticamente. O macOS cria uma entrada separada por troca para preservar backups. Descartar a edição pode deixar uma entrada sem uso.
- **Notas e horas.** Busca com espera de 170 ms e descarte de consultas superadas. A tela inicial limita as pendências exibidas e aplica o período configurado. A reindexação roda fora do fluxo principal da interface. O editor permite localizar, substituir, desfazer a última transformação e visualizar Markdown básico. O relatório de horas agrupa cliente e projeto e distingue horas confirmadas, extras, lançadas e pendentes.
- **Cadastro.** A tela de duas colunas permite cadastrar, renomear, ativar e desativar clientes, incluir aliases normalizados e administrar projetos. Renomear preserva o nome anterior como alias. A importação do histórico considera apontamentos confirmados de todos os meses. A mesclagem transfere apontamentos, aliases e projetos ao destino confirmado, unifica códigos duplicados e remove o cliente de origem em uma transação. Faça backup antes de testar em dados reais.
- **Recuperação.** Em Serviços, ou com `recover PASTA`, uma gravação interrompida ou com falha pode gerar uma pasta irmã com sufixo `_recuperada`. O reparo copia PCM em blocos, corrige os tamanhos WAV e descarta a última amostra incompleta. Os originais ficam intactos. Os prints não são duplicados.
- **Retenção.** Desativada por padrão. Com `audio.auto_retention = true` e `retention_days` positivo, a manutenção em segundo plano verifica gravações já exportadas e move os arquivos elegíveis para quarentena local uma vez por dia. **A quarentena continua ocupando espaço.** Para inspecionar antes, use `purge --days 30 --dry-run`. Veja o [procedimento de restauração](desktop11.md).
- **Atualizações.** A consulta automática ao GitHub e o comando manual em Sobre filtram versões preliminares, rascunhos e plugins. A abertura da página de versões exige ação do usuário. Não há instalação automática.
- **Aceleração.** O carregador resolve as DLLs CUDA a partir da subpasta do aplicativo. A transcrição com CPU explícita, TinyASR ou serviço remoto evita a inicialização da GPU. O diagnóstico ainda detecta os dispositivos disponíveis. A prévia local aplica a mesma política.

## Verificação no Windows

Os dois pacotes passaram na inspeção de dependências e no diagnóstico com caminho de busca restrito. O ZIP CPU extraído passou na integração, nas 69 chamadas equivalentes da CLI, na reversão diante de erro e no teste de abrir a janela pela bandeja. O pacote CUDA extraído passou em `components --cuda` e `doctor --ui`, com o dispositivo CUDA identificado. Os testes de transcrição conferem o dispositivo registrado após a inferência.

| Execução | Resultado |
| --- | --- |
| CTest Release CPU | 5 de 5 em 24,85 s |
| CTest Release CUDA | 5 de 5 em 25,20 s |
| Testes Blood com cache de vereditos desativado | 52 executados, 52 aprovados |
| Resumo, conversa e transcrição remota | 5 de 5 com servidores de teste locais |
| Compilação CPU limpa durante compilação CUDA e capturas, antes dos seletores | 68,07 s de configuração e 45,97 s de compilação |
| Compilação limpa com CUDA SM 8.9, antes do ajuste do carregador | 576,29 s de compilação |
| Recompilação final com o cadastro, em paralelo | CPU 25,38 s e CUDA 30,91 s |

Os tempos de compilação incluem cargas concorrentes e diferentes estados de cache. A integração cobre áudio de teste, prévia, recuperação WAV, exportação, codecs, diarização, Whisper, TinyASR e rejeição de plugin modificado. O teste da bandeja usa uma janela oculta e simula a ação de abrir. As chamadas de IA usam dados sintéticos.

| Distribuição Windows | ZIP em bytes | Extraído em bytes |
| --- | ---: | ---: |
| C++/Qt CPU, referência histórica | 54.638.130 | 90.931.054 |
| Blood r2 CPU | 41.973.426 | 60.941.316 |
| Blood r6 CPU | 42.028.710 | 61.050.372 |
| Blood r6 CUDA SM 8.9 | 458.000.342 | 610.554.196 |

A distribuição CPU ocupa 23,08% menos no ZIP e 32,86% menos após extração em relação à [referência histórica](desktop11.md). Os dois executáveis e as duas DLLs próprias ocupam 5.563.904 bytes, acima dos 4.657.664 bytes próprios da referência Qt. O restante da economia vem das dependências. O ZIP CPU aumentou 55.284 bytes em relação à r2.

| SHA-256 | Arquivo local |
| --- | --- |
| `907D89B1BCE69B26E09CCBD27EC22C6AE1C460572B540B6DD29BF49CA765468C` | `ScribaDev-Blood-r6-Windows-x64-CPU.zip` |
| `F1A0CDE208A4F46006F7EBA25CCDE6E8C2463D071C2E31126218283D0BC5A4B3` | `ScribaDev-Blood-r6-Windows-x64-CUDA-sm89.zip` |

## GitHub Actions

O [fluxo do desktop](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966880756) aprovou o Windows x64. O [fluxo de compilação cruzada](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966880760) gera objetos ARM64 e usa o SDK oficial em macOS Intel para verificar a montagem do pacote. A [compilação cruzada da r6](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966880760/job/163993579880) passou, incluindo linkedição com Metal, CoreAudio e diarização, geração do ícone e verificação de assinatura. O arquivo local `ScribaDev-Blood-arm64-cross-check.zip` tem 46.233.133 bytes e SHA-256 `FB20886CBF25B8673DC37EA6BA2D2D0822E1555E066B3AF794DE048146B52ED1`, igual ao emitido no runner. A inspeção do ZIP confirmou Mach-O ARM64 no executável e nas quatro bibliotecas dinâmicas. O único alvo macOS é Apple Silicon. A assinatura ad hoc permite conferir integridade local, sem notarização ou certificado Developer ID.

Na [execução ARM64 anterior à tela de cadastro](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966178590/job/163990707043), a compilação nativa e os cinco grupos do CTest passaram em macOS. O CTest levou 26,30 s. O teste separado do menu AppKit excedeu dois minutos. Na revisão seguinte o fluxo registra uma amostra da pilha se houver nova espera e separa esse teste da coleta dos benchmarks.

Na r6, o GitHub cancelou a [primeira tentativa](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966880756/job/163993052189) e a [reexecução do job ARM64](https://github.com/parallaxiserror/ScribaDev/actions/runs/52966880756/job/164000071146) antes de atribuir um runner. As duas anotações indicaram restrições de capacidade. **O ZIP de verificação cruzada da r6 não foi executado em Apple Silicon.** A causa do timeout do menu permanece sem diagnóstico. Faltam os testes nativos da r6, a validação de captura, Chaves, permissões e aceleração Metal em uso, além das medições do [coletor para Mac](../../tools/bench-blood-macos.sh).

## Comparação visual no Windows

O renderizador fora da tela percorreu 47 estados, quatro temas e duas escalas. Há [188 pares a 100%](visual14-100.csv) e [188 pares a 150%](visual14-150.csv), todos com dimensões iguais às referências. Os 376 pares têm pelo menos uma diferença RGB. A métrica é a soma dos pixels diferentes dividida pelo total de pixels do grupo. Mudanças de fonte, ícones, texto, antialiasing e disposição dos controles alteram o resultado.

| Conjunto | Blood r2 | Blood r6 |
| --- | ---: | ---: |
| Transcrição a 100% | 39,91% | 14,27% |
| Transcrição a 150% | 42,57% | 31,89% |
| Cadastro a 100% | 83,66% | 11,45% |
| Cadastro a 150% | 83,61% | 13,76% |
| Todas as telas a 100% | 26,30% | 23,71% |
| Todas as telas a 150% | 31,68% | 29,49% |

As maiores melhorias vieram das telas de cadastro de clientes e transcrição. A captura de erro simula uma falha recuperável. A maior diferença restante é a tela de falha, com 77,76% a 100% e 77,71% a 150%. O conjunto mede a renderização em zoom configurado e não cobre todos os estados de foco, teclado, monitor, DPI do sistema ou controles nativos. O [comparador local](compare14.ps1) produz um HTML autônomo com as 752 imagens, divisor ajustável e modo lado a lado.

## Desempenho no Windows

O [coletor](../../tools/bench-blood.ps1) e o [roteiro da revisão](reproduce14.ps1) alternam a ordem de execução e descartam o primeiro par por cenário. Cada linha apresenta a mediana de cinco execuções por variante, com um processo novo por execução. Valores negativos representam reduções. A duração inclui abertura e encerramento. A memória é o pico do conjunto de trabalho do processo, sem somar filhos ou memória da GPU. O tempo do lançador inclui a espera pelo filho. O pico do lançador cobre apenas o processo pai. O diagnóstico de interface não mede tempo até a primeira interação e as verificações diferem entre Qt e Blood.

A transcrição usa o [áudio sintético em português](../../tests/fixtures/reuniao_exemplo/mic.wav), seis threads configuradas, beam 1 e VAD desligado para Whisper. Whisper Tiny é um modelo de teste externo. As comparações entre versões usam o mesmo plugin TinyASR e validam a correspondência do texto entre implementações do mesmo motor. Com apenas cinco pares, variações pequenas podem refletir a carga do computador. Os resultados não estabelecem qualidade linguística nem desempenho do Large V3 Turbo.

### C++/Qt e Blood r6 em CPU

[150 medições](windows14.csv). Ler uma reunião e sincronizar horas ficaram mais rápidos. A busca em 100 reuniões e o comando de versão levaram mais tempo. A mediana do TinyASR ficou 20,14% abaixo da do Whisper Tiny no pacote Blood desta série.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 56,58 | 56,74 | 0,28% | 11,49 | 13,36 | 16,29% |
| Reindexar 100 reuniões | 122,59 | 88,97 | -27,43% | 22,86 | 14,99 | -34,40% |
| Buscar em 100 reuniões | 65,93 | 68,48 | 3,88% | 12,46 | 14,69 | 17,83% |
| Ler uma reunião | 78,41 | 60,97 | -22,25% | 22,47 | 14,41 | -35,88% |
| Ler prévia já gerada | 83,38 | 64,59 | -22,54% | 21,91 | 13,91 | -36,53% |
| Registrar horas | 93,81 | 69,23 | -26,20% | 22,91 | 14,76 | -35,57% |
| Listar horas | 87,58 | 67,44 | -23,00% | 22,59 | 14,83 | -34,35% |
| Sincronizar horas | 135,16 | 77,41 | -42,73% | 22,82 | 14,83 | -35,02% |
| Backup de horas | 82,28 | 65,55 | -20,34% | 22,61 | 14,82 | -34,46% |
| Exportar XLSX | 91,71 | 70,78 | -22,82% | 23,04 | 14,75 | -35,97% |
| Simular importação | 81,28 | 62,34 | -23,31% | 22,87 | 14,91 | -34,78% |
| Verificar via lançador | 1191,56 | 123,95 | -89,60% | 66,51 | 12,41 | -81,35% |
| Doctor com UI | 142,50 | 75,36 | -47,12% | 31,53 | 16,07 | -49,02% |
| Whisper Tiny | 810,94 | 840,72 | 3,67% | 166,35 | 158,68 | -4,61% |
| TinyASR | 715,51 | 671,37 | -6,17% | 108,74 | 106,16 | -2,37% |

### Blood r2 e Blood r6 em CPU

[170 medições](revision14.csv). O diagnóstico ficou 15,16% mais rápido. Exportar XLSX levou 7,05% a mais. Na mesma série, o tempo do Whisper caiu 2,62% e o do TinyASR variou 0,05%.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 77,25 | 72,58 | -6,05% | 13,10 | 13,36 | 1,97% |
| Reindexar 100 reuniões | 84,72 | 84,56 | -0,18% | 14,73 | 14,99 | 1,78% |
| Buscar em 100 reuniões | 55,67 | 56,05 | 0,68% | 14,43 | 14,68 | 1,79% |
| Ler uma reunião | 65,59 | 64,35 | -1,88% | 14,15 | 14,41 | 1,85% |
| Ler prévia já gerada | 59,77 | 63,28 | 5,87% | 13,66 | 13,91 | 1,89% |
| Registrar horas | 66,23 | 65,07 | -1,75% | 14,48 | 14,72 | 1,62% |
| Listar horas | 53,48 | 53,18 | -0,57% | 14,59 | 14,83 | 1,69% |
| Sincronizar horas | 75,10 | 78,29 | 4,24% | 14,48 | 14,83 | 2,43% |
| Backup de horas | 67,15 | 66,62 | -0,79% | 14,56 | 14,82 | 1,74% |
| Exportar XLSX | 74,17 | 79,40 | 7,05% | 14,49 | 14,74 | 1,75% |
| Simular importação | 56,52 | 57,61 | 1,92% | 14,70 | 14,91 | 1,38% |
| Verificar via lançador | 137,17 | 128,90 | -6,02% | 12,41 | 12,41 | 0,00% |
| Doctor com UI | 92,05 | 78,09 | -15,16% | 15,59 | 16,01 | 2,68% |
| Exportar uma nota entre 100 | 76,00 | 73,50 | -3,29% | 14,80 | 15,04 | 1,66% |
| Verificar diretamente | 105,66 | 101,08 | -4,33% | 15,10 | 15,66 | 3,67% |
| Whisper Tiny | 857,68 | 835,25 | -2,62% | 158,44 | 158,62 | 0,11% |
| TinyASR | 644,95 | 645,26 | 0,05% | 106,54 | 106,26 | -0,27% |

### Blood r2 e Blood r6 com 1.000 reuniões

[30 medições](index14.csv). A espera de digitação na interface reduz o número de consultas. A medição abaixo executa uma consulta inteira pela CLI por processo. Essa operação individual levou 0,31% a mais na r6. Reconstruir o índice de 1.000 reuniões levou 4,54% a mais.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Reindexar 1.000 reuniões | 258,41 | 270,15 | 4,54% | 15,91 | 16,19 | 1,77% |
| Exportar uma nota entre 1.000 | 69,22 | 70,38 | 1,69% | 14,79 | 15,04 | 1,69% |
| Buscar em 1.000 reuniões | 58,70 | 58,88 | 0,31% | 14,42 | 14,67 | 1,73% |

### CPU forçada e CUDA automática no mesmo ZIP

[20 medições](gpu14.csv). A referência força CPU com `--cpu`. A outra coluna usa a seleção automática e exige `whisper_device=cuda` nos metadados. O teste usa um perfil isolado e confere a presença de “Bom dia”. A segunda entrada repete o PCM da primeira quatro vezes e atualiza as durações. Não representa uma reunião diferente. Na amostra curta, as medianas diferiram menos de 1 ms. Com 81 segundos, CUDA reduziu a mediana em 40,86%, com aumento de memória residente. A execução inclui a carga das DLLs e do modelo em cada processo.

| Operação | CPU ms | CUDA ms | Δ tempo | CPU MiB | CUDA MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper Tiny, 20,3 s | 883,33 | 882,49 | -0,10% | 158,66 | 449,73 | 183,46% |
| Whisper Tiny, 81,0 s | 2671,72 | 1580,10 | -40,86% | 221,23 | 499,16 | 125,62% |

## Como reproduzir

A [receita de compilação](desktop.md) descreve os pré-requisitos. Para a variante CUDA use o toolkit correspondente, `-DSCRIBA_CUDA=ON` e `-DCMAKE_CUDA_ARCHITECTURES=89` em uma pasta de build separada. A compilação local usou CUDA 13.5. Os comandos abaixo presumem pacotes extraídos, a referência Qt em `build/cpp`, Whisper Tiny em `build/speech` e o plugin verificado. O roteiro exige o SHA-256 do executável da r2 para evitar identificar uma referência diferente como `cad7770`.

```powershell
./tools/compare-blood-cli.ps1 -Candidate dist/r6
./docs/blood/reproduce14.ps1 -Candidate dist/r6 -Previous dist/r2 -TinyPlugin build/plugin/api10-r1 -Cuda dist/r6-cuda
./dist/r6/scribadev.exe --capture-set build/frames100
./dist/r6/scribadev.exe --capture-set build/frames150 --zoom-150
./tools/audit-blood-desktop.ps1 -Frames build/frames100 -Reference build/ui-four/cpp/reference -Csv docs/blood/visual14-100.csv
./tools/audit-blood-desktop.ps1 -Frames build/frames150 -Reference build/ui-four/cpp/scale-1.5/reference -Csv docs/blood/visual14-150.csv
./docs/blood/compare14.ps1 -Frames100 build/frames100 -Frames150 build/frames150
```

Crie pastas de captura vazias antes de gerar imagens. Para uma máquina sem GPU compatível, omita o argumento `-Cuda`. Os arquivos CSV de desempenho ficam em `build/r6-results` por padrão.

## Limites de paridade

Ainda há diferenças de disposição, ícones, estilo, navegação por teclado e diálogos em relação à referência. O editor cobre um subconjunto de Markdown e de desfazer. A recuperação copia áudio PCM disponível, sem retomar uma sessão após falha fatal. As ações avançadas de horas, filtros, estado de fechamento, opções de gravação, atalhos globais e detecção de chamadas precisam de conferência fluxo a fluxo. A captura real do microfone e do sistema, o ciclo de suspensão e retorno, a primeira autorização de acesso e o funcionamento contínuo em dois monitores precisam de ensaio em hardware. Os resultados automatizados não certificam paridade integral.

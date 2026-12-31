# ScribaDev em Blood · revisão r7

> Histórico da r7. Para os pacotes atuais com CUDA embarcado ou CPU e as instruções de verificação, consulte a [revisão r8](desktop22.md).

O [código 28fc714](https://github.com/parallaxiserror/ScribaDev/commit/28fc714f59af35d382574160cbc7bc7fca4c7da8) usa uma distribuição por plataforma. O [pacote Windows x64 do Actions](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140840) tem CPU e carrega CUDA sob demanda. O [pacote de validação do macOS ARM64](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140814) inclui Metal. Os artefatos do Actions expiram. A [v1.5 estável](https://github.com/parallaxiserror/ScribaDev/releases/tag/v1.5) continua separada. Consulte o [relatório da r6](desktop14.md) para o histórico.

## CUDA no Windows

1. Extraia o ZIP inteiro e inicie `ScribaDevApp.exe`. A CPU funciona sem instalar o componente. O primeiro uso requer escolher ou fornecer um modelo de transcrição.
2. No assistente, confira o nome da GPU, memória, capacidade de computação e versão da API aceita pelo driver. A opção de download pode ser desmarcada. Em Configurações → Transcrição, use o motor local, selecione um modelo Whisper e clique em **Baixar CUDA**. Mantenha **Automático** para usar o acelerador quando disponível.
3. Para conferir o resultado, use **Verificar** ou execute `scribadev.exe doctor --ui`. Para uma reunião, confira o campo `whisper_device` de `meta.json`. A disponibilidade do dispositivo no diagnóstico e a execução efetiva da inferência são verificações distintas.
4. É possível reparar ou remover o componente na mesma aba. Feche as transcrições antes da remoção. A configuração e os modelos permanecem no perfil.

O desktop consulta a primeira GPU exposta pelo driver CUDA no Windows x64. O perfil recomendado para NVIDIA compatível com pelo menos 3.000 MiB de VRAM usa Large V3 Turbo. As escolhas já salvas têm precedência. Em outras máquinas, a recomendação usa RAM, núcleos e disponibilidade de Metal. TinyASR e TinyLID continuam opcionais e usam CPU. A transcrição com CPU explícita, TinyASR ou nuvem dispensa a carga das DLLs CUDA.

A r1 cobre SM 7.5 ou superior. SM 8.6 e 8.9 têm código de máquina e aceitam API de driver CUDA 13.0 ou superior. Para as demais arquiteturas o instalador exige 13.5 para o código PTX. A primeira execução com PTX pode incluir compilação pelo driver. O teste físico desta revisão cobriu SM 8.9. A versão da API exibida pelo aplicativo é diferente do número comercial do driver NVIDIA.

### CLI e perfil isolado

O perfil de usuário é compartilhado com a versão estável por padrão. Para experimentar sem alterar o perfil habitual, abra o PowerShell na pasta extraída e execute o trecho abaixo. A instalação é opcional e requer acesso à internet.

```powershell
$perfil = New-Item -ItemType Directory -Path (Join-Path $env:TEMP "scribadev-$([guid]::NewGuid())")
$env:LOCALAPPDATA = $env:HOME = $perfil.FullName
./scribadev.exe components --cuda --info
./scribadev.exe components --cuda --install
./scribadev.exe components --cuda --check
./scribadev.exe doctor --ui
```

Para remover a versão atual, use `./scribadev.exe components --cuda --remove`. Para instalar sem conexão, use `./scribadev.exe components --cuda --from PASTA_ABSOLUTA`. A pasta deve conter `manifest.json`, `manifest.sig`, `ggml-cuda.dll` do [componente r1](https://github.com/parallaxiserror/ScribaDev/releases/tag/blood-cuda-ggml182-r1) e os arquivos oficiais [cuda_cudart.zip](https://developer.download.nvidia.com/compute/cuda/redist/cuda_cudart/windows-x86_64/cuda_cudart-windows-x86_64-13.5.76-archive.zip) e [libcublas.zip](https://developer.download.nvidia.com/compute/cuda/redist/libcublas/windows-x86_64/libcublas-windows-x86_64-13.11.0.59-archive.zip) com esses nomes. O instalador usa curl e tar do System32. O kit de desenvolvimento CUDA é necessário apenas para compilar o componente.

### Integridade e distribuição

- O [instalador](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/blood-desktop/windows/cuda_install.blood) baixa o manifesto e a assinatura via HTTPS. O [carregador](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/blood-desktop/windows/cuda.blood) verifica Ed25519 com a chave pública incluída no aplicativo antes de usar os dados. Verifica também versão, plataforma, ABI, nomes, tamanhos e hashes. A assinatura protege o manifesto. O ZIP do aplicativo Windows não possui assinatura Authenticode.
- As bibliotecas NVIDIA vêm diretamente do fornecedor. Os dois arquivos compactados têm SHA-256 fixado no aplicativo. O instalador extrai apenas as três DLLs esperadas. A versão preparada é verificada antes de substituir a instalação anterior. Um bloqueio serializa instalação e remoção.
- O diretório ativo fica em `%LOCALAPPDATA%\ScribaDev\plugins\cuda\blood-cuda-ggml182-r1`. A cada carga, a verificação SHA-256 usa blocos de 1 MiB e mantém os arquivos bloqueados contra escrita até o carregamento. Um arquivo extra impede a carga e a remoção automática. Downloads inválidos são descartados. A falta do plugin, uma falha de integridade ou uma falha de inferência local permitem voltar à CPU.
- O [workflow do acelerador](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/.github/workflows/blood-cuda.yml) é independente do [desktop](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/.github/workflows/blood-desktop.yml). A compilação do desktop dispensa NVCC. A distribuição rejeita DLLs CUDA no ZIP principal. O build do componente usa Whisper 1.8.2 e CUDA 13.5.1. O [gerador](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/tools/blood-cuda.mjs) verifica os runtimes e produz um manifesto assinado e uma chave pública para revisão. O workflow produz um candidato com chave efêmera. Para outra versão, atualize o identificador no gerador e no carregador, revise a chave e os artefatos e compile o desktop com a chave daquela versão. Um candidato do CI com outra chave não substitui a r1.
- A r1 publicada foi compilada e testada localmente. O [job de compilação independente](https://github.com/parallaxiserror/ScribaDev/actions/runs/52974224706) passou e gerou um candidato separado para Windows x64. A r1 usa a chave revisada junto com o desktop. O download em um perfil vazio levou 66,92 s nesta conexão, incluindo descompactação, validação e carga. A transferência totalizou 476.213.247 bytes (454,15 MiB) e a instalação do componente ocupa 598.460.380 bytes (570,74 MiB). Reserve espaço para os arquivos temporários e uma eventual versão anterior.

## Interface e recursos

- **Gravação.** Os seletores listam microfones e saídas do sistema e guardam o identificador do dispositivo. Há seleção de Opus, FLAC ou WAV. O teste manual mostra os dois níveis por até 15 segundos, sem criar um arquivo de áudio. Os motores WASAPI e CoreAudio fornecem a medição. A troca de aba ou saída interrompe o teste.
- **Falhas.** A janela de erro permite copiar a mensagem, consultar o log, exportar um TXT em Documentos e abrir o formulário do GitHub. O TXT contém versão, plataforma e mensagem do erro. Nenhum relatório é enviado automaticamente.
- **macOS.** O teste de NSStatusBar lê a ação síncrona do menu antes de aguardar a renderização de uma janela oculta. A captura real, a resposta do menu e o desempenho de Metal exigem execução em hardware Apple.

## Verificação e tamanhos

O Windows passou nas cinco suítes CTest em 26,87 s. Foram 54 testes unitários sem cache, cinco cenários com serviços de IA simulados, integração do ZIP extraído, 69 chamadas equivalentes de CLI com reversão e o teste de bandeja em janela oculta. O [teste de CUDA](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/tools/test-blood-cuda.ps1) executou 28 verificações na RTX 4070 Laptop. Alterações de um byte no manifesto, na assinatura e em cada DLL foram rejeitadas. Também foram exercitados diretório com espaço e acento, substituição inválida, arquivo inesperado, reparo e remoção. Um perfil novo baixou a r1 da internet. Em outro perfil, a transcrição de um áudio em português registrou CUDA.

O alvo principal foi configurado em 65,64 s e compilado em 43,90 s com quatro tarefas simultâneas. O componente com vários alvos CUDA foi configurado em 34,6 s e compilado em 1.196,99 s com sete tarefas. Os tempos incluem concorrência com outras compilações e capturas. O custo do NVCC só se aplica à construção do componente.

| Pacote Windows | ZIP em bytes | Extraído em bytes |
| --- | ---: | ---: |
| C++/Qt CPU de referência | 54.638.130 | 90.931.054 |
| Blood r6 CPU | 42.028.710 | 61.050.372 |
| Blood r6 CUDA SM 8.9 | 458.000.342 | 610.554.196 |
| Blood r7 unificado | 42.085.846 | 61.166.596 |

O ZIP inicial é 90,81% menor que a edição CUDA r6 e 0,14% maior que a edição CPU r6. Com a aceleração completa, aplicativo e plugin ocupam 659.626.976 bytes, acima da antiga edição CUDA para uma única arquitetura.

| Arquivo analisado | SHA-256 |
| --- | --- |
| Windows x64 r7 local | `1A1759AA2F9A141CE99561EF87979BFBE61142624BDDA1BD5DD271E0E1704697` |
| Windows x64 r7, ZIP interno do Actions | `3FC79F33806AAFB2DB1991DAA456710ABC88F94F525874007B86767D08473D83` |
| macOS ARM64 r7, ZIP interno do Actions | `F2ECF190CE9D248B950FBF0F7CE0612F998C80BEC7875E4BF4D5310750302B57` |
| GGML CUDA r1 | `138e678dd28dac8638902ca047f0123917e80f8751e8866840e4a1d42c80b747` |

O [Windows do Actions](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140840/job/164020419252) também passou. O ZIP Windows produzido no CI também carregou o plugin da r1 e passou em `doctor --ui` após o download. Com `CUDA_VISIBLE_DEVICES=-1`, o diagnóstico local confirmou a disponibilidade apenas da CPU e a interface permaneceu funcional. A [compilação cruzada](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140814/job/164021082385) validou o pacote ARM64, dependências, ícones e assinatura ad hoc. O executável e as duas bibliotecas de motores foram conferidos como Mach-O ARM64 após o download.

O GitHub cancelou os jobs nativos em [macos-latest](https://github.com/parallaxiserror/ScribaDev/actions/runs/52974224628/job/164017362269) e [macos-15](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140840/job/164020418801) por falta de capacidade de runners ARM64. A [nova tentativa em Apple Silicon](https://github.com/parallaxiserror/ScribaDev/actions/runs/52975140840/job/164027816160) também foi cancelada antes de iniciar, com o mesmo aviso de infraestrutura. O ZIP de validação não comprova a execução no dispositivo. Os benchmarks desta revisão cobrem o Windows.

## Auditoria visual

A auditoria cobre 47 estados em quatro temas e duas escalas. Os 376 pares têm as mesmas dimensões das referências e todos ainda apresentam alguma diferença RGB. As imagens são de renderização fora da tela no Windows. As 24 capturas das três telas alteradas foram reconferidas com o ZIP extraído, com hashes idênticos aos da auditoria. A porcentagem mede pixels RGB diferentes divididos pelo total de pixels do grupo. Não mede cobertura funcional.

| Conjunto | r6 | r7 |
| --- | ---: | ---: |
| Janela de erro | 77,72% | 10,63% |
| Configurações de gravação | 49,11% | 38,09% |
| Assistente, etapa de hardware | 9,21% | 9,56% |
| Todas as telas | 27,46% | 25,86% |

A prévia de perfil ainda difere em 48,67% dos pixels a 100% e 54,02% a 150%. As outras maiores divergências incluem a aba de IA e os controles flutuantes. As planilhas de [100%](visual21-100.csv) e [150%](visual21-150.csv) alimentam o [comparador](compare21.ps1), com 752 imagens. O comando `--capture-set PASTA --only=settings-0` permite gerar só uma tela nos quatro temas em uma pasta vazia. Use `--zoom-150` para a segunda escala.

## Desempenho no Windows

Para explorar os resultados, salve o [comparativo interativo](desempenho21.html) e abra-o no navegador. Os resultados comparam processos novos em um Core Ultra 9 185H com GeForce RTX 4070 Laptop de 8 GB. O [coletor](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/tools/bench-blood.ps1) e o [roteiro da r7](reproduce21.ps1) alternam a ordem, descartam o aquecimento e medem cinco rodadas por variante. As tabelas trazem medianas e variação percentual em relação à referência. Valores negativos indicam uma redução de tempo ou de memória. O pico corresponde ao conjunto de trabalho do processo no Windows, sem somar processos filhos ou VRAM. A verificação via lançador espera pelo processo filho e mede apenas a memória do pai. O diagnóstico executa verificações diferentes em cada implementação. Essas duas medidas não representam tempo até a primeira interação.

São 405 medições distintas, com 350 de uso geral, 45 de transcrição no teste específico de GPU e 10 de carregamento. A série CUDA r7 aparece em duas tabelas. As linhas de base de cada experimento foram coletadas em momentos diferentes. Compare as colunas de uma mesma tabela. Variações pequenas ou resultados isolados com apenas cinco repetições podem refletir a carga da máquina.

### C++/Qt comparado ao Blood r7

[150 medições](windows21.csv). Reindexação, leitura de reunião e sincronização de horas foram mais rápidas na r7. A consulta de versão, a busca em 100 reuniões, o diagnóstico e a transcrição com Whisper Tiny em CPU foram mais lentos.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 58,52 | 59,33 | 1,39% | 11,48 | 13,34 | 16,19% |
| Reindexar 100 reuniões | 122,32 | 91,02 | -25,59% | 22,85 | 15,02 | -34,29% |
| Buscar em 100 reuniões | 58,93 | 62,09 | 5,37% | 12,45 | 14,68 | 17,88% |
| Ler uma reunião | 76,29 | 53,70 | -29,60% | 22,47 | 14,43 | -35,76% |
| Ler prévia já gerada | 82,67 | 63,83 | -22,79% | 21,91 | 13,93 | -36,41% |
| Registrar horas | 96,97 | 69,15 | -28,68% | 22,90 | 14,76 | -35,55% |
| Listar horas | 81,59 | 57,50 | -29,53% | 22,59 | 14,84 | -34,29% |
| Sincronizar horas | 147,32 | 79,58 | -45,98% | 22,78 | 14,85 | -34,81% |
| Backup de horas | 114,63 | 92,11 | -19,65% | 22,60 | 14,82 | -34,45% |
| Exportar XLSX | 140,18 | 102,74 | -26,71% | 23,04 | 14,76 | -35,94% |
| Simular importação | 90,71 | 62,73 | -30,85% | 22,86 | 14,95 | -34,60% |
| Verificar via lançador | 1286,26 | 140,00 | -89,12% | 65,86 | 12,40 | -81,17% |
| Doctor com UI | 223,90 | 327,53 | 46,29% | 31,48 | 39,87 | 26,66% |
| Whisper Tiny | 889,93 | 901,19 | 1,27% | 166,30 | 158,70 | -4,58% |
| TinyASR | 588,84 | 560,95 | -4,74% | 108,70 | 106,26 | -2,25% |

### Blood r6 comparado ao Blood r7

[170 medições](revision21.csv). O diagnóstico passou a consultar o driver NVIDIA mesmo sem o componente instalado. Nesta série, o tempo mediano cresceu 47,47 ms e o pico aumentou 24,19 MiB. A verificação da interface sem a sondagem de hardware caiu de 105,11 para 98,60 ms. A consulta experimental via NVML ficou mais lenta neste computador e foi descartada.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 73,21 | 81,17 | 10,87% | 13,35 | 13,35 | -0,03% |
| Reindexar 100 reuniões | 120,84 | 124,88 | 3,34% | 14,98 | 15,03 | 0,31% |
| Buscar em 100 reuniões | 77,84 | 78,01 | 0,22% | 14,69 | 14,68 | -0,03% |
| Ler uma reunião | 70,26 | 77,38 | 10,14% | 14,40 | 14,44 | 0,27% |
| Ler prévia já gerada | 61,59 | 59,22 | -3,84% | 13,91 | 13,92 | 0,08% |
| Registrar horas | 75,62 | 74,12 | -1,98% | 14,71 | 14,77 | 0,35% |
| Listar horas | 69,50 | 66,87 | -3,77% | 14,84 | 14,85 | 0,11% |
| Sincronizar horas | 84,07 | 86,20 | 2,54% | 14,84 | 14,86 | 0,13% |
| Backup de horas | 71,76 | 69,84 | -2,67% | 14,82 | 14,77 | -0,29% |
| Exportar XLSX | 113,67 | 108,84 | -4,24% | 14,74 | 14,77 | 0,21% |
| Simular importação | 85,31 | 85,39 | 0,10% | 14,90 | 14,95 | 0,31% |
| Verificar via lançador | 223,94 | 192,00 | -14,26% | 12,40 | 12,41 | 0,03% |
| Doctor com UI | 98,42 | 145,89 | 48,24% | 16,06 | 40,25 | 150,67% |
| Exportar uma nota entre 100 | 98,70 | 94,97 | -3,78% | 15,04 | 15,06 | 0,16% |
| Verificar diretamente | 105,11 | 98,60 | -6,20% | 15,71 | 15,71 | -0,02% |
| Whisper Tiny | 868,51 | 871,14 | 0,30% | 158,65 | 158,67 | 0,01% |
| TinyASR | 807,50 | 615,67 | -23,76% | 106,29 | 106,22 | -0,07% |

### Índice com 1.000 reuniões, r6 comparada à r7

[30 medições](index21.csv). As diferenças nas medianas de tempo ficaram abaixo de 2%.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Reindexar 1.000 reuniões | 266,18 | 267,37 | 0,45% | 16,18 | 16,21 | 0,19% |
| Exportar uma nota entre 1.000 | 83,41 | 81,83 | -1,89% | 15,03 | 15,06 | 0,23% |
| Buscar em 1.000 reuniões | 63,96 | 64,86 | 1,41% | 14,67 | 14,67 | 0,00% |

### Transcrição local

O [áudio de teste em português](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/tests/fixtures/reuniao_exemplo/mic.wav) tem cerca de 20,3 s. Os outros cenários repetem o PCM quatro e dezesseis vezes. O teste usa Whisper Tiny externo, seis threads configuradas, beam 1 e VAD desligado. A validação exige o dispositivo correto nos metadados e a expressão “Bom dia” no texto. As medições incluem abertura, validação, inicialização e inferência. Elas não estimam a qualidade linguística nem os tempos do Large V3 Turbo.

#### CPU comparada à CUDA na r7

[Resultados por rodada](gpu21.csv). A CPU ganhou nos testes de 20,3 e 81 s. Com 324,1 s de áudio a GPU reduziu a mediana de 11,18 s para 6,27 s e quase dobrou o pico de memória do processo. Não é possível inferir um limite exato de duração a partir dessas três amostras.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper Tiny, 20,3 s | 967,75 | 2549,22 | 163,42% | 158,70 | 448,32 | 182,50% |
| Whisper Tiny, 81,0 s | 2552,58 | 3026,85 | 18,58% | 221,25 | 501,74 | 126,77% |
| Whisper Tiny, 324,1 s | 11181,71 | 6266,56 | -43,96% | 272,00 | 534,73 | 96,59% |

#### CUDA embarcada na r6 comparada ao plugin da r7

[Resultados por rodada](plugin21.csv). A r6 foi mais rápida nos três casos. A r7 ocupa menos espaço antes da instalação de CUDA, abrange mais arquiteturas de GPU e valida os arquivos a cada carga. A r6 testada usa o pacote específico para SM 8.9.

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whisper Tiny, 20,3 s | 961,98 | 2549,22 | 165,00% | 449,80 | 448,32 | -0,33% |
| Whisper Tiny, 81,0 s | 1615,33 | 3026,85 | 87,38% | 499,20 | 501,74 | 0,51% |
| Whisper Tiny, 324,1 s | 3581,68 | 6266,56 | 74,96% | 539,06 | 534,73 | -0,80% |

O [teste de carga](load21.ps1) executou `components --cuda` sem transcrever. A mediana foi **307,05 ms na r6 e 1.284,17 ms na r7**, uma diferença de 977,13 ms ([10 medições](load21.csv)). O teste inclui criação do processo, inicialização do driver, validação e carga. Ele não isola o tempo do SHA-256. No áudio mais longo, o tempo da r7 variou de 4,48 a 6,38 s. O custo da carga por si só não explica a diferença total entre as versões. A gravação real pode ter outro comportamento, especialmente com o motor de prévia mantido em memória.

## Como repetir

Use PowerShell 7 com CMake e as ferramentas de desenvolvimento do Visual Studio no PATH. Prepare as dependências conforme o [workflow do desktop](https://github.com/parallaxiserror/ScribaDev/blob/28fc714f59af35d382574160cbc7bc7fca4c7da8/.github/workflows/blood-desktop.yml) e extraia os pacotes em diretórios distintos. Para habilitar as comparações de CUDA, use uma GPU compatível e a pasta com os cinco arquivos de instalação offline. A versão anterior de referência é o ZIP r6 com o executável de SHA-256 `761BC3514819A03F3BB10577472EA9DF7607ED7E1FF50872319A1A39A97C19BE`.

```powershell
./tools/compare-blood-cli.ps1 -Candidate dist/r7
./tools/test-blood-cuda.ps1 -Exe dist/r7/scribadev.exe -Source build/source21
./docs/blood/reproduce21.ps1 -Candidate dist/r7 -Previous dist/r6 -Reference build/cpp -TinyPlugin build/tinyasr/api10-r1 -CudaSource build/source21 -PreviousCuda dist/r6-cuda
# Perfil de teste com o componente r1 instalado
./docs/blood/load21.ps1 -Candidate dist/r7 -PreviousCuda dist/r6-cuda -TestProfile $perfil
./docs/blood/compare21.ps1 -Frames100 build/frames100 -Frames150 build/frames150
```

## Pendências de paridade

Ainda há diferenças de disposição, fontes, ícones, teclado, foco, prévia de perfil e controles flutuantes. O editor tem suporte parcial a Markdown e desfazer. A recuperação de áudio não retoma uma sessão que sofreu falha fatal. Os fluxos avançados de apontamentos, atalhos, detecção de chamadas, privacidade, retomada após suspensão e gravação contínua com dois monitores exigem validação adicional. O teste de níveis foi implementado e compilado para as duas plataformas. O funcionamento com entradas e saídas físicas e as permissões de captura ainda precisam de validação em hardware. Não há certificação de paridade integral.

# ScribaDev em Blood · revisão do desktop independente

> Veja a [revisão r6 com bandeja, CUDA, validação no macOS e medições mais recentes](desktop14.md).

O alvo [blood-desktop](../../blood-desktop/CMakeLists.txt) compila a interface, a CLI e a lógica da aplicação em Blood 0.0.28. O pacote Windows x64 para CPU passou na inspeção de dependências e nos testes após extração. Ele funciona sem Qt, Python, Cython, PySide6 ou PyInstaller. A [versão anterior](desktop.md) e o código Qt em `native/` continuam disponíveis para comparação. A v1.5 publicada não mudou.

## O que mudou

- **Gravação.** Painel flutuante, contador de participantes, reinício, atalhos e pergunta sobre as outras vozes quando ativada nas preferências de diarização. O painel é aberto no lugar da janela principal. A prévia local usa um processo separado, lê trechos completos do WAV em crescimento e escreve JSONL por faixa. O painel principal mostra até cinco falas. Para evitar reler o histórico, a interface verifica os tamanhos e lê até 8 KiB do fim de cada faixa quando há mudanças. A prévia depende de `whisper.live` e de um motor local instalado.
- **Imagens.** Captura explícita durante a gravação com GDI no Windows e `screencapture` no Mac. A nota e a exportação usam caminhos relativos para as imagens. O atalho de captura só é registrado durante a gravação.
- **Notas.** A conversa permite alternar entre a ata e a transcrição e limpar o histórico da janela. Cada pergunta é enviada com o material escolhido, sem o histórico da conversa. A lista de pendências busca por texto ou cliente e permite resolver, dispensar, arquivar e reabrir itens.
- **Horas.** Abas de apontamentos, sugestões, itens a lançar e cadastro. Confirmação ou rejeição de sugestões, marcação de lançamento e cadastro de clientes e projetos gravam no SQLite.
- **Modelos e diagnóstico.** A confirmação do TinyASR calcula os tamanhos do download e da instalação a partir do manifesto da plataforma. TinyASR e TinyLID continuam opcionais, com checagem SHA-256. Nenhum modelo de transcrição foi incluído no ZIP. A área Sobre contém as novidades. Erros recuperáveis dão acesso ao log e ao diagnóstico.
- **Índice.** Após salvar ou exportar uma nota, o índice existente atualiza a reunião e suas relações em uma transação, preservando o identificador. A primeira criação e o comando `reindex` continuam reconstruindo a base. A integração testa a alteração com os metadados de outra reunião temporariamente inválidos e verifica a busca e o identificador.
- **Distribuição.** O lançador gráfico do Windows tem 150.016 bytes e abre o executável vizinho por caminho absoluto sem console. A linha de comando conserva as aspas. O script do Mac cria um link relativo para o mesmo executável dentro do aplicativo.

## Uso e cuidados

Extraia **todo** o ZIP e abra `ScribaDevApp.exe`. A CLI é `scribadev.exe`. O perfil padrão é compartilhado com a versão estável. Para experimentar em uma conta existente, é possível isolar o perfil nesta sessão de PowerShell.

```powershell
$perfil = New-Item -ItemType Directory -Path (Join-Path $env:TEMP "scribadev-$([guid]::NewGuid())")
$env:LOCALAPPDATA = $env:HOME = $perfil.FullName
./scribadev.exe doctor --ui
./ScribaDevApp.exe
```

- `--minimized` abre em modo compacto após a configuração inicial. `autostart on` e `autostart off` controlam a inicialização na conta atual. No Windows, `shortcut` aceita `--desktop-only` e `--start-menu-only`. Os testes não ativaram a inicialização real da conta.
- `purge --days 30 --dry-run` lista gravações elegíveis. Sem `--dry-run`, move artefatos reconhecidos para `.scriba-retention-<instante>` dentro da pasta de cada gravação. Exige nota exportada, transcrição e metadados de conclusão. Preserva as imagens em `prints/` e a exportação. Ignora pastas com arquivos estranhos ou bloqueio de gravação. **A quarentena ocupa espaço em disco** e não equivale à lixeira do sistema. Para recuperar, com o programa fechado, devolva os arquivos à pasta original sem sobrescrever arquivos novos e execute `reindex`.

## Validação e limites

- Windows x64, Release CPU, Ninja com oito tarefas e dependências em cache. Configuração limpa em **52,65 s**, compilação em **29,26 s**. A geração de capturas rodava em paralelo. Os tempos históricos da referência C++/Qt são 58,14 s e 69,32 s, com condições de cache, alvos e carga diferentes.
- Cinco grupos do CTest aprovados em 23,53 s, incluindo 43 testes Blood. O comparador confirmou 69 chamadas equivalentes e reversão após falha. O pacote extraído passou no teste de integração com o mesmo executável da auditoria visual. Os testes de resumo, pergunta e transcrição em nuvem usaram servidores locais compatíveis. A integração exercitou Whisper Tiny e TinyASR em CPU, prévia em WAV, diarização, áudio compactado, corte, rejeição de plugin adulterado e preservação de dados na retenção.
- macOS ARM64 passou em `blood check`, emissão de IR e compilação de 181 objetos Mach-O pelo Clang para macOS 14.2. O Bash validou a sintaxe do empacotador. Faltam linkedição com SDK Apple, assinatura, execução, permissões e medições nativas. Não há ZIP macOS validado nesta revisão.
- A captura real do desktop e do microfone, a detecção de chamadas, as teclas globais, o login automático, a interação contínua com o painel e os caminhos CUDA e Metal precisam de ensaio em hardware. Continuam incompletos a bandeja, as atualizações, a recuperação de falhas fatais, a retenção agendada, os relatórios, a edição avançada de notas e parte dos filtros, preferências e ações de horas.

## Auditoria visual

O renderizador do aplicativo gerou **47 estados × 4 temas × 2 escalas**. Os [188 casos em 100%](visual11-100.csv) e os [188 em 150%](visual11-150.csv) foram confrontados com a referência Qt. Nenhuma imagem faltou ou apresentou dimensões diferentes. Todas tiveram diferenças RGB. A fração de pixels diferentes foi 26,30% no primeiro grupo e 31,68% no segundo, ponderada pelo tamanho das imagens.

São cenas de teste com dados controlados e zoom da aplicação em superfície fora da tela. Mudanças de texto, ícones, margens, fontes e antialiasing afetam essa contagem. A auditoria inclui um erro recuperável na comparação com a tela de falha e um aviso no painel compacto. Essas comparações não demonstram recuperação de uma queda do processo, paridade de cliques, DPI nativo ou igualdade visual.

## Desempenho no Windows

O [coletor](../../tools/bench-blood.ps1) alternou a ordem dos processos, descartou um par de aquecimento por tarefa e mediu cinco pares. As tabelas usam medianas de tempo de criação até encerramento em milissegundos e pico do conjunto de trabalho individual em MiB. A variação é relativa à referência de cada tabela. Valores negativos indicam redução. O pico não inclui processos filhos. Na linha do lançador, o tempo inclui a espera pelo filho, mas a memória é só a do lançador. O teste direto evita essa assimetria entre as duas revisões Blood. Os diagnósticos percorrem conjuntos de verificações diferentes e não medem o tempo até a primeira janela utilizável.

As transcrições usam o [mesmo áudio curto em português](../../tests/fixtures/reuniao_exemplo/mic.wav), seis threads configuradas, beam 1 e VAD do Whisper desligado. A coleta inclui carregamento e gravação e rejeita transcrições vazias ou com texto divergente entre versões do mesmo motor. Cinco pares e uma amostra não bastam para generalizar a reuniões longas, Large V3 Turbo ou GPU.

### Comparação com C++/Qt

Em relação a `cef122f`, reindexar e sincronizar horas levaram 29,87% e 37,83% menos tempo. A busca levou 9,88% mais tempo e o comando de versão, 11,48% mais. O Whisper ficou próximo da referência. [150 medições brutas](windows11.csv).

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 53,20 | 59,31 | 11,48% | 11,48 | 13,10 | 14,13% |
| Reindexar 100 reuniões | 112,05 | 78,57 | -29,87% | 22,86 | 14,72 | -35,58% |
| Buscar em 100 reuniões | 54,80 | 60,22 | 9,88% | 12,45 | 14,43 | 15,87% |
| Ler uma reunião | 74,74 | 54,18 | -27,52% | 22,47 | 14,14 | -37,05% |
| Ler prévia já gerada | 72,18 | 55,56 | -23,03% | 21,91 | 13,65 | -37,68% |
| Registrar horas | 87,65 | 67,45 | -23,05% | 22,91 | 14,48 | -36,79% |
| Listar horas | 91,76 | 65,55 | -28,57% | 22,60 | 14,58 | -35,47% |
| Sincronizar horas | 121,24 | 75,38 | -37,83% | 22,78 | 14,60 | -35,91% |
| Backup de horas | 87,25 | 67,29 | -22,87% | 22,60 | 14,56 | -35,59% |
| Exportar XLSX | 89,49 | 71,65 | -19,93% | 23,04 | 14,48 | -37,13% |
| Simular importação | 78,62 | 60,67 | -22,83% | 22,87 | 14,67 | -35,87% |
| Verificar via lançador | 1163,81 | 133,83 | -88,50% | 66,69 | 12,41 | -81,40% |
| Doctor com UI | 147,97 | 90,98 | -38,52% | 31,48 | 15,61 | -50,40% |
| Whisper Tiny | 832,26 | 830,84 | -0,17% | 166,27 | 158,39 | -4,74% |
| TinyASR | 506,63 | 478,05 | -5,64% | 108,79 | 106,60 | -2,01% |

### Comparação com o desktop Blood anterior

A comparação separada com `a2ecfcc` mostra o efeito das mudanças desde o primeiro desktop independente. O tempo da exportação em uma base de 100 reuniões caiu 23,39%. O teste pelo lançador levou 57,13 ms a mais, incluindo a criação do segundo processo e as verificações adicionais. No teste direto, a diferença foi de 2,09 ms. A memória da maioria dos comandos ficou ligeiramente acima da revisão anterior. [170 medições brutas](revision11.csv).

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Versão | 51,52 | 52,85 | 2,59% | 13,06 | 13,10 | 0,27% |
| Reindexar 100 reuniões | 79,39 | 83,28 | 4,90% | 14,68 | 14,73 | 0,32% |
| Buscar em 100 reuniões | 53,10 | 53,86 | 1,42% | 14,40 | 14,43 | 0,24% |
| Ler uma reunião | 52,89 | 50,91 | -3,73% | 14,14 | 14,15 | 0,08% |
| Ler prévia já gerada | 56,98 | 53,74 | -5,67% | 13,60 | 13,65 | 0,37% |
| Registrar horas | 63,08 | 64,00 | 1,45% | 14,43 | 14,48 | 0,35% |
| Listar horas | 53,69 | 55,80 | 3,92% | 14,52 | 14,59 | 0,46% |
| Sincronizar horas | 73,93 | 72,86 | -1,44% | 14,46 | 14,59 | 0,95% |
| Backup de horas | 67,55 | 68,87 | 1,95% | 14,51 | 14,55 | 0,27% |
| Exportar XLSX | 78,99 | 77,18 | -2,29% | 14,45 | 14,50 | 0,30% |
| Simular importação | 54,94 | 54,00 | -1,71% | 14,67 | 14,70 | 0,19% |
| Verificar via lançador | 55,77 | 112,90 | 102,45% | 14,75 | 12,41 | -15,91% |
| Doctor com UI | 81,66 | 81,73 | 0,09% | 15,30 | 15,56 | 1,66% |
| Exportar uma nota entre 100 | 92,99 | 71,24 | -23,39% | 14,75 | 14,79 | 0,24% |
| Verificar diretamente | 81,04 | 83,13 | 2,58% | 14,76 | 15,07 | 2,09% |
| Whisper Tiny | 849,64 | 849,94 | 0,03% | 158,33 | 158,40 | 0,04% |
| TinyASR | 513,92 | 502,52 | -2,22% | 106,54 | 106,60 | 0,05% |

### Acervo de 1.000 reuniões

A exportação de uma nota com o índice já criado levou 72,09% menos tempo que em `a2ecfcc`. A mudança para a atualização de uma reunião manteve o custo da operação perto de 71 ms nas duas bases de teste. A busca após a exportação verifica o caminho privado da nota em cada perfil antes de normalizar esse único caminho e comparar as saídas. [30 medições brutas](index11.csv).

| Operação | Ref. ms | Atual ms | Δ tempo | Ref. MiB | Atual MiB | Δ pico |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Reindexar 1.000 reuniões | 214,52 | 207,10 | -3,46% | 15,80 | 15,90 | 0,64% |
| Exportar uma nota entre 1.000 | 253,72 | 70,81 | -72,09% | 15,97 | 14,79 | -7,43% |
| Buscar em 1.000 reuniões | 56,37 | 54,47 | -3,37% | 14,60 | 14,41 | -1,28% |

### Distribuição Windows para CPU

| Medida | C++/Qt | Blood anterior | Blood atual | Δ ante C++/Qt | Δ ante Blood anterior |
| --- | ---: | ---: | ---: | ---: | ---: |
| ZIP | 54.638.130 B | 43.448.863 B | 41.973.426 B | −23,18% | −3,40% |
| Extraído | 90.931.054 B | 63.757.316 B | 60.941.316 B | −32,98% | −4,42% |
| Executáveis e DLLs próprios | 4.657.664 B | 8.270.848 B | 5.454.848 B | +17,12% | −34,05% |

As duas referências de tamanho vêm da [coleta anterior](desktop.md). A versão atual inclui `scribadev.exe`, `ScribaDevApp.exe`, `scriba_whisper.dll` e `scriba_voices.dll` na linha de binários próprios. Arquivo local `ScribaDev-Blood-r2-Windows-x64-CPU.zip`, SHA-256 `AE1F27F1F56201BC3A47E790E515EB03C3318A7AD9BC73201B5DF98EBDB0CBBE`.

## Reprodução

A [receita de build](desktop.md) descreve as opções e dependências. A comparação exige o pacote C++ em `build/cpp`, o modelo de teste Whisper Tiny em `build/speech` e perfis de teste separados. No exemplo, os dois pacotes Blood foram extraídos em `dist/atual` e `dist/anterior` e o plugin verificado está em `build/plugin/api10-r1`.

```powershell
./tools/compare-blood-cli.ps1 -Candidate dist/atual
$base = @{ Desktop=$true; Candidate='dist/atual'; Rounds=5 }
./tools/bench-blood.ps1 @base -TinyPlugin build/plugin/api10-r1 -Output build/cpp-vs-blood.csv
$base.BloodReference = $true
$base.Reference = 'dist/anterior'
./tools/bench-blood.ps1 @base -TinyPlugin build/plugin/api10-r1 -Output build/blood-vs-blood.csv
./tools/bench-blood.ps1 @base -IndexOnly -Output build/index.csv
```

A auditoria usa `scribadev.exe --capture-set <diretório-vazio>` e o [comparador visual](../../tools/audit-blood-desktop.ps1). Para a segunda escala, acrescente `--zoom-150` ao comando de captura e indique a pasta de referências `scale-1.5/reference` ao comparador.

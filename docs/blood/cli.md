# CLI Blood e comparação com a v1.5

> Histórico da segunda etapa. Consulte a [terceira etapa](ledger.md) para a cobertura atual de horas, vocabulário, planilhas e interface.

O trabalho está em `port/blood`. O pacote Windows continua experimental. Os comandos migrados podem rodar sem carregar o desktop. A interface gráfica ainda é a de C++ e Qt, com os mesmos motores nativos de áudio, inferência e diarização.

## O que mudou

- O [projeto da CLI](../../blood-cli/CMakeLists.txt) usa CMake com `LANGUAGES NONE`. A compilação isolada não procura Qt ou o compilador C++. O compilador Blood usa a cadeia de ferramentas nativas do sistema. No Windows o executável importa o runtime do Visual C++, a UCRT, as APIs Win32 e o SQLite do Windows. A biblioteca padrão de TOML do repositório Blood está [fixada por revisão e hash](../../blood-cli/package.lock).
- A [consulta](../../blood-cli/search.blood) usa parâmetros vinculados, FTS5, intervalos de datas, filtros de pessoas e cliente, trechos destacados e saída em texto ou JSON. A leitura de [notas](../../blood-cli/notes.blood) trata cabeçalho, resumo, transcrição, participantes e estados das ações. O comando [show](../../blood-cli/show.blood) aceita ID ou pasta.
- O [reindex](../../blood-cli/index.blood) reutiliza quatro instruções SQL preparadas. As remoções e inserções pertencem a uma transação. Um teste interrompe a reconstrução com metadados inválidos e compara o resultado da busca antes e depois. O formato atual do índice é a versão 3. A CLI não migra esquemas antigos nem rebaixa uma versão futura.
- O comando [live](../../blood-cli/live.blood) lê os arquivos JSONL do microfone e da saída de áudio sem abrir dispositivos. Descarta linhas incompletas e mantém a ordem das falas empatadas. A correção com vocabulário personalizado ainda depende do desktop.
- A [listagem de horas](../../blood-cli/ledger.blood) abre bancos existentes da versão 4 em modo somente leitura. Há filtros de mês, sugestões e lançamentos pendentes, com totais diários e mensais. A criação, migração, escrita, associação de clientes, sincronização, backup e planilhas continuam no desktop.
- O macOS tem um iniciador Blood para os dois pontos de entrada do bundle. A interface continua carregada de `Contents/Frameworks/libscriba_desktop.dylib`. O Windows mantém o iniciador gráfico Win32 separado da CLI. O caminho do módulo deriva do local do executável.
- O [workflow experimental](../../.github/workflows/blood.yml) testa a CLI isolada antes de instalar Qt em cada sistema. Nenhuma execução remota ou publicação faz parte desta medição.

## Validação

No Windows x64 a suíte de referência passou em 16 testes e a candidata passou em 22. O [comparador de comandos](../../tools/compare-blood-cli.ps1) executou 38 casos com perfis temporários. Comparou o código de saída, a saída padrão e a saída de erro separadamente, normalizando apenas finais de linha. A pasta da CLI Blood não continha o módulo do desktop. O teste de reversão é adicional.

A [auditoria visual](../../tools/compare-blood-ui.ps1) comparou 47 telas em cada um dos temas Claude, Sublime, VS Code e claro, nas escalas de 100% e 150%. [Os 376 quadros coincidiram pixel a pixel](visual2.csv). Os dois processos renderizaram com Qt em modo offscreen e o mesmo nome de perfil temporário. O ensaio cobre a aparência das telas capturadas no Windows. Não mede foco, acessibilidade, bandeja, interação com janelas do sistema ou uma interface alternativa sem Qt.

O pacote Windows CPU passou pelo teste de inicialização e pelo doctor. O diagnóstico do perfil novo indicou Large V3 Turbo, CPU e ausência de pesos baixados. O teste de inferência usa o modelo Tiny só como insumo de teste. O pacote não inclui esse modelo. CUDA, Metal, TinyASR e chamadas reais não foram medidos nesta rodada.

Para macOS, o Windows executou a verificação estática com o manifesto Apple e gerou IR com destino `aarch64-apple-darwin`. O Clang produziu 51 objetos Mach-O ARM64 para a CLI. A inspeção dos cabeçalhos confirmou a arquitetura. Faltam linkedição com o SDK Apple, execução da CLI, montagem e assinatura do aplicativo, exercício dos dispositivos e auditoria visual em um Mac. A versão mínima de macOS em execução ainda não foi determinada para o runtime Blood.

## Desempenho no Windows x64

A referência é o build Release de `cef122f`, com Qt 6.11.3 e CPU. A candidata usa `SCRIBA_BLOOD=ON`, `/O1` no desktop e `--opt z` na CLI. O [coletor](../../tools/bench-blood.ps1) alterna a ordem dos programas a cada par e descarta o primeiro par de cada série. A tabela reúne as medianas de 12 execuções de cada programa por tarefa, juntando [cinco rodadas](windows2.csv) e [sete rodadas](windows3.csv). O tempo inclui a criação e o encerramento do processo. A memória é o pico do conjunto de trabalho de cada processo. A coluna Blood identifica o build experimental inteiro.

| Tarefa | C++ em ms | Blood em ms | Variação do tempo | C++ em MiB | Blood em MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Versão | 79,90 | 77,27 | −3,3% | 11,39 | 11,24 |
| Reconstruir índice com 100 reuniões | 169,82 | 125,17 | −26,3% | 22,76 | 12,71 |
| Buscar nas 100 reuniões | 84,87 | 81,60 | −3,9% | 12,38 | 12,27 |
| Exibir nota com transcrição | 108,90 | 76,64 | −29,6% | 22,37 | 12,13 |
| Ler transcrição ao vivo | 107,50 | 76,91 | −28,5% | 21,80 | 11,58 |
| Inspecionar WAV | 74,68 | 73,46 | −1,6% | 11,27 | 11,17 |
| Verificação da interface | 1.800,35 | 1.803,01 | +0,1% | 66,27 | 66,14 |
| Doctor com interface | 249,10 | 243,77 | −2,1% | 31,45 | 31,54 |
| Teste de transcrição offline | 3.603,68 | 3.528,31 | −2,1% | 188,75 | 188,97 |

O resultado mais consistente ocorreu nos três comandos que passaram a dispensar a carga do desktop. A busca e a transcrição trocaram de posição entre séries. Na primeira série o teste de fala demorou 3.916 ms na candidata e 3.590 ms na referência. Na segunda foram 3.514 e 3.617 ms. Houve atividade de desenvolvimento na máquina durante os ensaios. Os dados não demonstram aceleração estável do motor de fala.

No [ensaio de PCM](pcm2.csv), cada amostra temporal processou 400 blocos de um segundo, com cinco medições alternadas por implementação e somas de controle iguais.

| Entrada | C++ em ms | Blood em ms | Razão C++ / Blood |
| --- | ---: | ---: | ---: |
| 16 kHz mono | 26,080 | 11,187 | 2,33× |
| 44,1 kHz estéreo | 84,452 | 65,451 | 1,29× |
| 48 kHz estéreo | 79,773 | 49,791 | 1,60× |

## Tamanho e compilação

| Item | C++ | Candidata |
| --- | ---: | ---: |
| Iniciador gráfico | 162.816 B | 126.976 B |
| CLI | 162.816 B | 730.624 B |
| Utilitário WAV | 42.496 B | 179.200 B |
| Biblioteca do desktop | 4.289.536 B | 4.051.968 B |
| Biblioteca Blood | — | 75.264 B |
| Total dos binários próprios | 4.657.664 B | 5.164.032 B |
| Pacote extraído | 90.931.054 B | 91.468.452 B |
| ZIP | 54.638.130 B | 54.962.077 B |

Os binários próprios cresceram 10,9% e o ZIP cresceu 0,59%. A CLI agrega leitura TOML, parser de notas, JSON, SQLite e o runtime. A biblioteca do desktop ainda carrega implementações usadas pelas janelas. Reduzir o pacote exige remover essa duplicação e substituir as dependências restantes.

A CLI isolada em diretório novo levou 0,71 s para configurar e 3,81 s para compilar com cache aquecido. O SHA-256 coincidiu com o do executável integrado. Os dois testes isolados passaram e a comparação de 38 comandos foi repetida com esse binário.

A compilação limpa intermediária do aplicativo com testes levou 72,01 s, após 77,66 s de configuração em Ninja com seis tarefas. A medição histórica da referência foi 69,32 s após 58,14 s de configuração. A listagem de horas entrou depois da compilação limpa, com recompilação incremental de 12,68 s. As condições e os alvos diferem. Não há evidência de melhora no tempo de compilação do aplicativo completo.

## Como reproduzir

Com Blood 0.0.28 e as ferramentas nativas no PATH, na raiz deste worktree, execute

```sh
cmake -S blood-cli -B build/cli-only
cmake --build build/cli-only --config Release
ctest --test-dir build/cli-only -C Release --output-on-failure
```

A primeira configuração executa `blood pkg fetch`. Com o pacote em cache, `-DSCRIBA_BLOOD_OFFLINE=ON` dispensa a rede. O executável isolado serve para testar os comandos migrados. Os demais comandos e o uso sem argumentos requerem o módulo do desktop.

Após preparar as duas compilações completas conforme o [guia](../porte-blood.md), em PowerShell 7 no Windows, execute

```powershell
./tools/compare-blood-cli.ps1 -Reference build/cpp -Candidate build/port/cli
./tools/compare-blood-ui.ps1 -ReferencePackage build/cpp -Candidate build/port
./tools/bench-blood.ps1 -Reference build/cpp -Candidate build/port -Rounds 7
./build/port/check-blood.exe --bench
```

## Dependências que impedem a remoção de C++ e Qt

A interface, o controle de sessões, a gravação nativa, os agentes de integração com o sistema, o gerenciamento dos modelos e a maior parte das integrações de inferência permanecem no desktop. O acesso a um motor via ABI C também preserva o C++ interno desse motor. A substituição integral exige equivalentes funcionais para esses componentes e validação nas duas plataformas. Removê-los nesta revisão quebraria as funções que dependem deles.

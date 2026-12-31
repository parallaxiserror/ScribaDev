# ScribaDev em Blood · r10

A [revisão da aplicação](https://github.com/parallaxiserror/ScribaDev/commit/a01b3e5d365b91ac7c1ffa83de737abfb22eba16) inclui o Live do TinyASR e os ajustes de interface em Blood. A [implementação C++/Qt](https://github.com/parallaxiserror/ScribaDev/commit/0f8c53eff1ee22ab067b519c642b7824490745b0) também recebeu o modo Live. A distribuição Blood mantém os motores nativos e dispensa Qt e Python. A v1.5 publicada continua inalterada.

## Comparação visual

As **376 comparações melhoraram** em relação à [r9](desktop23.md). Ainda há diferenças em todos os pares. O conjunto contém 47 estados, quatro temas e duas escalas. Usamos os PNGs do Qt no Windows e comparamos cada pixel, sem alinhar, recortar, redimensionar, suavizar ou excluir regiões. As dimensões coincidiram nos 376 casos. Repetimos a captura com o executável extraído do ZIP CPU e conferimos os 376 arquivos BGRA por SHA-256. Todos coincidiram com os arquivos de entrada da auditoria.

| Escala | Pares melhores | RGB idêntico na r9 | RGB idêntico na r10 | Até 16 níveis por canal na r10 | Redução dos pixels divergentes |
|---|---:|---:|---:|---:|---:|
| 100% | 188/188 | 78,15% | 94,11% | 96,07% | 73,04% |
| 150% | 188/188 | 71,97% | 92,40% | 95,30% | 72,87% |
| Total | 376/376 | 74,14% | **93,00%** | **95,57%** | **72,92%** |

A contagem estrita caiu de **52.314.987 para 14.165.714** divergências em 202.280.720 pixels. Cada pixel tem o mesmo peso na soma. O campo `DifferentRGB` registra qualquer diferença de vermelho, verde ou azul. A coluna adicional usa o maior desvio absoluto entre os três canais. Adotamos 16 de 255 níveis como tolerância de diagnóstico para distinguir pequenas variações de cor. O resultado ultrapassa 95% apenas com essa tolerância. A comparação exata ainda fica abaixo da meta e nenhuma dessas medidas determina a cobertura funcional.

Considerando cada par individualmente, **101 de 376** atingem 95% de igualdade exata (64 em 100% e 37 em 150%). Com a tolerância, **200 de 376** atingem 95% (112 e 88). O painel compacto tem pouco peso no total e difere em até 20,29% dos pixels a 100%. A limpeza de chat a 150% registra a maior diferença absoluta e proporcional nessa escala, com 25,37% dos pixels divergentes no tema Claude.

A galeria usa as telas reais com dados de exemplo. Cada janela começa com uma cópia limpa dos dados. Isso corrige, por exemplo, a aba Apontamento que antes herdava a ativação de uma captura anterior. A referência do Qt corta parte da conversa a 150% e ainda mostra bolhas durante a limpeza do histórico. O Blood conserva o texto completo na primeira situação e retira as mensagens ao limpar. Outras diferenças visíveis incluem tipografia, ícones, controles de formulário, barras de rolagem, Sobre e o painel compacto.

Dados por tela em [100%](visual24-100.csv) e [150%](visual24-150.csv). O [resumo reproduzível](visual24.ps1) verifica as dimensões e os identificadores e compara os valores exatos com os da r9. Os arquivos de referência [100%](visual21-100.csv) e [150%](visual21-150.csv) foram reconferidos com os PNGs da galeria r9. O [comparador](compare21.ps1) oferece divisor móvel, lado a lado e mapa de diferenças.

## Mudanças funcionais

- **Gravação e transcrição**. O modo compacto do Blood mostra a última linha do Live. A tela principal exibe a prévia por canal e o tempo de gravação. Os controles de transcrição incluem a seleção do plugin opcional e a tabela de WER e CER do FLEURS em português.
- **Configurações e assistente**. Nove abas e seis etapas revisadas. Tema automático, pastas, dispositivos, vocabulário aprendido, perfil profissional, comparação de modelos e telas de instalação. Os termos aceitos entram no reconhecimento local.
- **Notas e chat**. Busca por cliente, participante e período, navegação entre resultados e cópia de notas. O chat mantém o contexto da reunião e aceita `/clear`. Por padrão usa o resumo. Com a busca habilitada, uma chamada planeja até quatro consultas. Um índice temporário SQLite FTS5 ordena os trechos por BM25, remove duplicatas e devolve até dez em ordem cronológica. O provedor recebe o resumo, as perguntas e respostas anteriores e os trechos escolhidos. A separação das falas depende do cabeçalho `## Transcrição completa` nas notas do ScribaDev.
- **Pendências e horas**. Filtragem por cliente, ordenação por rótulo, prévia antes de arquivar, seleção de mês, revisão de sugestões, marcação em lote, cadastro e acesso a exportações. O aplicativo fornece a hora local ao SQLite para calcular a data de corte mesmo em sistemas sem o modificador `localtime`.
- **Diagnóstico**. Busca e navegação no log, filtros por data, horário e nível, cópia, pasta e exportação de dados agregados. O arquivo de diagnóstico evita incluir o conteúdo bruto das reuniões.

## Live do TinyASR

Veja o [guia de uso](../desktop-nativo.md#transcrição-ao-vivo-com-tinyasr). O modelo e a biblioteca continuam opcionais. O código verifica a integridade do pacote antes de carregá-lo. Os dois aplicativos mantêm sessões separadas por canal, revisam o texto provisório e finalizam os trechos pendentes ao fechar o áudio. O Live do Blood lê PCM diretamente e funciona mesmo sem a biblioteca do Whisper. O Qt também reaproveita o modelo em memória quando a configuração é compatível.

### Medições no Windows

| Aplicação | Idioma | Parcial nos dois canais | Fim do áudio restante |
|---|---|---:|---:|
| C++/Qt | Português | 496 ms | 16,782 s |
| Blood | Português | 915 ms | 15,803 s |
| C++/Qt | Automático | 2.406 ms | 14,790 s |
| Blood | Automático | 2.357 ms | 14,795 s |

Medição na [revisão anterior ao isolamento do pacote macOS](https://github.com/parallaxiserror/ScribaDev/commit/da25fb268ee269b8192d2d2cb06cce477d6e643c). Medianas de três rodadas por combinação, com 12 execuções sequenciais e ordem alternada. O [coletor](live24.ps1) inicia um processo novo com quatro segundos já disponíveis em cada WAV. Cronometra desde a criação do processo até existirem parciais dos dois canais. Depois acrescenta de uma vez os 16,26 segundos restantes por canal e solicita a parada imediata. A última coluna mede a leitura, inferência e finalização de todo esse acúmulo. Em uma gravação contínua o acúmulo pode ser muito menor. Os números não medem latência de microfone, atualização de tela ou tempo de parada típico. Durante a primeira rodada, o computador também renderizava a galeria.

O Qt produziu a primeira hipótese mais cedo em português fixo. A diferença em modo automático foi pequena na amostra. As 12 execuções produziram oito trechos confirmados, quatro por canal. A amostra usa o mesmo áudio de reunião nas duas fontes, com diferença de 2,25 s nos horários. Nenhuma gravação de usuário foi necessária. [Dados brutos](live24.csv).

Após restringir o macOS a ARM64, repetimos as quatro combinações nos novos pacotes Windows. Todas produziram oito trechos, sem hipóteses provisórias após a parada. A [rodada de confirmação](live24-final.csv) ocorreu em parte durante a captura de telas e não entrou nas medianas acima.

## Verificação e limites

Windows x64 passou pelos seis grupos locais de CTest em cada edição Blood, incluindo 67 testes unitários, interface, navegação, integração e Live. A suíte C++/Qt passou nos 16 testes. Os servidores simulados cobriram nove cenários de IA no Blood e verificaram que um trecho fora da busca ficou fora dos pedidos de chat. O replay separado exercitou português e TinyLID, revisão de hipóteses, duas faixas em crescimento e parada com quadro PCM incompleto. No Qt também verificamos uma fala curta de 2,75 s e um canal silencioso.

| Pacote local para Windows x64 | ZIP | Extraído |
|---|---:|---:|
| Blood CPU | 40,27 MiB | 58,59 MiB |
| Blood CUDA | 483,52 MiB | 629,42 MiB |
| C++/Qt CPU | 52,11 MiB | 86,73 MiB |

O `doctor --ui` passou nos pacotes. A edição CUDA detectou a RTX 4070 Laptop automaticamente e rejeitou alterações simuladas nas quatro DLLs verificadas. [GitHub Actions para Windows e Metal](https://github.com/parallaxiserror/ScribaDev/actions/runs/53010702002) e [validação do Qt](https://github.com/parallaxiserror/ScribaDev/actions/runs/53010806161).

O macOS requer Apple Silicon em todas as etapas. O projeto verifica o host e o alvo no CMake, confere as arquiteturas dos executáveis e das bibliotecas e testa o aplicativo assinado. Os fluxos de compilação cruzada foram removidos. O teste AppKit e os replays Live exigem um Mac ARM64. O plugin de desenvolvimento baixa a [biblioteca ARM64](https://github.com/parallaxiserror/ScribaDev/releases/download/tinyasr-api10-r1/libtinyasr-arm64.dylib), com 1.133.120 bytes. Conferimos o cabeçalho Mach-O e o SHA-256 do download. A pasta de instalação é distinta da usada pela versão estável.

No registro desta auditoria, o [Blood com Metal](https://github.com/parallaxiserror/ScribaDev/actions/runs/53010702002/job/164139523553), o [Qt](https://github.com/parallaxiserror/ScribaDev/actions/runs/53010806161/job/164139873480) e o [plugin](https://github.com/parallaxiserror/ScribaDev/actions/runs/53010806118/job/164139872346) estavam na fila do GitHub Actions. Não incluímos um pacote macOS nesta entrega local. Nenhum teste em outra arquitetura comprova a execução no Apple Silicon.

Falta validar a experiência completa em dispositivos físicos, incluindo microfone e áudio do sistema simultâneos, permissões, retorno da suspensão e alternância de chamadas. As capturas não cobrem todas as caixas e todos os estados de erro. O conjunto visual foi medido em Windows.

## Reprodução

No Windows com PowerShell 7, informe os diretórios da aplicação, do plugin verificado e das referências Qt. Use diretórios de captura vazios e um arquivo CSV novo para a medição de tempo.

```powershell
./docs/blood/visual24.ps1 -Check
./tools/test-blood-tiny-live.ps1 -Exe "$blood/scribadev.exe" -Payload $plugin
./tools/test-qt-tiny-live.ps1 -Exe "$qt/scribadev.exe" -WorkerExe $qtWorker -Payload $plugin
./docs/blood/live24.ps1 -Blood "$blood/scribadev.exe" -Qt "$qt/scribadev.exe" -QtWorker $qtWorker -Payload $plugin -Csv build/live-bench.csv
foreach ($scale in 100,150) {
    $dir = New-Item -Type Directory "build/gallery-$scale"
    $zoom = @(if ($scale -eq 150) { '--zoom-150' })
    $ref = if ($scale -eq 150) { "$qtReference/scale-1.5/reference" } else { "$qtReference/reference" }
    & "$blood/scribadev.exe" --capture-set $dir.FullName @zoom
    ./tools/audit-blood-desktop.ps1 -Frames $dir -Reference $ref -Csv "build/visual24-$scale.csv"
}
./docs/blood/visual24.ps1 -Root build -Check
./docs/blood/compare21.ps1 -AuditPath build -Frames100 build/gallery-100 -Frames150 build/gallery-150 -Reference $qtReference -Revision r10 -Output build/comparacao.html
```

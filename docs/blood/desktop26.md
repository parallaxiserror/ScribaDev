# Blood r11 · TinyASR Live

A [r11](https://github.com/parallaxiserror/ScribaDev/commit/36c51f43ca0bed05b75f4bd4195182d1492aafb3) altera a prévia do Blood no Windows x64 e no macOS Apple Silicon. O TinyASR continua opcional e usa a CPU. Para ativar, instale o plugin, selecione TinyASR e marque **Transcrever ao vivo** em **Configurações → Transcrição**. O reconhecimento final, a diarização e a seleção do Whisper continuam separados da prévia.

## O que mudou

- O [leitor de áudio](../../blood-desktop/live_audio.blood) começa com blocos de 200 ms por canal e conserva essa cadência durante o primeiro segundo de cada frase. Depois usa 200 ms quando está em dia e até 400 ms quando a inferência ocupa pelo menos metade do intervalo ou há 600 ms acumulados. A partir de um segundo de atraso, trata até um segundo por canal a cada passagem. Para taxas que não permitem dividir um segundo em cinco blocos inteiros, conserva a fase de reamostragem com blocos de um segundo.
- Ao parar, o leitor esgota os quadros PCM completos sem esperar outro bloco, inclusive a fração de segundo final. Ignora um quadro incompleto e finaliza cada sessão uma vez. O TinyLID recebe até três segundos por tentativa e devolve o áudio usado para reconhecimento.
- O leitor conserva os arquivos abertos e reutiliza os buffers de bytes e de PCM de cada canal. A prévia lê os metadados de novo quando o arquivo muda. O painel verifica atualizações a cada 125 ms e só relê o texto se os arquivos mudaram, inclusive quando as revisões têm o mesmo tamanho. A gravação de parciais mantém a substituição atômica e dispensa a sincronização forçada em disco apenas para esse texto provisório.
- O [processo auxiliar](../../blood-desktop/live_worker.blood) recebe a preparação enquanto o aplicativo abre o microfone e a saída do sistema. Começa a ler os WAVs após a publicação dos horários dos canais. Dentro da mesma instância do aplicativo, uma nova gravação compatível pode reutilizar o modelo por até cinco minutos de inatividade. Isso retém memória durante o intervalo. Salvar as configurações, sair do aplicativo ou mudar para outro motor encerra a reutilização. Comandos avulsos que iniciam processos independentes não compartilham o modelo.
- Cada reunião cria novos decodificadores por canal. O processo não reaproveita áudio, palavras parciais ou histórico do encontro anterior. A [verificação do pacote](../../blood-desktop/plugin.blood) calcula o SHA-256 dos seis arquivos a cada preparação, mesmo com o modelo residente. Tamanho, identidade e datas são conferidos também antes de começar a processar o áudio. Mudança de idioma, número de threads, caminho ou identidade dos arquivos força nova carga. Falha de integridade invalida o modelo em memória.

## Medições em Windows

| Idioma | Implementação | Primeira parcial em ambos | “Bom dia” em ambos | Total, com finalização |
|---|---|---:|---:|---:|
| Português | C++/Qt | 314 ms | 408 ms | 1.712 ms |
| Português | Blood r10 | 492 ms | 493 ms | 1.794 ms |
| Português | Blood r11, carga inicial | 342 ms | 428 ms | 1.721 ms |
| Português | Blood r11, modelo residente | **106 ms** | **200 ms** | **1.643 ms** |
| Automático | C++/Qt | 1.190 ms | 1.191 ms | 2.338 ms |
| Automático | Blood r10 | 1.079 ms | 1.081 ms | 1.758 ms |
| Automático | Blood r11, carga inicial | 1.125 ms | 1.125 ms | 1.832 ms |
| Automático | Blood r11, modelo residente | **894 ms** | **894 ms** | **1.574 ms** |

Em português, a primeira parcial chegou 30,5% mais cedo na carga inicial e 78,5% mais cedo com o modelo residente, em relação à r10. Na carga inicial, o Qt ainda teve uma vantagem de 28 ms nessa métrica. Com o idioma automático e o modelo residente, a mediana caiu 17,1% em relação à r10. Na primeira carga em modo automático, a r11 levou 46 ms a mais (+4,3%). As faixas de tempo se sobrepõem e cinco rodadas são insuficientes para atribuir essa diferença a uma causa específica. O TinyLID ainda precisa examinar o áudio de cada encontro e canal.

As 40 execuções finais produziram “Bom dia” nos dois canais, conservaram a fala nos registros finais e removeram as parciais. As dez execuções com o modelo residente confirmaram a reutilização. A comparação com Qt inclui seu programa de teste `check-tiny-session`. A r10 usa `--stream-preview` e a r11 recebe os pedidos diretamente no processo auxiliar usado pelo desktop.

A [bateria inicial](live26-pilot.csv) usou a versão [254bb5a](https://github.com/parallaxiserror/ScribaDev/commit/254bb5ae4cf12d150918ffba48768683852a7af0), que permitia blocos de um segundo logo após a primeira palavra. O tempo para completar “Bom dia” mostrou o custo desse salto. A [bateria final](live26.csv) inclui o ajuste que mantém a cadência inicial por um segundo.

O [coletor](live26.ps1) usa quatro segundos de áudio de exemplo em cada um dos dois canais. Alterna a ordem de Qt, Blood r10 e Blood r11. Cada rodada inclui uma segunda gravação r11 no mesmo processo, que confirma a reutilização do modelo. Todos recebem o pedido de parada quando os dois canais mostram “Bom dia”. O tempo total vai até o encerramento do processo avulso ou a confirmação da conclusão pelo processo residente. O script não adiciona os 16,26 segundos restantes do áudio do teste da r10. Os tempos totais não são comparáveis aos tempos de escoamento da [bateria anterior](desktop24.md).

Os valores são medianas de cinco rodadas por combinação. Os testes incluem inicialização, verificação, inferência e publicação das parciais. Os arquivos já estavam disponíveis na partida e não houve tempo extra para aquecimento antes de liberar a leitura. O cronômetro não mede a captura física, a renderização da janela ou a latência de uma chamada real. Variações de carga e frequência de CPU afetam o resultado.

## Validação

Os pacotes locais para Windows x64 CPU e CUDA passaram no `doctor --ui`, nos seis testes CTest e na suíte de 68 testes Blood, que inclui resultados reaproveitados pelo compilador. A edição CUDA reconheceu a RTX 4070 Laptop e rejeitou bibliotecas adulteradas no teste de integridade. No [GitHub Actions](https://github.com/parallaxiserror/ScribaDev/actions/runs/53017276579), as duas edições Windows passaram. No [Apple Silicon](https://github.com/parallaxiserror/ScribaDev/actions/runs/53017276579/job/164161486316), passaram o replay do TinyASR Live com TinyLID, o teste de estados do menu AppKit, o CTest, os testes de IA e o empacotamento. Conferimos no ZIP baixado que o executável e as quatro bibliotecas dinâmicas são ARM64.

Num ensaio adicional no Windows, alimentamos os dois arquivos WAV a cada 100 ms com a amostra de 20,26 s. A r11 confirmou quatro trechos por canal em 16 kHz mono e também em estéreo a 44,1 e 48 kHz com interpolação linear. Quando a conversão para 44,1 kHz apenas repetiu amostras, tanto a r10 quanto a r11 uniram os dois últimos trechos e omitiram “Obrigado”. O resultado depende da forma de conversão do sinal. O ensaio com arquivos em crescimento não testa drivers, permissões nem microfones físicos.

O [replay automatizado](../../tools/test-blood-tiny-live.ps1) exercita português e detecção automática, revisões, diferença de 2,25 s entre fontes, parada com áudio pendente, fala curta e a fila do desktop. Altera um byte do modelo em perfil isolado, restaura a data de modificação e verifica a rejeição com o modelo já residente. Também testa a restauração do arquivo e a invalidação por idioma e threads.

Para repetir no Windows com PowerShell 7, informe caminhos absolutos dos dois executáveis Blood, do programa de teste Qt e do diretório do plugin.

```powershell
./tools/test-blood-tiny-live.ps1 -Exe $blood11 -Payload $plugin
./docs/blood/live26.ps1 -Previous $blood10 -Blood $blood11 -QtWorker $qtWorker -Payload $plugin -Csv build/live-replay.csv
```

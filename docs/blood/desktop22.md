# ScribaDev em Blood · revisão r8

O [desktop em Blood](https://github.com/parallaxiserror/ScribaDev/commit/3f686565fd3f5b54ff5c20715d24c0f25244b348) voltou a incluir CUDA no ZIP para GPU. A edição Windows para CPU continua disponível em um ZIP menor. O macOS ARM64 mantém Metal integrado. Esta revisão pertence à branch `port/blood`. A [v1.5 estável](https://github.com/parallaxiserror/ScribaDev/releases/tag/v1.5) permanece separada.

## Qual pacote usar

| Windows x64 | ZIP local | Extraído | Indicação |
| --- | ---: | ---: | --- |
| CUDA | 483,33 MiB | 628,99 MiB | Whisper em GPU NVIDIA compatível, com CPU disponível |
| CPU | 40,09 MiB | 58,25 MiB | Equipamentos sem GPU compatível ou uso exclusivo de CPU |

Extraia o ZIP inteiro em uma pasta nova e abra `ScribaDevApp.exe`. Na edição CUDA, mantenha a pasta `cuda` ao lado dos executáveis. O aplicativo ignora o plugin de CUDA da [r7](desktop21.md) e preserva seus arquivos para quem ainda usa aquela versão. Para trocar de edição, extraia o outro pacote em uma pasta própria. Os modelos de transcrição ficam fora dos ZIPs. TinyASR e TinyLID continuam opcionais.

O assistente mostra a GPU, a VRAM e a versão da API do driver. A edição CUDA consulta a primeira GPU visível. Para SM 8.6 e 8.9, a versão mínima da API é 13.0. As demais arquiteturas a partir de SM 7.5 usam PTX e exigem 13.5. Com GPU compatível e pelo menos 3.000 MiB de VRAM, a recomendação inicial é Large V3 Turbo. Escolhas já salvas têm precedência. No modo automático, se o motor CUDA falhar ao carregar, o aplicativo usa CPU.

Continuam presentes os seletores de dispositivos e formatos de gravação, o teste de níveis de áudio de até 15 segundos, as correções no diálogo de falha e o tratamento do menu da bandeja no AppKit. A mudança de distribuição preserva o trabalho de interface da r7. A [auditoria visual anterior](desktop21.md) continua como referência histórica.

## Verificação no Windows

```powershell
./scribadev.exe components --cuda --info
./scribadev.exe components --cuda --verify
./scribadev.exe components --cuda --check
./scribadev.exe doctor --ui
```

- `--info` informa o hardware e a edição. `--verify` confere o SHA-256 das quatro DLLs mesmo sem GPU. A mesma verificação está em **Configurações → Transcrição → Verificar integridade do CUDA**.
- `--check` verifica os hashes e testa a carga. `doctor --ui` informa os dispositivos disponíveis. Para confirmar o uso em uma transcrição, confira `whisper_device` no arquivo `meta.json` da reunião.
- A compilação [incorpora nomes, tamanhos e hashes](../../blood-desktop/cuda/integrity.cmake) ao executável. O empacotamento confere o SHA-256. Na carga padrão, o [carregador](../../blood-desktop/windows/cuda.blood) exige a pasta local com os quatro arquivos esperados, confere tipos e tamanhos e bloqueia escrita nos arquivos durante a carga. Mantém a referência ao driver para evitar repetir a inicialização.
- **Limite da carga padrão** — uma alteração que preserve o tamanho de uma DLL pode passar pela verificação rápida. Para recalcular os hashes antes de cada carga, defina `$env:SCRIBA_VERIFY_CUDA = '1'` no PowerShell e inicie o aplicativo nessa sessão. Esse modo lê todas as DLLs e tem custo adicional. Os hashes internos pressupõem um executável confiável.

## Desempenho

Medianas de tempo total por processo em milissegundos. Quanto menor, melhor.

| Operação | r6 embarcado | r7 plugin já instalado | r8 embarcado | Redução de tempo da r8 sobre a r7 |
| --- | ---: | ---: | ---: | ---: |
| Carregar CUDA | 310 | 1.290 | 204 | 84,2% |
| Transcrever 20,3 s | 722 | 1.881 | 1.117 | 40,6% |
| Transcrever 81,0 s | 1.338 | 2.311 | 1.714 | 25,8% |
| Transcrever 324,1 s | 3.182 | 4.298 | 3.287 | 23,5% |

A r8 reduziu a mediana nas quatro tarefas em relação à r7. Em relação à r6, a carga caiu 34,3%, mas as três transcrições levaram 54,6%, 28,1% e 3,3% a mais. A duração da tarefa curta na r8 variou de 603 a 1.693 ms. A r6 usava um build voltado à SM 8.9. As quatro DLLs das revisões r7 e r8 têm SHA-256 idêntico e suportam várias arquiteturas. O ensaio mede as revisões completas e não isola a causa das diferenças de inferência.

**Custo da verificação** — em um [ensaio separado](strict22.csv) com o mesmo executável r8, cinco medições alternadas por modo deram medianas de 376 ms no modo padrão e 1.340 ms com SHA-256 a cada carga. O custo adicional de 963 ms ajuda a explicar a diferença de inicialização entre r7 e r8. O tempo de download foi excluído de todos os ensaios.

### Método e reprodução

Windows x64, Core Ultra 9 185H e RTX 4070 Laptop de 8 GB, SM 8.9, API CUDA 13.5. O [script PowerShell 7](reproduce22.ps1) inicia um processo por amostra com perfil isolado, alterna a ordem das três versões e descarta o aquecimento. Foram cinco amostras por combinação em cada série, totalizando [60 na primeira](cuda22.csv) e [60 na segunda](cuda22b.csv). A tabela usa as dez amostras de cada combinação. Os percentuais foram calculados antes do arredondamento.

A carga executa `components --cuda`. As transcrições usam Whisper Tiny externo, português, seis threads de CPU, busca com feixe 1, dispositivo automático, VAD e diarização desativados. Os áudios usam o [mesmo trecho](../../tests/fixtures/reuniao_exemplo/mic.wav) uma, quatro e dezesseis vezes. O teste exige `whisper_device = cuda` e a presença de “Bom dia” na saída. Esses resultados não medem a qualidade da transcrição nem o tempo de outros modelos.

Com o modelo em `build/speech/ggml-tiny.bin`, os três ZIPs extraídos e um perfil da r7 que já tenha o plugin, ajuste os caminhos e execute na raiz do repositório.

```powershell
$p = @{
    R6 = 'C:\testes\r6'
    R7 = 'C:\testes\r7'
    R8 = 'C:\testes\r8'
    R7Profile = 'C:\testes\perfil-r7'
}
./docs/blood/reproduce22.ps1 @p -Output build/serie-a.csv
./docs/blood/reproduce22.ps1 @p -Output build/serie-b.csv
./docs/blood/reproduce22.ps1 @p -IntegrityOnly -Output build/strict.csv
```

## Compilação e testes

O [workflow](../../.github/workflows/blood-desktop.yml) compila Windows CPU, Windows CUDA e macOS ARM64 Metal. O CMake aceita `-DSCRIBA_CUDA=OFF` para CPU ou `-DSCRIBA_CUDA=ON` para CUDA. É possível fornecer `-DSCRIBA_CUDA_DIR=<pasta absoluta>` com as quatro DLLs de um build confiável da mesma ABI. Sem esse argumento, a edição CUDA requer o toolkit. Os builds locais Release do aplicativo rodaram em paralelo e levaram 42,94 s para CPU e 47,47 s para CUDA, excluindo a configuração e reaproveitando as bibliotecas CUDA já compiladas. Esses tempos excluem a compilação dos kernels com NVCC.

- No Windows, as duas edições passaram nas cinco suítes CTest, incluindo 55 testes unitários por edição. O [teste de distribuição](../../tools/test-blood-cuda.ps1) cobriu o perfil com plugin antigo, a rejeição de opções removidas e a carga em uma pasta com espaço e acento. Na edição CUDA, alteramos um byte de cada DLL em cópias privadas. A verificação rejeitou as quatro alterações e o modo estrito usou CPU. Também testamos arquivos ausentes, DLL extra e GPU invisível ao driver.
- O [job Windows CPU](https://github.com/parallaxiserror/ScribaDev/actions/runs/52989306822/job/164067575384) passou. O [job Windows CUDA](https://github.com/parallaxiserror/ScribaDev/actions/runs/52989306822/job/164067575113) recompila as bibliotecas em caso de falha de cache. O teste com GPU física foi local.
- O [build cruzado para Apple Silicon](https://github.com/parallaxiserror/ScribaDev/actions/runs/52989032820) passou, incluindo verificação das dependências e da assinatura ad hoc do pacote. A [execução em Mac ARM64](https://github.com/parallaxiserror/ScribaDev/actions/runs/52989306822/job/164067574671) é uma validação separada. A compilação cruzada não confirma captura, menu AppKit ou desempenho Metal em hardware real.

### SHA-256 dos pacotes locais

Os valores abaixo identificam os ZIPs locais usados neste teste. Novas compilações pelo Actions podem gerar hashes diferentes.

| Arquivo | SHA-256 |
| --- | --- |
| `ScribaDev-Blood-r8-Windows-x64-CPU.zip` | `D951A7EAED4BC0D6F8CD673697ABAEDE7B67290D180039DD629B3717C5E8C861` |
| `ScribaDev-Blood-r8-Windows-x64-CUDA.zip` | `DCEAE5687062003D52A445642CE927BD5751484EA656000E2A891901A70288A2` |

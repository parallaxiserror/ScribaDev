#requires -Version 7
[CmdletBinding()]
param([string]$Exe="build/desk/scribadev.exe")
$ErrorActionPreference='Stop'
$binary=(Resolve-Path -LiteralPath $Exe).Path
$homeDir=New-Item -Type Directory -Path ([IO.Path]::Combine([IO.Path]::GetTempPath(),"scriba-ai-$([guid]::NewGuid())"))
$profileDir=if($IsWindows){"$homeDir/ScribaDev"}else{"$homeDir/Library/Application Support/ScribaDev"}
$meeting=New-Item -Type Directory -Path "$profileDir/gravacoes/ensaio" -Force
'{"title":"Reunião","status":"done","started_at":"2026-07-02T11:00:00"}'|Set-Content "$meeting/meta.json"
"---`ntitle: Ensaio`n---`n## Transcrição completa`n`n[00:00:10] Amostra de reunião. Pagamento confirmado.`n`n$('outra ' * 125)SEGREDO_FORA_DA_BUSCA" | Set-Content "$meeting/notas.md"
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$listener.Start()
try {
    foreach($provider in 'ollama','openai'){
        $base="http://127.0.0.1:$($listener.LocalEndpoint.Port)"
        $secret='synthetic-token'
        if($IsWindows -and $provider -eq 'openai'){
            $secret='dpapi:'+ [Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect(
                [Text.Encoding]::UTF8.GetBytes($secret),$null,[Security.Cryptography.DataProtectionScope]::CurrentUser))
        }
        "[summary]`nprovider='$provider'`n${provider}_base_url='$base'`nopenai_api_key='$secret'`n[output]`nrecordings_dir='$($profileDir.Replace('\','/'))/gravacoes'" | Set-Content "$profileDir/config.toml"
        $ops=@('summarize','chat','chat-summary','chat-skip')
        if($provider -eq 'openai'){$ops+='transcribe'}
        foreach($op in $ops){
            if($op -eq 'transcribe'){
                Copy-Item "$PSScriptRoot/../tests/fixtures/reuniao_exemplo/mic.wav" "$meeting/mic.wav"
                "[whisper]`nengine='cloud'`ncloud_base_url='$base'`ncloud_api_key='$secret'"|Add-Content "$profileDir/config.toml"
            }
            $info=[Diagnostics.ProcessStartInfo]::new($binary)
            $info.UseShellExecute=$false
            $info.CreateNoWindow=$true
            $info.Environment['HOME']=$info.Environment['LOCALAPPDATA']=$homeDir.FullName
            $info.Environment['NO_PROXY']='127.0.0.1'
            $info.Environment['no_proxy']='127.0.0.1'
            $info.RedirectStandardInput=$info.RedirectStandardOutput=$info.RedirectStandardError=$true
            $info.StandardOutputEncoding=$info.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
            $chat=$op -like 'chat*'
            $info.ArgumentList.Add($(if($chat){'chat'}else{$op}))
            $info.ArgumentList.Add($meeting.FullName)
            if($op -eq 'chat-summary'){$info.ArgumentList.Add('--summary-only')}
            $p=[Diagnostics.Process]::Start($info)
            try {
                $err=$p.StandardError.ReadToEndAsync()
                $out=$p.StandardOutput.ReadToEndAsync()
                if($chat){$p.StandardInput.WriteLine("Pergunta anterior: histórico`nResposta: anterior`nPergunta de teste")}
                $p.StandardInput.Close()
                $requests=if($op -in 'chat','chat-skip'){2}else{1}
                foreach($pass in 1..$requests){
                    $until=[datetime]::UtcNow.AddSeconds(15)
                    while(!$listener.Pending()){
                        if($p.HasExited){throw "$provider $op $($p.ExitCode) $($err.Result)"}
                        if([datetime]::UtcNow -gt $until){throw 'Tempo limite do provedor local'}
                        Start-Sleep -Milliseconds 20
                    }
                    $conn=$listener.AcceptTcpClient()
                    try {
                        $conn.ReceiveTimeout=5000
                        $stream=$conn.GetStream()
                        $head=''
                        while(!$head.EndsWith("`r`n`r`n")){
                            $c=$stream.ReadByte()
                            if($c -lt 0 -or $head.Length -gt 16384){throw 'HTTP inválido'}
                            $head+=[char]$c
                        }
                        if($head -notmatch 'Content-Length: (\d+)'){throw 'Tamanho ausente'}
                        $data=[byte[]]::new([int]$Matches[1])
                        $stream.ReadExactly($data,0,$data.Length)
                        if($op -eq 'transcribe'){
                            if($head -notmatch '^POST /audio/transcriptions ' -or !$head.Contains('Bearer synthetic-token') -or
                                !$head.Contains('multipart/form-data') -or ![Text.Encoding]::ASCII.GetString($data).Contains('RIFF')){
                                throw 'Envio de áudio incorreto'
                            }
                            $response='{"segments":[{"start":0,"end":2,"text":"Audio local"}]}'
                        } else {
                            $body=[Text.Encoding]::UTF8.GetString($data)|ConvertFrom-Json
                            $payload=$body.messages[1].content
                            $answer='Resposta local'
                            if($chat){
                                if($payload -notmatch 'Pergunta de teste' -or $payload -notmatch 'histórico' -or $payload -notmatch 'Resposta local'){throw 'Pergunta, histórico ou resumo perdido'}
                                if($payload.Contains('SEGREDO_FORA_DA_BUSCA')){throw 'Transcrição integral enviada'}
                                if($pass -eq 1 -and $requests -eq 2){
                                    if($payload.Contains('Amostra de reunião') -or $body.messages[0].content -notmatch 'SEM_BUSCA'){throw 'Plano com conteúdo indevido'}
                                    $answer=if($op -eq 'chat-skip'){'SEM_BUSCA'}else{'1. Busca: pagamento'}
                                }elseif($op -eq 'chat'){
                                    if($payload -notmatch 'Amostra de reunião' -or !$payload.Contains('[00:00:10]')){throw 'Trecho relevante ausente'}
                                }elseif($payload.Contains('Amostra de reunião')){throw 'Busca não solicitada'}
                            }elseif($payload -notmatch 'Amostra de reunião'){throw 'Conteúdo perdido'}
                            if($provider -eq 'openai'){
                                if($head -notmatch '^POST /chat/completions ' -or !$head.Contains('Bearer synthetic-token')){throw 'OpenAI incorreto'}
                                $response='{"choices":[{"message":{"content":"'+$answer+'"}}]}'
                            } else {
                                if($head -notmatch '^POST /api/chat ' -or $head.Contains('Bearer ')){throw 'Ollama incorreto'}
                                $response='{"message":{"content":"'+$answer+'"}}'
                            }
                        }
                        $reply=[Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Length: $($response.Length)`r`nConnection: close`r`n`r`n$response")
                        $stream.Write($reply)
                    } finally {$conn.Dispose()}
                }
                if(!$p.WaitForExit(10000)){throw 'Timeout de IA'}
                if($p.ExitCode){throw "$provider $op $($err.Result)"}
                if($chat -and $out.Result.Trim() -ne 'Resposta local'){throw 'Resposta perdida'}
                if($op -eq 'summarize' -and (Get-Content "$profileDir/Notas/ensaio.md" -Raw) -notmatch 'Resposta local'){throw 'Resumo perdido'}
                if($op -eq 'transcribe'){
                    if((Get-Content "$meeting/transcript.json" -Raw) -notmatch 'Audio local'){throw 'Transcrição perdida'}
                    if(Get-ChildItem $profileDir -Force -Directory -Filter '.audio-*'){throw 'Áudio temporário encontrado'}
                }
                "$provider $op OK"
            } finally {
                if(!$p.HasExited){$p.Kill($true)}
                $p.Dispose()
            }
        }
    }
} finally {
    $listener.Stop()
    if($homeDir.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath([IO.Path]::GetTempPath())) -and $homeDir.Name -match '^scriba-ai-[0-9a-f-]{36}$'){
        Remove-Item -LiteralPath $homeDir.FullName -Recurse -Force
    }
}

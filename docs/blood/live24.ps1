#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Blood,
    [Parameter(Mandatory)][string]$Qt,
    [Parameter(Mandatory)][string]$QtWorker,
    [Parameter(Mandatory)][string]$Payload,
    [ValidateRange(1,30)][int]$Rounds=3,
    [string]$Csv="build/live24.csv"
)
# Compare two real API 10 sessions. Each process sees two four-second WAV prefixes,
# then a burst with the rest of each file. No microphone, network or GPU required.
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $Csv){throw "Output already exists. Choose a new CSV path ($Csv)."}
$revision=if($IsMacOS){"api10-r1-arm64"}else{"api10-r1"}
$bloodExe=(Resolve-Path $Blood).Path
$qtExe=(Resolve-Path $Qt).Path
$qtWorkerExe=(Resolve-Path $QtWorker).Path
$payloadDir=(Resolve-Path $Payload).Path
$wave=[IO.File]::ReadAllBytes((Resolve-Path "$PSScriptRoot/../../tests/fixtures/reuniao_exemplo/mic.wav").Path)
$root=(Resolve-Path "$PSScriptRoot/../../build").Path
$lab=New-Item -Type Directory "$root/live-bench-$([guid]::NewGuid())"
$original=@($env:HOME,$env:LOCALAPPDATA,$env:SCRIBA_WHISPER_MODEL)
try {
    $env:HOME=$env:LOCALAPPDATA=$lab.FullName
    $env:SCRIBA_WHISPER_MODEL=$null
    $profileDir=if($IsMacOS){"$lab/Library/Application Support/ScribaDev"}else{"$lab/ScribaDev"}
    & $bloodExe components --model tinyasr --from $payloadDir | Out-Host
    if($LASTEXITCODE){throw 'Installation failed'}
    & $qtExe components --model tinyasr --check | Out-Host
    if($LASTEXITCODE){throw 'Qt rejected the plugin'}
    foreach($round in 1..$Rounds){
        $variants=if($round%2){'Qt','Blood'}else{'Blood','Qt'}
        foreach($language in 'pt','auto'){
            foreach($variant in $variants){
                $cli=if($variant -eq 'Qt'){$qtExe}else{$bloodExe}
                $worker=if($variant -eq 'Qt'){$qtWorkerExe}else{$bloodExe}
                $job=New-Item -Type Directory "$lab/$variant-$language-$round"
                "[whisper]`nengine='local'`nmodel='tinyasr'`nlive=true`nlanguage='$language'`ncpu_threads=2" |Set-Content "$profileDir/config.toml"
                $meta='{"status":"recording","streams":{"mic":{"offset_seconds":0.25},"loopback":{"offset_seconds":2.5}}}'
                $meta |Set-Content "$job/meta.json"
                $head=44+32000*4
                foreach($name in 'mic','loopback'){
                    $stream=[IO.File]::Create("$job/$name.wav")
                    try{$stream.Write($wave,0,$head)}finally{$stream.Dispose()}
                }
                $info=[Diagnostics.ProcessStartInfo]::new($worker)
                $info.WorkingDirectory=Split-Path -Parent $worker
                $info.UseShellExecute=$false
                $info.CreateNoWindow=$true
                $info.ArgumentList.Add('--stream-preview')
                $info.ArgumentList.Add($job.FullName)
                if($variant -eq 'Qt'){
                    $info.ArgumentList.Add("$profileDir/plugins/tinyasr/$revision/en-es-it-pt.tzf")
                    $info.ArgumentList.Add($language)
                }
                $timer=[Diagnostics.Stopwatch]::StartNew()
                $p=[Diagnostics.Process]::Start($info)
                try{
                    while(!([IO.File]::Exists("$job/mic.live.partial.json") -and [IO.File]::Exists("$job/loopback.live.partial.json"))){
                        if($p.HasExited -or $timer.Elapsed.TotalSeconds -gt 30){throw "No partial for $variant/$language"}
                        Start-Sleep -Milliseconds 5
                    }
                    $initial=$timer.ElapsedMilliseconds
                    $drain=[Diagnostics.Stopwatch]::StartNew()
                    foreach($name in 'mic','loopback'){
                        $stream=[IO.File]::Open("$job/$name.wav",'Append','Write','ReadWrite')
                        try{$stream.Write($wave,$head,$wave.Length-$head)}finally{$stream.Dispose()}
                    }
                    $meta.Replace('recording','recorded') |Set-Content "$job/meta.json"
                    if(!$p.WaitForExit(90000) -or $p.ExitCode){throw 'Worker failed'}
                    $elapsed=$drain.ElapsedMilliseconds
                    $result=& $cli live --pasta $job.FullName --json |ConvertFrom-Json
                    if($LASTEXITCODE -or $result.recording -or $result.lines.Count -ne 8 -or @($result.lines|Where-Object partial).Count){throw 'Invalid final state'}
                    foreach($name in 'mic','loopback'){
                        $rows=@(Get-Content "$job/$name.live.jsonl" |ForEach-Object {$_|ConvertFrom-Json}|Where-Object text)
                        if($rows.Count -ne 4 -or $rows[-1].text -notmatch 'Obrigado'){throw "Unexpected final text $name $($rows.text)"}
                    }
                    $row=[pscustomobject]@{Round=$round;Implementation=$variant;Language=$language;BothPartialMs=$initial;DrainMs=$elapsed;Lines=$result.lines.Count}
                    $row|Export-Csv -LiteralPath $Csv -Append
                    $row|ConvertTo-Json -Compress
                }finally{
                    if(!$p.HasExited){$p.Kill($true);$p.WaitForExit()}
                    $p.Dispose()
                }
            }
        }
    }
}finally{
    $env:HOME,$env:LOCALAPPDATA,$env:SCRIBA_WHISPER_MODEL=$original
    if($lab.Parent.FullName -eq $root -and $lab.Name -match '^live-bench-[a-f0-9-]{36}$'){
        Remove-Item -LiteralPath $lab.FullName -Recurse -Force
    }
}

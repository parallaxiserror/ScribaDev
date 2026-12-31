#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Previous,
    [Parameter(Mandatory)][string]$Blood,
    [Parameter(Mandatory)][string]$QtWorker,
    [Parameter(Mandatory)][string]$Payload,
    [Parameter(Mandatory)][string]$Csv,
    [ValidateRange(1,30)][int]$Rounds=5,
    [ValidateSet('pt','auto')][string[]]$Languages=@('pt','auto')
)
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $Csv){throw 'Choose a new CSV path'}
$previousExe=(Resolve-Path -LiteralPath $Previous).Path
$bloodExe=(Resolve-Path -LiteralPath $Blood).Path
$qtExe=(Resolve-Path -LiteralPath $QtWorker).Path
$assets=(Resolve-Path -LiteralPath $Payload).Path
$wave=[IO.File]::ReadAllBytes((Resolve-Path "$PSScriptRoot/../../tests/fixtures/reuniao_exemplo/mic.wav").Path)
$base=(Resolve-Path "$PSScriptRoot/../../build").Path
$lab=New-Item -ItemType Directory "$base/live-speed-$([guid]::NewGuid())"
$original=@($env:HOME,$env:LOCALAPPDATA,$env:SCRIBA_WHISPER_MODEL)
function Get-LivePartial([string]$Path){
    try { return ([IO.File]::ReadAllText($Path)|ConvertFrom-Json).text }
    catch { return '' } # Atomic replacement may race this observer.
}
try {
    $env:HOME=$env:LOCALAPPDATA=$lab.FullName
    $env:SCRIBA_WHISPER_MODEL=$null
    $dir=if($IsMacOS){"$lab/Library/Application Support/ScribaDev"}else{"$lab/ScribaDev"}
    $revision=if($IsMacOS){'api10-r1-arm64'}else{'api10-r1'}
    & $bloodExe components --model tinyasr --from $assets | Out-Host
    if($LASTEXITCODE){throw 'Plugin installation failed'}
    foreach($round in 1..$Rounds){
        $variants=switch($round%3){
            1 {'Qt','r10','r11'}
            2 {'r11','Qt','r10'}
            0 {'r10','r11','Qt'}
        }
        foreach($lang in $Languages){
            "[whisper]`nengine='local'`nmodel='tinyasr'`nlive=true`nlanguage='$lang'`ncpu_threads=2" | Set-Content -LiteralPath "$dir/config.toml"
            foreach($variant in $variants){
                $resident=$variant -eq 'r11'
                $exe=switch($variant){'Qt' {$qtExe} 'r10' {$previousExe} 'r11' {$bloodExe}}
                $p=$null
                try {
                    $modes=if($resident){'cold','warm'}else{'cold'}
                    foreach($mode in $modes){
                        $job=New-Item -ItemType Directory "$lab/$round-$variant-$lang-$mode"
                        $meta='{"status":"recording","streams":{"mic":{"offset_seconds":0.25},"loopback":{"offset_seconds":2.5}}}'
                        $meta|Set-Content -LiteralPath "$job/meta.json"
                        foreach($name in 'mic','loopback'){
                            $file=[IO.File]::Create("$job/$name.wav")
                            try{$file.Write($wave,0,128044)}finally{$file.Dispose()}
                        }
                        if(!$p){
                            $info=[Diagnostics.ProcessStartInfo]::new($exe)
                            $info.WorkingDirectory=Split-Path -Parent $exe
                            $info.UseShellExecute=$false
                            $info.CreateNoWindow=$true
                            if($resident){
                                $info.RedirectStandardInput=$info.RedirectStandardOutput=$true
                                $info.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
                                $info.ArgumentList.Add('--live-host')
                            }else{
                                $info.ArgumentList.Add('--stream-preview')
                                $info.ArgumentList.Add($job.FullName)
                                if($variant -eq 'Qt'){
                                    $info.ArgumentList.Add("$dir/plugins/tinyasr/$revision/en-es-it-pt.tzf")
                                    $info.ArgumentList.Add($lang)
                                }
                            }
                        }
                        $a="$job/mic.live.partial.json"
                        $b="$job/loopback.live.partial.json"
                        $first=$null
                        $timer=[Diagnostics.Stopwatch]::StartNew()
                        if(!$p){$p=[Diagnostics.Process]::Start($info)}
                        if($resident){
                            $p.StandardInput.WriteLine("prepare")
                            $p.StandardInput.WriteLine(($job.FullName|ConvertTo-Json -Compress))
                            $p.StandardInput.Flush()
                        }
                        while($true){
                            if($p.HasExited -or $timer.Elapsed.TotalSeconds -gt 30){throw "No partial for $job"}
                            if([IO.File]::Exists($a) -and [IO.File]::Exists($b)){
                                if($null -eq $first){$first=$timer.ElapsedMilliseconds}
                                if((Get-LivePartial $a) -match 'Bom dia' -and (Get-LivePartial $b) -match 'Bom dia'){break}
                            }
                            [Threading.Thread]::Sleep(5)
                        }
                        $same=$timer.ElapsedMilliseconds
                        $meta.Replace('recording','recorded')|Set-Content -LiteralPath "$job/meta.json"
                        if($resident){
                            $buf=[char[]]::new(1)
                            $ack=$p.StandardOutput.ReadAsync($buf,0,1)
                            $expected=if($mode -eq 'cold'){'1'}else{'2'}
                            if(!$ack.Wait(30000) -or $ack.Result -ne 1 -or $buf[0] -ne $expected){throw "Invalid cache state $job"}
                        }elseif(!$p.WaitForExit(30000) -or $p.ExitCode){throw "Worker failed $job"}
                        $total=$timer.ElapsedMilliseconds
                        foreach($name in 'mic','loopback'){
                            if((Get-Content -LiteralPath "$job/$name.live.jsonl" -Raw) -notmatch 'Bom dia' -or (Test-Path -LiteralPath "$job/$name.live.partial.json")){throw "Unstable final text $job/$name"}
                        }
                        $row=[pscustomobject]@{Round=$round;Language=$lang;Variant=$variant;Mode=$mode;PartialMs=$first;SameTextMs=$same;TotalMs=$total}
                        $row|Export-Csv -LiteralPath $Csv -Append
                        $row|ConvertTo-Json -Compress
                    }
                    if($resident){$p.StandardInput.Close();if(!$p.WaitForExit(5000) -or $p.ExitCode){throw 'Worker failed on exit'}}
                }finally{
                    if($p){if(!$p.HasExited){$p.Kill($true);$p.WaitForExit()};$p.Dispose()}
                }
            }
        }
    }
}finally{
    $env:HOME,$env:LOCALAPPDATA,$env:SCRIBA_WHISPER_MODEL=$original
    if($lab.Parent.FullName -eq $base -and $lab.Name -match '^live-speed-[a-f0-9-]{36}$' -and !$lab.LinkType){
        Remove-Item -LiteralPath $lab.FullName -Recurse -Force
    }
}

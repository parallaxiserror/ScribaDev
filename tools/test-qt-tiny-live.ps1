#requires -Version 7
# Replays a real fixture without opening a microphone, mutating the normal
# profile or requiring an Internet connection. Supply the signed-off plugin.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Payload,
    [Parameter(Mandatory)][string]$WorkerExe,
    [string]$Fixture="$PSScriptRoot/../tests/fixtures/reuniao_exemplo/mic.wav"
)
$ErrorActionPreference='Stop'
$cli=(Resolve-Path -LiteralPath $Exe).Path
$revision=if($IsMacOS){"api10-r1-arm64"}else{"api10-r1"}
$worker=(Resolve-Path -LiteralPath $WorkerExe).Path
$payloadDir=(Resolve-Path -LiteralPath $Payload).Path
$wave=[IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Fixture).Path)
if($wave.Length -lt 640044 -or [BitConverter]::ToUInt32($wave,24) -ne 16000 -or [BitConverter]::ToUInt16($wave,32) -ne 2){throw 'Expected 16 kHz mono PCM test fixture'}
$root=(Resolve-Path -LiteralPath "$PSScriptRoot/../build").Path
$lab=New-Item -ItemType Directory -Path "$root/live-test-$([guid]::NewGuid())"
$origHome=$env:HOME
$origLocal=$env:LOCALAPPDATA
$origModel=$env:SCRIBA_WHISPER_MODEL
function Wait-ScribaLiveFile([string]$Path,[Diagnostics.Process]$Worker){
    $limit=[Diagnostics.Stopwatch]::StartNew()
    while(!(Test-Path -LiteralPath $Path -PathType Leaf)){
        if($Worker.HasExited -or $limit.Elapsed.TotalSeconds -gt 25){throw "No live result at $Path"}
        Start-Sleep -Milliseconds 40
    }
}
try{
    $env:LOCALAPPDATA=$env:HOME=$lab.FullName
    $env:SCRIBA_WHISPER_MODEL=$null
    $profileDir=if($IsMacOS){"$lab/Library/Application Support/ScribaDev"}else{"$lab/ScribaDev"}
    & $cli components --model tinyasr --from $payloadDir
    if($LASTEXITCODE){throw 'The optional plugin did not pass installation checks'}
    foreach($language in 'pt','auto'){
        $cfg="[whisper]`nengine='local'`nmodel='tinyasr'`nlive=true`nlanguage='$language'`ncpu_threads=2"
        $cfg|Set-Content -LiteralPath "$profileDir/config.toml"
        $job=New-Item -ItemType Directory -Path "$lab/reunião $language"
        $meta='{"status":"recording","streams":{"mic":{"offset_seconds":0.25},"loopback":{"offset_seconds":2.5}}}'
        $meta|Set-Content -LiteralPath "$job/meta.json"
        $head=44+32000*4
        foreach($name in 'mic','loopback'){
            # A stale RIFF length is normal while a session is still active.
            $f=[IO.File]::Create("$job/$name.wav")
            try{$f.Write($wave,0,$head)}finally{$f.Dispose()}
        }
        $info=[Diagnostics.ProcessStartInfo]::new($worker)
        $info.WorkingDirectory=Split-Path -Parent $worker
        $info.UseShellExecute=$false
        $info.CreateNoWindow=$true
        $info.ArgumentList.Add('--stream-preview')
        $info.ArgumentList.Add($job.FullName)
        $info.ArgumentList.Add("$profileDir/plugins/tinyasr/$revision/en-es-it-pt.tzf")
        $info.ArgumentList.Add($language)
        $p=[Diagnostics.Process]::Start($info)
        try{
            foreach($name in 'mic','loopback'){Wait-ScribaLiveFile "$job/$name.live.partial.json" $p}
            $view=& $cli live --pasta $job.FullName --json | ConvertFrom-Json
            if($LASTEXITCODE -or !$view.recording -or @($view.lines|Where-Object partial).Count -ne 2){throw "Expected both live hypotheses $($view|ConvertTo-Json)"}
            $old=$view.lines[0].text
            Write-Host "$language initial partial $old"
            $next=$head+32000
            foreach($name in 'mic','loopback'){
                $f=[IO.File]::Open("$job/$name.wav",'Append','Write','ReadWrite')
                try{$f.Write($wave,$head,$next-$head)}finally{$f.Dispose()}
            }
            $timer=[Diagnostics.Stopwatch]::StartNew()
            do{
                Start-Sleep -Milliseconds 150
                $view=& $cli live --pasta $job.FullName --json|ConvertFrom-Json
                if($p.HasExited -or $timer.Elapsed.TotalSeconds -gt 10){throw "No revised hypothesis for $language"}
            }while(!$view.lines.Count -or $view.lines[0].text -eq $old)
            Write-Host "$language revised partial $($view.lines[0].text)"
            foreach($name in 'mic','loopback'){
                $f=[IO.File]::Open("$job/$name.wav",'Append','Write','ReadWrite')
                try{$f.Write($wave,$next,$wave.Length-$next);$f.WriteByte(0)}finally{$f.Dispose()}
            }
            # Stop immediately with seconds of unread audio and one incomplete PCM frame.
            $meta.Replace('recording','recorded')|Set-Content -LiteralPath "$job/meta.json"
            if(!$p.WaitForExit(60000) -or $p.ExitCode){throw 'Live worker could not drain both tracks'}
            foreach($name in 'mic','loopback'){
                if(Test-Path -LiteralPath "$job/$name.live.partial.json"){throw 'Stale partial after stop'}
                $rows=@(Get-Content -LiteralPath "$job/$name.live.jsonl"|ForEach-Object {$_|ConvertFrom-Json})
                if($rows.Count -lt 2 -or !$rows[-1].done -or @($rows|Where-Object done).Count -ne 1){throw 'Missing or repeated stream completion'}
                $text=$rows.text -join ' '
                if($text -notmatch 'Bom dia' -or $text -notmatch 'Obrigado' -or ([regex]::Matches($text,'Bom dia')).Count -ne 1){throw "Dropped or repeated audio $text"}
                if(@($rows|Where-Object partial).Count){throw 'Partial persisted as committed'}
                if($name -eq 'mic'){$first=$rows[0].start}
                elseif([math]::Abs(($rows[0].start-$first)-2.25) -gt 0.01){throw 'Per-device time offset lost'}
                Write-Host "$language $name $($rows.Count-1) confirmed phrases"
            }
            $view=& $cli live --pasta $job.FullName --json|ConvertFrom-Json
            if($LASTEXITCODE -or $view.recording -or !$view.lines.Count -or @($view.lines|Where-Object partial).Count){throw 'Final live rows are not stable'}
        }finally{
            if(!$p.HasExited){$p.Kill($true);$p.WaitForExit()}
            $p.Dispose()
        }
    }
}finally{
    $env:HOME=$origHome
    $env:LOCALAPPDATA=$origLocal
    $env:SCRIBA_WHISPER_MODEL=$origModel
    if($lab.Parent.FullName -eq $root -and $lab.Name -match '^live-test-[a-f0-9-]{36}$'){
        Remove-Item -LiteralPath $lab.FullName -Recurse -Force
    }
}

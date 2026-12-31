#requires -Version 7
# Replays a real fixture without opening a microphone, mutating the normal
# profile or requiring an Internet connection. Supply the signed-off plugin.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Payload,
    [string]$Fixture="$PSScriptRoot/../tests/fixtures/reuniao_exemplo/mic.wav"
)
$ErrorActionPreference='Stop'
$cli=(Resolve-Path -LiteralPath $Exe).Path
$payloadDir=(Resolve-Path -LiteralPath $Payload).Path
$wave=[IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Fixture).Path)
if($wave.Length -lt 640044 -or [BitConverter]::ToUInt32($wave,24) -ne 16000 -or [BitConverter]::ToUInt16($wave,32) -ne 2){throw 'Expected 16 kHz mono PCM test fixture'}
$root=(Resolve-Path -LiteralPath (Get-Location).Path).Path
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
        $info=[Diagnostics.ProcessStartInfo]::new($cli)
        $info.WorkingDirectory=Split-Path -Parent $cli
        $info.UseShellExecute=$false
        $info.CreateNoWindow=$true
        $info.ArgumentList.Add('--stream-preview')
        $info.ArgumentList.Add($job.FullName)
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
                $text=$rows.text -join ' '
                if($text -notmatch 'Bom dia' -or $text -notmatch 'Obrigado' -or ([regex]::Matches($text,'Bom dia')).Count -ne 1){throw "Dropped or repeated audio $text"}
                if(@($rows|Where-Object partial).Count){throw 'Partial persisted as committed'}
                if($name -eq 'mic'){$first=$rows[0].start}
                elseif([math]::Abs(($rows[0].start-$first)-2.25) -gt 0.01){throw 'Per-device time offset lost'}
                Write-Host "$language $name $($rows.Count) confirmed phrases"
            }
            $view=& $cli live --pasta $job.FullName --json|ConvertFrom-Json
            if($LASTEXITCODE -or $view.recording -or @($view.lines|Where-Object partial).Count){throw 'Final live rows are not stable'}
        }finally{
            if(!$p.HasExited){$p.Kill($true);$p.WaitForExit()}
            $p.Dispose()
        }
    }
    # Exercise the resident child and its private stdin protocol without a microphone.
    # Each "prepare" must authenticate all six files again, including on a cache hit.
    $info=[Diagnostics.ProcessStartInfo]::new($cli)
    $info.WorkingDirectory=Split-Path -Parent $cli
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardInput=$info.RedirectStandardOutput=$true
    $info.StandardInputEncoding=[Text.UTF8Encoding]::new($false)
    $info.ArgumentList.Add('--live-host')
    $p=[Diagnostics.Process]::Start($info)
    try{
        $revision=if($IsMacOS){'api10-r1-arm64'}else{'api10-r1'}
        $model="$profileDir/plugins/tinyasr/$revision/en-es-it-pt.tzf"
        $original=[IO.File]::ReadAllBytes($model)
        $mtime=[IO.File]::GetLastWriteTimeUtc($model)
        $pt=$cfg.Replace("language='auto'","language='pt'")
        foreach($trial in 'cold','warm','bad','restored','auto','threads'){
            $job=New-Item -Type Directory -Path "$lab/sessão $trial"
            $config=switch($trial){
                'auto' { $cfg }
                'threads' { $cfg.Replace('cpu_threads=2','cpu_threads=1') }
                default { $pt }
            }
            $config|Set-Content -LiteralPath "$profileDir/config.toml"
            $meta.Replace('recording','recorded')|Set-Content -LiteralPath "$job/meta.json"
            # A complete two-second utterance and one incomplete PCM frame.
            $stream=[IO.File]::Create("$job/mic.wav")
            try{$stream.Write($wave,0,64045)}finally{$stream.Dispose()}
            if($trial -eq 'bad'){
                $file=[IO.File]::OpenWrite($model)
                try{$file.WriteByte($original[0] -bxor 1)}finally{$file.Dispose()}
                [IO.File]::SetLastWriteTimeUtc($model,$mtime)
            }
            if($trial -eq 'restored'){[IO.File]::WriteAllBytes($model,$original)}
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $p.StandardInput.WriteLine("prepare")
            $p.StandardInput.WriteLine(($job.FullName|ConvertTo-Json -Compress))
            $p.StandardInput.Flush()
            $buf=[char[]]::new(1)
            $ack=$p.StandardOutput.ReadAsync($buf,0,1)
            if(!$ack.Wait(30000) -or $ack.Result -ne 1){throw "No reply for $trial"}
            $expected=switch($trial){'bad' {'0'} 'warm' {'2'} default {'1'}}
            if($buf[0] -ne $expected){throw "Unexpected reuse status for $trial ($($buf[0]))"}
            if($trial -eq 'bad'){
                if(Test-Path -LiteralPath "$job/mic.live.jsonl"){throw 'Tampered plugin started a session'}
            }else{
                $text=Get-Content -LiteralPath "$job/mic.live.jsonl" -Raw
                if($text -notmatch 'Bom'){throw "Missing text for $trial ($text)"}
                if((Get-Item -LiteralPath "$job/loopback.live.jsonl").Length){throw "Ghost track for $trial"}
            }
            Write-Host "Live $trial $($timer.ElapsedMilliseconds) ms"
        }
        $p.StandardInput.Close()
        if(!$p.WaitForExit(10000) -or $p.ExitCode){throw 'Resident worker did not close cleanly'}
    }finally{
        if(!$p.HasExited){$p.Kill($true);$p.WaitForExit()}
        $p.Dispose()
    }
    # Queue a second meeting before the first one finishes. No microphone
    # or window is needed to exercise the desktop's channel and child process.
    $pt|Set-Content -LiteralPath "$profileDir/config.toml"
    $cliInfo=[Diagnostics.ProcessStartInfo]::new($cli)
    $cliInfo.WorkingDirectory=Split-Path -Parent $cli
    $cliInfo.UseShellExecute=$false
    $cliInfo.CreateNoWindow=$true
    $cliInfo.ArgumentList.Add('--check-live-worker')
    foreach($item in 'primeira','próxima'){
        $job=New-Item -Type Directory -Path "$lab/$item"
        $meta.Replace('recording','recorded')|Set-Content -LiteralPath "$job/meta.json"
        Copy-Item -LiteralPath "$lab/sessão cold/mic.wav" -Destination "$job/mic.wav"
        $cliInfo.ArgumentList.Add($job.FullName)
    }
    $q=[Diagnostics.Process]::Start($cliInfo)
    try {
        if(!$q.WaitForExit(30000) -or $q.ExitCode){throw "Desktop Live queue failed"}
        Write-Host 'Live queue OK'
    }finally{
        if(!$q.HasExited){$q.Kill($true);$q.WaitForExit()}
        $q.Dispose()
    }
}finally{
    $env:HOME=$origHome
    $env:LOCALAPPDATA=$origLocal
    $env:SCRIBA_WHISPER_MODEL=$origModel
    if($lab.Parent.FullName -eq $root -and $lab.Name -match '^live-test-[a-f0-9-]{36}$'){
        Remove-Item -LiteralPath $lab.FullName -Recurse -Force
    }
}

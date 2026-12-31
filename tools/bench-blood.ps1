#requires -Version 7
[CmdletBinding()]
param(
    [string]$Reference='build/cpp',
    [string]$Candidate='build/port',
    [string]$Output='build/blood-results.csv',
    [string]$ExperimentalASR,
    [switch]$Desktop,
    [switch]$BloodReference,
    [switch]$IndexOnly,
    [string]$TinyPlugin,
    [ValidateRange(3,100)][int]$Rounds=5
)
$ErrorActionPreference='Stop'
if(!$IsWindows -or ![Environment]::Is64BitProcess){throw 'Este coletor usa o pico do conjunto de trabalho do Windows.'}
$root=Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    if (-not ('ScribaBenchMode' -as [type])) {
        Add-Type @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class ScribaBenchMode {
    [DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);
    [StructLayout(LayoutKind.Sequential)]
    struct Counters {
        public uint cb, faults;
        public UIntPtr peakWorkingSet, workingSet, peakPaged, paged, peakNonpaged, nonpaged, pageFile, peakPageFile;
    }
    [DllImport("psapi.dll",SetLastError=true)]
    static extern bool GetProcessMemoryInfo(IntPtr h, out Counters stats, int cb);
    public static long Peak(IntPtr h) {
        Counters stats;
        if (!GetProcessMemoryInfo(h,out stats,Marshal.SizeOf<Counters>())) throw new Win32Exception();
        return checked((long)stats.peakWorkingSet.ToUInt64());
    }
}
"@
    }
    if($IndexOnly -and !$BloodReference){throw '-IndexOnly exige -BloodReference'}
    if($BloodReference -and !$Desktop){throw '-BloodReference exige -Desktop'}
    $previous=[ScribaBenchMode]::SetErrorMode(0x8003)
    $runs=@((Resolve-Path $Reference).Path,(Resolve-Path $Candidate).Path)
    $profile=New-Item -ItemType Directory -Path "build/bench-$([guid]::NewGuid().ToString('N'))"
    foreach($bin in $runs){
        if($Desktop -and ($bin -eq $runs[1] -or $BloodReference)){
            if(!(Test-Path "$bin/scribadev.exe") -or !(Test-Path "$bin/scriba_whisper.dll") -or
                (Test-Path "$bin/Qt*.dll") -or (Test-Path "$bin/scriba_desktop.dll")){throw "Pacote Blood inválido em $bin"}
            continue
        }
        cmake "-Druntime=$bin" -P native/check_qt_runtime.cmake
        if($LASTEXITCODE){throw "Qt incompleto em $bin"}
        foreach($file in 'ScribaDevApp.exe','scriba_desktop.dll','scriba-wav.exe','scribadev.exe','check-speech.exe'){
            if(!(Test-Path -LiteralPath "$bin/$file")){throw "Falta $file em $bin"}
        }
    }
    if(!$Desktop -and !(Test-Path "$($runs[1])/scriba_blood.dll")){throw 'DLL Blood ausente'}
    if(Test-Path "$($runs[0])/scriba_blood.dll"){throw 'Use uma referência C++ em diretório separado'}
    $fixture=(Resolve-Path tests/fixtures/reuniao_exemplo).Path
    $model=(Resolve-Path build/speech/ggml-tiny.bin).Path
    $meetings="$($profile.FullName.Replace('\','/'))/meetings"
    $collection=if($IndexOnly){1000}else{100}
    foreach($i in 1..$collection) {
        $folder=New-Item -Type Directory -Path "$meetings/$i" -Force
        '{"status":"done","title":"Reunião de projeto","started_at":"2026-07-09T10:00:00","ended_at":"2026-07-09T10:15:00","duration_seconds":900}' | Set-Content "$folder/meta.json"
        "# Reunião $i`n## Resumo`nAção pendente`n## Transcrição completa`nOlá!" | Set-Content "$folder/notas.md"
    }
    '{"start":1.15,"text":"Olá"}' | Set-Content "$meetings/1/mic.live.jsonl"
    foreach($k in 0,1){
        $dir=New-Item -Type Directory -Path "$profile/$k/ScribaDev" -Force
        "[output]`nrecordings_dir = '$meetings'`n[timesheet]`nenabled = true`n[whisper]`nbeam_size = 1`nvad_filter = false`ncpu_threads = 6`nlanguage = 'pt'" | Set-Content "$dir/config.toml"
    }
    $tasks=[ordered]@{
        version=@('scribadev.exe','--version')
        reindex100=@('scribadev.exe','reindex')
        search100=@('scribadev.exe','search','reunião')
        show=@('scribadev.exe','show','1','--transcript','--json')
        live=@('scribadev.exe','live','--pasta',"$meetings/1",'--json')
        hourAdd=@('scribadev.exe','timesheet','add','--client','Área de teste','--project','OS 123','--date','2026-07-09','--start','08:00','--end','09:00','--extra','--json')
        hourList=@('scribadev.exe','timesheet','list','--month','2026-07')
        hourSync=@('scribadev.exe','timesheet','sync')
        hourBackup=@('scribadev.exe','timesheet','backup')
        hourExport=@('scribadev.exe','timesheet','export','--month','2026-07')
        hourImport=@('scribadev.exe','timesheet','import')
        wav=@('scriba-wav.exe','inspect',"$fixture/mic.wav")
        gui=@('ScribaDevApp.exe','--check-runtime')
        doctor=@('scribadev.exe','doctor','--ui')
        speech=@('check-speech.exe',$fixture,$model)
    }
    if($Desktop){
        if($ExperimentalASR){throw 'Teste Phonema separadamente.'}
        foreach($t in 'speech','wav'){$tasks.Remove($t)}
        if($BloodReference){
            $tasks.exportNote100=@('scribadev.exe','export-note',"$meetings/1")
            $tasks.runtimeCore=@('scribadev.exe','--check-runtime')
        }
        $tasks.whisper=@('scribadev.exe','transcribe')
        if($TinyPlugin){
            foreach($k in 0,1){
                $plugins=New-Item -Type Directory -Path "$profile/$k/ScribaDev/plugins/tinyasr" -Force
                Copy-Item -Recurse -LiteralPath $TinyPlugin -Destination "$plugins/api10-r1"
            }
            $tasks.tinyasr=@('scribadev.exe','transcribe')
        }
    }
    if($ExperimentalASR){
        $asr=(Resolve-Path $ExperimentalASR).Path
        $tasks.greedy=@('scribadev.exe','transcribe')
    }
    if($IndexOnly){
        $tasks=[ordered]@{
            reindex1000=@('scribadev.exe','reindex')
            exportNote1000=@('scribadev.exe','export-note',"$meetings/1")
            search1000=@('scribadev.exe','search','reunião')
        }
    }
    $outputs=@{}
    $data=foreach($task in $tasks.Keys){
        for($i=0;$i -le $Rounds;++$i){
            foreach($k in @(($i%2),(1-$i%2))){
                $bin=$runs[$k]
                $command=$tasks[$task]
                $exe="$bin/$($command[0])"
                if($task -eq 'hourExport'){$command+=@('--out',"$profile/$k/export")}
                if($task -eq 'hourImport'){$command+=@("$profile/$k/export/Apontamento_2026-07.xlsx",'--dry-run')}
                if($task -in 'whisper','tinyasr'){
                    $session=New-Item -Type Directory "$profile/$k/$task-$i"
                    Copy-Item "$fixture/meta.json","$fixture/mic.wav" -Destination $session
                    $chosen=if($task -eq 'whisper'){$model}else{'tinyasr'}
                    $command+=@($session.FullName,'--model',$chosen,'--cpu')
                }
                if($task -eq 'greedy'){
                    $session=New-Item -Type Directory "$profile/$k/audio-$i" -Force
                    Copy-Item "$fixture/meta.json","$fixture/mic.wav" -Destination $session
                    if($k -eq 0){$command+=@($session.FullName,'--model',$model,'--cpu')}
                    else {$exe=$asr; $command=@('scriba-asr.exe',$model,'pt',"$session/mic.wav")}
                }
                $info=[Diagnostics.ProcessStartInfo]::new($exe)
                $info.UseShellExecute=$false
                $info.CreateNoWindow=$true
                $info.RedirectStandardOutput=$info.RedirectStandardError=$true
                $info.StandardOutputEncoding=$info.StandardErrorEncoding=[Text.Encoding]::UTF8
                $info.Environment['LOCALAPPDATA']=$info.Environment['HOME']="$profile/$k"
                $info.Environment['QT_QPA_PLATFORM']='offscreen'
                $info.Environment['QT_FORCE_STDERR_LOGGING']='1'
                $info.Environment['PATH']="$bin;$env:SystemRoot\System32;$env:SystemRoot"
                $info.Environment.Remove('QT_PLUGIN_PATH') | Out-Null
                $info.Environment.Remove('SCRIBA_WHISPER_MODEL') | Out-Null
                if($task -eq 'greedy'){$info.Environment['BLOOD_THREADS']='6'}
                $info.WorkingDirectory=$bin
                $command | Select-Object -Skip 1 | ForEach-Object {$info.ArgumentList.Add($_)}
                $timer=[Diagnostics.Stopwatch]::StartNew()
                $p=[Diagnostics.Process]::Start($info)
                try {
                    $stdout=$p.StandardOutput.ReadToEndAsync()
                    $stderr=$p.StandardError.ReadToEndAsync()
                    if(!$p.WaitForExit(120000)){$p.Kill($true); throw "Timeout em $task"}
                    $timer.Stop()
                    if($p.ExitCode){throw "$task ($($p.ExitCode)) $($stderr.Result)"}
                    if($task -in 'gui','runtimeCore' -and ($stdout.Result + $stderr.Result) -notmatch 'UI OK'){throw 'A interface não iniciou'}
                    if($task -in 'version','reindex100','search100','reindex1000','search1000','show','live','wav'){
                        $text=$stdout.Result.ReplaceLineEndings()
                        # The 1000-record search runs after exporting to each run's private profile.
                        if($task -eq 'search1000'){
                            $own="$profile/$k/ScribaDev/Notas/1.md"
                            if(!$text.Contains($own)){throw "Caminho da nota ausente na busca do perfil $k"}
                            $text=$text.Replace($own,'PROFILE/ScribaDev/Notas/1.md')
                        }
                        if($outputs.ContainsKey($task) -and $text -cne $outputs[$task]){throw "Saída divergente em $task"}
                        if($task.StartsWith('reindex') -and $text -notmatch "$collection reunião"){throw "Índice incompleto"}
                        if($task.StartsWith('search') -and $text -notmatch '20 resultado'){throw "Busca incompleta"}
                        $outputs[$task]=$text
                    }
                    $engine=@('C++','Blood+Qt')[$k]
                    if($Desktop -and $k){$engine='Blood'}
                    if($BloodReference -and !$k){$engine='Blood-a2ecfcc'}
                    if($task -in 'whisper','tinyasr'){
                        $lines=Get-Content "$session/transcript.json" -Raw | ConvertFrom-Json
                        $spoken=($lines.text -join ' ').Trim()
                        if(!$spoken){throw "Transcrição vazia em $engine"}
                        if(!$i){Write-Host "$engine - $task - $spoken"}
                        if($outputs.ContainsKey($task) -and $spoken -cne $outputs[$task]){throw "Texto divergente em $task"}
                        $outputs[$task]=$spoken
                    }
                    if($task.StartsWith('exportNote')){
                        $exported=Get-Content -Raw -LiteralPath "$profile/$k/ScribaDev/Notas/1.md"
                        if($exported -cne (Get-Content -Raw -LiteralPath "$meetings/1/notas.md")){throw "Nota exportada divergente em $engine"}
                    }
                    if($task.StartsWith('hour')){
                        $value=$stdout.Result.ReplaceLineEndings().Trim().Replace("$profile/$k","PROFILE").Replace("$profile\$k","PROFILE")
                        if($task -eq 'hourExport'){$value=(Get-FileHash $stdout.Result.Trim().Substring(11)).Hash}
                        if($outputs.ContainsKey("$task-$i") -and $value -cne $outputs["$task-$i"]){throw "Divergência em $task ($value)"}
                        $outputs["$task-$i"]=$value
                    }
                    if($task -eq 'greedy'){
                        $engine=@('whisper.cpp+app','phonema')[$k]
                        if($k -eq 0){$lines=Get-Content "$session/transcript.json" -Raw | ConvertFrom-Json}
                        else {$lines=($stdout.Result | ConvertFrom-Json).segments}
                        $spoken=($lines.text -join ' ').Trim()
                        if(!$spoken){throw "Transcrição vazia em $engine"}
                        if(!$i){Write-Host "$engine - $spoken"}
                    }
                    if($i){
                        [pscustomobject]@{
                            Test=$task; Engine=$engine; Round=$i
                            WallMs=[math]::Round($timer.Elapsed.TotalMilliseconds,3)
                            PeakBytes=[ScribaBenchMode]::Peak($p.Handle)
                        }
                    }
                } finally {$p.Dispose()}
            }
        }
    }
    $data | Select-Object Test,Engine,Round,@{Name='WallMs';Expression={$_.WallMs.ToString('F3',[Globalization.CultureInfo]::InvariantCulture)}},PeakBytes | Export-Csv -LiteralPath $Output
    $data | Group-Object Test,Engine | ForEach-Object {
        $mid=[math]::Floor($Rounds/2)
        $time=@($_.Group.WallMs | Sort-Object)
        $ram=@($_.Group.PeakBytes | Sort-Object)
        [pscustomobject]@{
            Test=$_.Name
            MedianMs=($time[$mid]+$time[$Rounds-1-$mid])/2
            MedianPeakMiB=[math]::Round(($ram[$mid]+$ram[$Rounds-1-$mid])/2MB,3)
        }
    }
} finally {
    if($null -ne $previous){[void][ScribaBenchMode]::SetErrorMode($previous)}
    Pop-Location
}

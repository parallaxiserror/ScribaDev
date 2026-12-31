#requires -Version 7
[CmdletBinding()]
param(
    [string]$Reference='build/cpp',
    [string]$Candidate='build/port',
    [string]$Output='build/blood-results.csv',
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
    $previous=[ScribaBenchMode]::SetErrorMode(0x8003)
    $runs=@((Resolve-Path $Reference).Path,(Resolve-Path $Candidate).Path)
    $profile=New-Item -ItemType Directory -Path "build/bench-$([guid]::NewGuid().ToString('N'))"
    foreach($bin in $runs){
        cmake "-Druntime=$bin" -P native/check_qt_runtime.cmake
        if($LASTEXITCODE){throw "Qt incompleto em $bin"}
        foreach($file in 'ScribaDevApp.exe','scriba_desktop.dll','scriba-wav.exe','scribadev.exe','check-speech.exe'){
            if(!(Test-Path -LiteralPath "$bin/$file")){throw "Falta $file em $bin"}
        }
    }
    if(!(Test-Path "$($runs[1])/scriba_blood.dll")){throw 'DLL Blood ausente'}
    if(Test-Path "$($runs[0])/scriba_blood.dll"){throw 'Use uma referência C++ em diretório separado'}
    $fixture=(Resolve-Path tests/fixtures/reuniao_exemplo).Path
    $model=(Resolve-Path build/speech/ggml-tiny.bin).Path
    $meetings="$($profile.FullName.Replace('\','/'))/meetings"
    foreach($i in 1..100) {
        $folder=New-Item -Type Directory -Path "$meetings/$i" -Force
        '{"status":"done","title":"Reunião de projeto","started_at":"2026-07-09T10:00:00","duration_seconds":120}' | Set-Content "$folder/meta.json"
        "# Reunião $i`n## Resumo`nAção pendente`n## Transcrição completa`nOlá!" | Set-Content "$folder/notas.md"
    }
    '{"start":1.15,"text":"Olá"}' | Set-Content "$meetings/1/mic.live.jsonl"
    foreach($k in 0,1){
        $dir=New-Item -Type Directory -Path "$profile/$k/ScribaDev" -Force
        "[output]`nrecordings_dir = '$meetings'" | Set-Content "$dir/config.toml"
    }
    $tasks=[ordered]@{
        version=@('scribadev.exe','--version')
        reindex100=@('scribadev.exe','reindex')
        search100=@('scribadev.exe','search','reunião')
        show=@('scribadev.exe','show','1','--transcript','--json')
        live=@('scribadev.exe','live','--pasta',"$meetings/1",'--json')
        wav=@('scriba-wav.exe','inspect',"$fixture/mic.wav")
        gui=@('ScribaDevApp.exe','--check-runtime')
        doctor=@('scribadev.exe','doctor','--ui')
        speech=@('check-speech.exe',$fixture,$model)
    }
    $outputs=@{}
    $data=foreach($task in $tasks.Keys){
        $command=$tasks[$task]
        for($i=0;$i -le $Rounds;++$i){
            foreach($k in @(($i%2),(1-$i%2))){
                $bin=$runs[$k]
                $info=[Diagnostics.ProcessStartInfo]::new("$bin/$($command[0])")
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
                    if($task -eq 'gui' -and ($stdout.Result + $stderr.Result) -notmatch 'UI OK'){throw 'A interface não iniciou'}
                    if($task -in 'version','reindex100','search100','show','live','wav'){
                        $text=$stdout.Result.ReplaceLineEndings()
                        if($outputs.ContainsKey($task) -and $text -cne $outputs[$task]){throw "Saída divergente em $task"}
                        if($task -eq 'reindex100' -and $text -notmatch '100 reunião'){throw "Índice incompleto"}
                        if($task -eq 'search100' -and $text -notmatch '20 resultado'){throw "Busca incompleta"}
                        $outputs[$task]=$text
                    }
                    if($i){
                        [pscustomobject]@{
                            Test=$task; Engine=@('C++','Blood+Qt')[$k]; Round=$i
                            WallMs=[math]::Round($timer.Elapsed.TotalMilliseconds,3)
                            PeakBytes=[ScribaBenchMode]::Peak($p.Handle)
                        }
                    }
                } finally {$p.Dispose()}
            }
        }
    }
    $data | Export-Csv -LiteralPath $Output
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

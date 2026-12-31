#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Blood,
    [string]$Qt='build/qt23/scribadev',
    [string]$Python='build/python23',
    [string]$R6,
    [string]$R8,
    [string]$Output='build/bench23.csv',
    [ValidateRange(0,30)][int]$Rounds=6,
    [string[]]$Tasks,
    [switch]$Regression
)
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    if (-not ('ScribaBench23' -as [type])) {
        Add-Type @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class ScribaBench23 {
    [DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);
    [StructLayout(LayoutKind.Sequential)]
    struct Counters {
        public uint cb, faults;
        public UIntPtr peakWorkingSet, workingSet, peakPaged, paged, peakNonpaged, nonpaged, pageFile, peakPageFile;
    }
    [DllImport("psapi.dll",SetLastError=true)]
    static extern bool GetProcessMemoryInfo(IntPtr h, out Counters stats, int cb);
    public static async System.Threading.Tasks.Task<string> Drain(System.Diagnostics.Process p, System.Diagnostics.Stopwatch watch) {
        var log=new System.Text.StringBuilder();
        string line;
        while((line=await p.StandardError.ReadLineAsync().ConfigureAwait(false))!=null)
            log.Append(watch.ElapsedMilliseconds).Append(' ').AppendLine(line);
        return log.ToString();
    }
    public static long Peak(IntPtr h) {
        Counters stats;
        if (!GetProcessMemoryInfo(h,out stats,Marshal.SizeOf<Counters>())) throw new Win32Exception();
        return checked((long)stats.peakWorkingSet.ToUInt64());
    }
}
"@
    }
    $previous=[ScribaBench23]::SetErrorMode(0x8003)
    if($Regression){
        $bins=[ordered]@{r6=$R6;r8=$R8;Blood=$Blood}
        if(!$Tasks){$Tasks='load','gpu20','gpu81','gpu324'}
    }else{
        $bins=[ordered]@{Python=$Python;Qt=$Qt;Blood=$Blood}
        if(!$Tasks){$Tasks='version','reindex','search','show','doctor','cpu20','gpu20','gpu81','gpu324'}
    }
    $names=@($bins.Keys)
    $root=New-Item -Type Directory "build/bench23-$([guid]::NewGuid())"
    Write-Host "Run $root"
    $model=(Resolve-Path 'build/speech/ggml-tiny.bin').Path
    $fixture='tests/fixtures/reuniao_exemplo'
    $pcm=[IO.File]::ReadAllBytes((Resolve-Path "$fixture/mic.wav").Path)
    if([Text.Encoding]::ASCII.GetString($pcm,36,4) -ne 'data' -or [BitConverter]::ToUInt32($pcm,40) -ne $pcm.Length-44){throw 'Wrong fixture'}
    $collection="$root/meetings"
    if($Tasks -match 'reindex|show|search'){
        foreach($i in 1..100){
            $folder=New-Item -Type Directory "$collection/$i" -Force
            '{"status":"done","title":"Reunião de projeto","started_at":"2026-07-09T10:00:00","ended_at":"2026-07-09T10:15:00","duration_seconds":900}'|Set-Content "$folder/meta.json"
            "# Reunião $i`n## Resumo`nProjeto de teste`n## Transcrição completa`nOlá!"|Set-Content "$folder/notas.md"
        }
    }
    foreach($name in $names){
        $bin=(Resolve-Path -LiteralPath $bins[$name]).Path
        $bins[$name]=$bin
        $cfg=New-Item -Type Directory "$root/$name/ScribaDev" -Force
        $weights=if($name -eq 'Python'){"$bin/tiny"}else{$model}
        @"
[audio]
archive_format='wav'
[whisper]
batch_size=1
model='$($weights.Replace('\','/'))'
device='auto'
beam_size=1
language='pt'
vad_filter=false
cpu_threads=6
[diarization]
enabled=false
[output]
recordings_dir='$($collection.Replace('\','/'))'
export_dir='$($root.FullName.Replace('\','/'))/$name/export'
"@|Set-Content "$cfg/config.toml"
    }
    foreach($task in $Tasks){
        $copies=switch($task){'gpu324'{16} 'gpu81'{4} 'gpu20'{1} 'cpu20'{1} default{0}}
        if($copies){
            $n=($pcm.Length-44)*$copies
            $wav=[byte[]]::new(44+$n)
            [Array]::Copy($pcm,$wav,44)
            [BitConverter]::GetBytes([int]($n+36)).CopyTo($wav,4)
            [BitConverter]::GetBytes([int]$n).CopyTo($wav,40)
            for($j=0;$j -lt $copies;$j++){[Array]::Copy($pcm,44,$wav,44+$j*($pcm.Length-44),$pcm.Length-44)}
            $meta=Get-Content "$fixture/meta.json" -Raw|ConvertFrom-Json
            $meta.streams.mic.audio_seconds=$n/32000
        }
        foreach($i in 0..$Rounds){
            foreach($j in 0..2){
                # All six permutations across each block of six measurements.
                $name=$names[($i+$(if($i%2){2*$j}else{$j}))%3]
                $bin=$bins[$name]
                $py=$name -eq 'Python'
                $exe="$bin/scribadev.exe"
                if($py){$exe=(Get-Item "$bin/runtime/cpython-3.12.16-*/python.exe").FullName}
                $info=[Diagnostics.ProcessStartInfo]::new($exe)
                $info.WorkingDirectory=$bin
                $info.CreateNoWindow=$true
                $info.UseShellExecute=$false
                $info.RedirectStandardOutput=$info.RedirectStandardError=$true
                $envMap=$info.Environment
                foreach($key in 'LOCALAPPDATA','HOME','APPDATA','USERPROFILE'){$envMap[$key]="$root/$name"}
                foreach($key in 'PYTHONHOME','PYTHONPATH','SCRIBA_VERIFY_CUDA','SCRIBA_WHISPER_MODEL','CUDA_VISIBLE_DEVICES'){[void]$envMap.Remove($key)}
                $envMap['PATH']="$bin;$env:SystemRoot\System32;$env:SystemRoot"
                if($py){
                    $info.WorkingDirectory="$bin/src"
                    $envMap['__PYVENV_LAUNCHER__']="$bin/venv/Scripts/python.exe"
                    $envMap['PYTHONNOUSERSITE']=$envMap['PYTHONUTF8']=$envMap['HF_HUB_OFFLINE']='1'
                    $info.ArgumentList.Add('-m')
                    $info.ArgumentList.Add('scriba.cli')
                }
                if($copies){
                    $dir=New-Item -Type Directory "$root/$task-$name-$i"
                    [IO.File]::WriteAllBytes("$dir/mic.wav",$wav)
                    $meta|ConvertTo-Json -Depth 8|Set-Content "$dir/meta.json"
                    $cli=@('transcribe',$dir.FullName)
                    if(!$py){$cli+='--model',$model}
                    if($task -eq 'cpu20'){$cli+='--cpu'}
                }else{
                    $cli=switch($task){
                        'load'{'components','--cuda'}
                        'version'{'--version'}
                        'doctor'{'doctor'}
                        'reindex'{'reindex'}
                        'search'{'search','projeto','--json'}
                        'show'{'show',"$collection/1",'--json','--transcript'}
                        default{throw "Unknown $task"}
                    }
                }
                foreach($a in $cli){$info.ArgumentList.Add($a)}
                $watch=[Diagnostics.Stopwatch]::StartNew()
                $p=[Diagnostics.Process]::Start($info)
                try{
                    $stdout=$p.StandardOutput.ReadToEndAsync()
                    $stderr=[ScribaBench23]::Drain($p,$watch)
                    if(!$p.WaitForExit(180000)){$p.Kill($true);throw 'Process timeout'}
                    $watch.Stop()
                    $peak=[ScribaBench23]::Peak($p.Handle)
                    $err=$stderr.Result
                    $out=$stdout.Result
                    if(!$i -or $p.ExitCode){"$out`n$err"|Set-Content "$root/$task-$name.log"}
                    if($p.ExitCode){throw "$task $name (exit $($p.ExitCode)) $($err.Substring([Math]::Max(0,$err.Length-420)))"}
                    $device=$textHash=$allocation=''
                    if($copies){
                        $device=(Get-Content "$dir/meta.json" -Raw|ConvertFrom-Json).whisper_device
                        $expected=if($task -eq 'cpu20'){'cpu'}else{'cuda'}
                        $spoken=((Get-Content "$dir/transcript.json" -Raw|ConvertFrom-Json).text -join ' ').Trim()
                        if($device -ne $expected -or $spoken -notmatch 'Bom dia'){throw "$task $name device=$device text=$($spoken.Substring(0,[math]::Min(70,$spoken.Length)))"}
                        $textHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($spoken)))
                        if($err -match '(?m)^(\d+) whisper_model_load: n_langs'){
                            $start=[long]$Matches[1]
                            if($err -match '(?m)^(\d+) whisper_model_load: +CUDA0 total size'){$allocation=([long]$Matches[1]-$start)}
                        }
                    }
                    if($task -eq 'load' -and $out -notmatch 'CUDA: OK'){throw 'No GPU'}
                    if($task -eq 'reindex' -and $out -notmatch '\b100\b'){throw "$name failed to index 100 meetings"}
                    if($task -eq 'search' -and @($out|ConvertFrom-Json).Count -ne 20){throw "$name empty search"}
                    if($task -eq 'show' -and $out -notmatch 'projeto'){throw "$name missing note"}
                    if(!$i){Write-Host "$name $task OK";continue}
                    $row=[pscustomobject]@{Task=$task;Engine=$name;Round=$i;WallMs=$watch.Elapsed.TotalMilliseconds.ToString("F3",[Globalization.CultureInfo]::InvariantCulture);PeakBytes=$peak;Device=$device;AllocationIntervalMs=$allocation;TextSHA256=$textHash}
                    $row|Export-Csv -Append -LiteralPath "$root/result.csv"
                }finally{$p.Dispose()}
            }
        }
    }
    if($Rounds){Copy-Item -LiteralPath "$root/result.csv" -Destination $Output}
}finally{
    if($null -ne $previous){[void][ScribaBench23]::SetErrorMode($previous)}
    Pop-Location
}

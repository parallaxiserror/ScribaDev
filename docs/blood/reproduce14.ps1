#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Candidate,
    [Parameter(Mandatory)][string]$Previous,
    [Parameter(Mandatory)][string]$TinyPlugin,
    [string]$Reference = "build/cpp",
    [string]$Cuda,
    [string]$OutDir = "build/r6-results"
)
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    $out=New-Item -Type Directory -Force -Path $OutDir
    $base=@{Desktop=$true;Candidate=$Candidate;TinyPlugin=$TinyPlugin;Rounds=5}
    ./tools/bench-blood.ps1 @base -Reference $Reference -Output "$out/windows14.csv"
    # The historical collector labels any earlier Blood package a2ecfcc.
    # Refuse to relabel an unrelated baseline as the previous desktop.
    $previousHash=(Get-FileHash "$Previous/scribadev.exe").Hash
    if($previousHash -ne '172E99FE909E5A632D2CB27588E848E52223EC8D4B5496A22B8AEEA37ACDB9FD'){throw 'O executável de referência precisa ser o do ZIP r2 (cad7770).'}
    foreach($test in 'revision14','index14'){
        $csv="$out/$test.csv"
        ./tools/bench-blood.ps1 @base -BloodReference -Reference $Previous -IndexOnly:($test -eq 'index14') -Output $csv
        $rows=Import-Csv $csv
        foreach($row in $rows){if($row.Engine -eq 'Blood-a2ecfcc'){$row.Engine='Blood-cad7770'}}
        $rows|Export-Csv -LiteralPath $csv
    }
    if(!$Cuda){return}
    $gpu=(Resolve-Path -LiteralPath $Cuda).Path
    $model=(Resolve-Path 'build/speech/ggml-tiny.bin').Path
    $homeDir=New-Item -Type Directory -Path "build/gpu-bench-$([guid]::NewGuid())"
    $config=New-Item -Type Directory -Path "$homeDir/ScribaDev"
    "[whisper]`nbeam_size=1`nvad_filter=false`ncpu_threads=6`nlanguage='pt'`n[diarization]`nenabled=false"|Set-Content "$config/config.toml"
    # One process per sample. Repeat the PCM payload, never the RIFF header.
    $fixture="tests/fixtures/reuniao_exemplo"
    $wav=[IO.File]::ReadAllBytes((Resolve-Path "$fixture/mic.wav").Path)
    if([Text.Encoding]::ASCII.GetString($wav,36,4) -ne "data" -or [BitConverter]::ToUInt32($wav,40) -ne $wav.Length-44){throw 'WAV de referência inesperado'}
    $measurements=foreach($copies in 1,4){
        $count=($wav.Length-44)*$copies
        $audio=[byte[]]::new(44+$count)
        [Array]::Copy($wav,$audio,44)
        [BitConverter]::GetBytes([int]($count+36)).CopyTo($audio,4)
        [BitConverter]::GetBytes([int]$count).CopyTo($audio,40)
        for($j=0;$j -lt $copies;$j++){[Array]::Copy($wav,44,$audio,44+$j*($wav.Length-44),$wav.Length-44)}
        $metaText=Get-Content "$fixture/meta.json" -Raw | ConvertFrom-Json
        $metaText.streams.mic.audio_seconds=$count/32000
        $job=if($copies -eq 1){'whisper'}else{'whisper81'}
        foreach($i in 0..5){
            foreach($k in @(($i%2),(1-$i%2))){
                $device=@("cpu","cuda")[$k]
                $dir=New-Item -Type Directory -Path "$homeDir/$job-$device-$i"
                [IO.File]::WriteAllBytes("$dir/mic.wav",$audio)
                $metaText|ConvertTo-Json -Depth 8|Set-Content "$dir/meta.json"
                $info=[Diagnostics.ProcessStartInfo]::new("$gpu/scribadev.exe")
                $info.WorkingDirectory=$gpu
                $info.CreateNoWindow=$true
                $info.UseShellExecute=$false
                $info.Environment['LOCALAPPDATA']=$info.Environment['HOME']=$homeDir.FullName
                $info.Environment['PATH']="$gpu;$env:SystemRoot\System32;$env:SystemRoot"
                [void]$info.Environment.Remove('SCRIBA_WHISPER_MODEL')
                $info.RedirectStandardOutput=$info.RedirectStandardError=$true
                foreach($a in 'transcribe',$dir.FullName,'--model',$model){$info.ArgumentList.Add($a)}
                if(!$k){$info.ArgumentList.Add('--cpu')}
                $timer=[Diagnostics.Stopwatch]::StartNew()
                $p=[Diagnostics.Process]::Start($info)
                try {
                    $stdout=$p.StandardOutput.ReadToEndAsync()
                    $stderr=$p.StandardError.ReadToEndAsync()
                    if(!$p.WaitForExit(120000)){$p.Kill($true);throw 'Tempo limite de transcrição'}
                    $timer.Stop()
                    if($p.ExitCode){throw $stderr.Result}
                    $meta=Get-Content "$dir/meta.json" -Raw|ConvertFrom-Json
                    if($meta.whisper_device -ne $device){throw "Motor esperado $device, encontrado $($meta.whisper_device)"}
                    $spoken=((Get-Content "$dir/transcript.json" -Raw|ConvertFrom-Json).text -join ' ').Trim()
                    if($spoken -notmatch 'Bom dia'){throw 'Confira o texto de saída'}
                    if(!$i){Write-Host "$job $device $spoken";continue}
                    [pscustomobject]@{Test=$job;Engine=$device;Round=$i;WallMs=$timer.Elapsed.TotalMilliseconds.ToString('F3',[Globalization.CultureInfo]::InvariantCulture);PeakBytes=[ScribaBenchMode]::Peak($p.Handle)}
                } finally {$p.Dispose()}
            }
        }
    }
    $measurements|Export-Csv -LiteralPath "$out/gpu14.csv"
} finally { Pop-Location }

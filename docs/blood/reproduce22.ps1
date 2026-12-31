#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$R6,
    [Parameter(Mandatory)][string]$R7,
    [Parameter(Mandatory)][string]$R8,
    [Parameter(Mandatory)][string]$R7Profile,
    [switch]$IntegrityOnly,
    [string]$Output='build/cuda22.csv'
)
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    $bins=@($R6,$R7,$R8)|ForEach-Object {(Resolve-Path -LiteralPath $_).Path}
    $oldProfile=(Resolve-Path -LiteralPath $R7Profile).Path
    $plugin="$oldProfile/ScribaDev/plugins/cuda/blood-cuda-ggml182-r1"
    if(!(Test-Path "$plugin/manifest.sig")){throw 'Perfil de teste da r7 sem o plugin instalado'}
    $model=(Resolve-Path 'build/speech/ggml-tiny.bin').Path
    $homeDir=New-Item -Type Directory -Path "build/bench-r8-$([guid]::NewGuid())"
    $profiles=@()
    foreach($k in 0..2){
        $profileDir=New-Item -Type Directory "$homeDir/$k"
        $profiles+=$profileDir.FullName
        $config=New-Item -Type Directory "$profileDir/ScribaDev"
        "[whisper]`ndevice='auto'`nbeam_size=1`nvad_filter=false`ncpu_threads=6`nlanguage='pt'`n[diarization]`nenabled=false"|Set-Content "$config/config.toml"
        if($k -eq 1){
            $dest=New-Item -Type Directory -Force "$config/plugins/cuda"
            Copy-Item -LiteralPath $plugin -Destination $dest -Recurse
        }
    }
    # One process per sample, with the r7 component only in its own isolated profile.
    $fixture="tests/fixtures/reuniao_exemplo"
    $wav=[IO.File]::ReadAllBytes((Resolve-Path "$fixture/mic.wav").Path)
    if([Text.Encoding]::ASCII.GetString($wav,36,4) -ne "data" -or [BitConverter]::ToUInt32($wav,40) -ne $wav.Length-44){throw 'WAV de referência inesperado'}
    $trials=if($IntegrityOnly){0}else{0,1,4,16}
    $measurements=foreach($copies in $trials){
        $count=($wav.Length-44)*$copies
        $audio=[byte[]]::new(44+$count)
        [Array]::Copy($wav,$audio,44)
        [BitConverter]::GetBytes([int]($count+36)).CopyTo($audio,4)
        [BitConverter]::GetBytes([int]$count).CopyTo($audio,40)
        for($j=0;$j -lt $copies;$j++){[Array]::Copy($wav,44,$audio,44+$j*($wav.Length-44),$wav.Length-44)}
        $metaText=Get-Content "$fixture/meta.json" -Raw | ConvertFrom-Json
        $metaText.streams.mic.audio_seconds=$count/32000
        $job=if(!$copies){'load'}elseif($copies -eq 1){'whisper'}elseif($copies -eq 4){'whisper81'}else{'whisper324'}
        foreach($i in 0..5){
            $order=if($IntegrityOnly){0,1}else{0,1,2}
            foreach($offset in $order){
                $k=($i+$offset)%$order.Count
                $device='cuda'
                $label=@('r6','r7','r8')[$k]
                if($IntegrityOnly){
                    $label=@('r8','r8-strict')[$k]
                    $k=2
                }
                $bin=$bins[$k]
                $dir=New-Item -Type Directory -Path "$homeDir/$job-$label-$i"
                [IO.File]::WriteAllBytes("$dir/mic.wav",$audio)
                $metaText|ConvertTo-Json -Depth 8|Set-Content "$dir/meta.json"
                $info=[Diagnostics.ProcessStartInfo]::new("$bin/scribadev.exe")
                $info.WorkingDirectory=$bin
                $info.CreateNoWindow=$true
                $info.UseShellExecute=$false
                $info.Environment['LOCALAPPDATA']=$info.Environment['HOME']=$profiles[$k]
                [void]$info.Environment.Remove('SCRIBA_VERIFY_CUDA')
                $info.Environment['PATH']="$bin;$env:SystemRoot\System32;$env:SystemRoot"
                if($label -eq 'r8-strict'){$info.Environment['SCRIBA_VERIFY_CUDA']='1'}
                [void]$info.Environment.Remove('SCRIBA_WHISPER_MODEL')
                $info.RedirectStandardOutput=$info.RedirectStandardError=$true
                if(!$copies){$info.Arguments='components --cuda'}else{
                    foreach($a in 'transcribe',$dir.FullName,'--model',$model){$info.ArgumentList.Add($a)}
                }
                $timer=[Diagnostics.Stopwatch]::StartNew()
                $p=[Diagnostics.Process]::Start($info)
                try {
                    $stdout=$p.StandardOutput.ReadToEndAsync()
                    $stderr=$p.StandardError.ReadToEndAsync()
                    if(!$p.WaitForExit(120000)){$p.Kill($true);throw 'Tempo limite de transcrição'}
                    $timer.Stop()
                    if($p.ExitCode){throw $stderr.Result}
                    if(!$copies){
                        if($stdout.Result -notmatch 'CUDA: OK'){throw 'CUDA ausente'}
                    }else{
                        $meta=Get-Content "$dir/meta.json" -Raw|ConvertFrom-Json
                        if($meta.whisper_device -ne $device){throw "Motor esperado $device, encontrado $($meta.whisper_device)"}
                        $spoken=((Get-Content "$dir/transcript.json" -Raw|ConvertFrom-Json).text -join ' ').Trim()
                        if($spoken -notmatch 'Bom dia'){throw 'Confira o texto de saída'}
                    }
                    if(!$i){Write-Host "$job $label OK";continue}
                    [pscustomobject]@{Test=$job;Engine=$label;Round=$i;WallMs=$timer.Elapsed.TotalMilliseconds.ToString('F3',[Globalization.CultureInfo]::InvariantCulture)}
                } finally {$p.Dispose()}
            }
        }
    }
    $measurements|Export-Csv -LiteralPath $Output
} finally { Pop-Location }

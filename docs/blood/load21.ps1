#requires -Version 7
param([Parameter(Mandatory)][string]$Candidate,[Parameter(Mandatory)][string]$PreviousCuda,
  [Parameter(Mandatory)][string]$TestProfile,[string]$Output="build/load21.csv")
$ErrorActionPreference="Stop"
$old=(Resolve-Path $PreviousCuda).Path
$new=(Resolve-Path $Candidate).Path
$profileDir=(Resolve-Path $TestProfile).Path
if(!(Test-Path "$profileDir/ScribaDev/plugins/cuda/blood-cuda-ggml182-r1/manifest.sig")){throw "Use um perfil com o componente já instalado"}
$rows=foreach($i in 0..5) {
    foreach($k in @(($i%2),(1-$i%2))) {
        $bin=@($old,$new)[$k]
        $info=[Diagnostics.ProcessStartInfo]::new("$bin/scribadev.exe")
        $info.WorkingDirectory=$bin
        $info.CreateNoWindow=$true
        $info.UseShellExecute=$false
        $info.Environment['LOCALAPPDATA']=$info.Environment['HOME']=$profileDir
        $info.Environment['PATH']="$bin;$env:SystemRoot\System32;$env:SystemRoot"
        $info.RedirectStandardOutput=$info.RedirectStandardError=$true
        $info.Arguments="components --cuda"
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $p=[Diagnostics.Process]::Start($info)
        try {
            $stdout=$p.StandardOutput.ReadToEndAsync()
            $stderr=$p.StandardError.ReadToEndAsync()
            if(!$p.WaitForExit(60000)){$p.Kill($true);throw 'Tempo limite de carregamento'}
            $timer.Stop()
            if($p.ExitCode -or $stdout.Result -notmatch "CUDA: OK"){throw $stderr.Result}
            if($i){[pscustomobject]@{Test='load';Engine=@('cuda-r6','cuda')[$k];Round=$i;WallMs=$timer.Elapsed.TotalMilliseconds.ToString("F3",[Globalization.CultureInfo]::InvariantCulture)}}
        } finally {$p.Dispose()}
    }
}
$rows|Export-Csv -LiteralPath $Output

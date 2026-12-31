#requires -Version 7
[CmdletBinding()]
param([string]$Build="build/desk",[string]$Output="dist/ScribaDev-Blood-win-x64.zip")
$ErrorActionPreference='Stop'
if(!$IsWindows){throw 'Use um host Windows x64.'}
$base=(Resolve-Path $Build).Path
$dir=New-Item -Type Directory -Path "$base/stage-$([guid]::NewGuid())"
cmake --install $base --config Release --component desktop --prefix $dir.FullName
if($LASTEXITCODE){throw "Falha ao instalar em $dir"}
foreach($file in Get-ChildItem $dir -Recurse -File){
    if($file.Name -match '^(Qt[56]|qwindows|scriba_desktop|tinyasr|cublas|cudart|ggml-(?!silero))'){throw "Arquivo não permitido $file"}
    if($file.Extension -in '.dll','.exe'){
        $deps=dumpbin /nologo /dependents $file.FullName
        if($LASTEXITCODE -or ($deps -match '(Qt[56].*|scriba_desktop)\.dll')){throw "Dependência inválida em $file"}
    }
}
Add-Type 'using System.Runtime.InteropServices; public static class BloodPackageMode { [DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode); }' -ErrorAction SilentlyContinue
$old=[BloodPackageMode]::SetErrorMode(0x8003)
try {
    foreach($exe in 'scribadev.exe','ScribaDevApp.exe'){
        $info=[Diagnostics.ProcessStartInfo]::new("$dir/$exe")
        $info.UseShellExecute=$false
        $info.CreateNoWindow=$true
        $info.Environment['PATH']="$dir;$env:SystemRoot\System32;$env:SystemRoot"
        $info.Environment['HOME']=$info.Environment['LOCALAPPDATA']="$base/package-check"
        $info.WorkingDirectory=$dir.FullName
        $info.Arguments='doctor --ui'
        $info.RedirectStandardOutput=$info.RedirectStandardError=$true
        $p=[Diagnostics.Process]::Start($info)
        try {
            $out=$p.StandardOutput.ReadToEndAsync()
            $err=$p.StandardError.ReadToEndAsync()
            if(!$p.WaitForExit(30000)){$p.Kill($true);throw "Timeout em $exe"}
            if($p.ExitCode -or $out.Result -notmatch 'UI OK'){throw "$exe $($p.ExitCode) $($out.Result) $($err.Result)"}
        } finally {$p.Dispose()}
    }
} finally {[void][BloodPackageMode]::SetErrorMode($old)}
$zip=[IO.Path]::GetFullPath($Output,$PWD.Path)
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($zip))
if(Test-Path -LiteralPath $zip){throw "O destino já existe em $zip"}
[IO.Compression.ZipFile]::CreateFromDirectory($dir.FullName,$zip)
"Stage $dir"
"Extracted bytes $((Get-ChildItem $dir -Recurse -File|Measure-Object Length -Sum).Sum)"
"ZIP bytes $((Get-Item $zip).Length)"
Get-FileHash -LiteralPath $zip | Format-List
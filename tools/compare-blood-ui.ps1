#requires -Version 7
param(
    [string]$ReferencePackage='build/cpp',
    [string]$Candidate='build/port',
    [string]$Output="build/blood-ui-$([guid]::NewGuid().ToString('N'))"
)
$ErrorActionPreference='Stop'
if(!$IsWindows){throw 'A captura requer Windows.'}
Push-Location (Split-Path -Parent $PSScriptRoot)
$environment=[Environment]::GetEnvironmentVariables()
try {
    if(Test-Path -LiteralPath $Output){throw 'Use uma pasta nova para não reutilizar quadros antigos.'}
    if(-not ('ScribaErrorMode' -as [type])){
        Add-Type -TypeDefinition 'using System.Runtime.InteropServices;public static class ScribaErrorMode { [DllImport("kernel32.dll")]public static extern uint SetErrorMode(uint mode); }'
    }
    $previous=[ScribaErrorMode]::SetErrorMode(0x8003)
    foreach($pair in @(@($ReferencePackage,'OFF'),@($Candidate,'ON'))){
        cmake "-Druntime=$($pair[0])" "-Dblood=$($pair[1])" -P native/check_qt_runtime.cmake
        if($LASTEXITCODE){throw "Runtime incompleto em $($pair[0])"}
    }
    $base=[IO.Path]::GetFullPath($Output,$PWD.Path)
    $env:HOME=$env:LOCALAPPDATA="$base/profile"
    $env:TEMP=$env:TMP="$base/temp"
    New-Item -ItemType Directory $env:TEMP,$env:HOME -Force | Out-Null
    $env:QT_QPA_PLATFORM='offscreen'
    $env:QT_FORCE_STDERR_LOGGING='1'
    $env:SCRIBA_VERIFY_PROFILE_NAME='tmpst9u4mqb'
    # The named profile is created and removed by each invocation. Run serially.
    foreach($scale in '1','1.5'){
        $env:QT_SCALE_FACTOR=$scale
        $sub=if($scale -eq '1'){''}else{"/scale-$scale"}
        foreach($theme in 'claude','sublime','vscode','light'){
            $dest="$base/cpp$sub/reference/$theme"
            & "$ReferencePackage/scribadev.exe" --verify-ui $dest $theme 2>&1 | Out-Null
            if($LASTEXITCODE){throw "Falha na referência $theme $scale"}
        }
    }
    & "$PSScriptRoot/audit-ui.ps1" -Package $Candidate -Reference "$base/cpp" -Output "$base/blood"
    $results=Import-Csv "$base/blood/result.csv"
    $diff=@($results | Where-Object DifferentPixels -ne '0')
    if($diff.Count -or $results.Count -lt 376){throw "$($diff.Count) diferenças em $($results.Count) quadros. Veja $base/blood/result.csv"}
    "$($results.Count) quadros iguais. Veja $base/blood/result.csv"
} finally {
    if($null -ne $previous){[void][ScribaErrorMode]::SetErrorMode($previous)}
    foreach($key in 'HOME','LOCALAPPDATA','TEMP','TMP','QT_QPA_PLATFORM','QT_FORCE_STDERR_LOGGING','QT_SCALE_FACTOR','SCRIBA_VERIFY_PROFILE_NAME'){
        [Environment]::SetEnvironmentVariable($key,$environment[$key],'Process')
    }
    Pop-Location
}

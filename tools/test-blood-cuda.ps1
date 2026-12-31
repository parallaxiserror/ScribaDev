#requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Exe,[string]$Source)
$ErrorActionPreference='Stop'
$cli=(Resolve-Path -LiteralPath $Exe).Path
$homeDir=New-Item -ItemType Directory -Path "build/teste CUDA ç-$([guid]::NewGuid())"
$old=$env:LOCALAPPDATA
$oldPath=$env:PATH
function Invoke-CudaTest([int]$Code,[string[]]$Arguments,[string]$Expected='') {
    $out=(& $cli @Arguments 2>&1 | Out-String)
    if($LASTEXITCODE -ne $Code -or ($Expected -and $out -notmatch $Expected)){throw "$Arguments ($LASTEXITCODE) $out"}
    Write-Host "OK ($Code) $Arguments"
}
function Switch-CudaByte([string]$Path) {
    $stream=[IO.File]::Open($Path,'Open','ReadWrite','None')
    try {
        $stream.Position=$stream.Length-1
        $last=$stream.ReadByte()
        $stream.Position=$stream.Length-1
        $stream.WriteByte($last -bxor 1)
    } finally { $stream.Dispose() }
}
try {
    $env:LOCALAPPDATA=$homeDir.FullName
    $env:PATH="$env:SystemRoot\System32;$env:SystemRoot"
    $target="$homeDir/ScribaDev/plugins/cuda/blood-cuda-ggml182-r1"
    Invoke-CudaTest 0 @('components','--cuda','--info')
    Invoke-CudaTest 1 @('components','--cuda','--check')
    Invoke-CudaTest 2 @('components','--cuda','--from','relative')
    Invoke-CudaTest 2 @('components','--cuda','--remove','extra')
    Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
    if(Test-Path $target){throw 'Detection must not install CUDA'}
    if(!$Source){return}
    $inputDir=(Resolve-Path -LiteralPath $Source).Path
    $install=@('components','--cuda','--from',$inputDir)
    Invoke-CudaTest 0 $install
    Invoke-CudaTest 0 @('components','--cuda','--check') 'CUDA: OK'
    Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu, cuda'
    $bad=New-Item -Type Directory -Path "$homeDir/bad"
    Copy-Item "$inputDir/manifest.*" $bad.FullName
    Switch-CudaByte "$bad/manifest.sig"
    Invoke-CudaTest 1 @('components','--cuda','--from',$bad.FullName)
    Invoke-CudaTest 0 @('components','--cuda','--check')
    foreach($file in 'manifest.json','manifest.sig','ggml-cuda.dll','cudart64_13.dll','cublas64_13.dll','cublasLt64_13.dll'){
        Switch-CudaByte "$target/$file"
        Invoke-CudaTest 1 @('components','--cuda','--check')
        Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
        Switch-CudaByte "$target/$file"
        Write-Host "Rejected modified $file"
    }
    'outside manifest' | Set-Content "$target/other.dll"
    Invoke-CudaTest 1 @('components','--cuda','--remove')
    Invoke-CudaTest 1 @('components','--cuda','--check')
    Remove-Item -LiteralPath "$target/other.dll"
    Switch-CudaByte "$target/cudart64_13.dll"
    Invoke-CudaTest 0 $install
    Invoke-CudaTest 0 @('components','--cuda','--check')
    Invoke-CudaTest 0 @('components','--cuda','--remove')
    Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
    if(Test-Path $target){throw 'Removal failed'}
} finally { $env:LOCALAPPDATA=$old; $env:PATH=$oldPath }

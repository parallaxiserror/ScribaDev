#requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Exe,[ValidateSet('CPU','CUDA')][string]$Edition='CPU',[switch]$RequireGpu)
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
$oldStrict=$env:SCRIBA_VERIFY_CUDA
try {
    $env:LOCALAPPDATA=$homeDir.FullName
    $env:PATH="$env:SystemRoot\System32;$env:SystemRoot"
    $root=Split-Path -Parent $cli
    # Old r7 installations must not participate, even with an invalid library.
    $oldPlugin=New-Item -ItemType Directory -Force "$homeDir/ScribaDev/plugins/cuda/blood-cuda-ggml182-r1"
    'obsolete' | Set-Content "$oldPlugin/ggml-cuda.dll"
    Invoke-CudaTest 0 @('components','--cuda','--info')
    foreach($option in '--install','--remove','--from'){
        Invoke-CudaTest 2 @('components','--cuda',$option)
    }
    if($Edition -eq 'CPU'){
        if(Test-Path "$root/cuda"){throw 'Unexpected CUDA directory'}
        Invoke-CudaTest 1 @('components','--cuda','--verify')
        Invoke-CudaTest 1 @('components','--cuda')
        Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
        return
    }
    Invoke-CudaTest 0 @('components','--cuda','--verify') 'SHA-256 OK'
    # Corrupt a private copy only. The official package is always read-only.
    $private=New-Item -ItemType Directory "$homeDir/edição CUDA"
    Copy-Item -LiteralPath $cli -Destination $private
    Copy-Item "$root/*.dll" -Destination $private
    Copy-Item -LiteralPath "$root/cuda" -Destination $private -Recurse
    $cli=Join-Path $private 'scribadev.exe'
    if($RequireGpu){
        Invoke-CudaTest 0 @('components','--cuda') 'CUDA: OK'
        Invoke-CudaTest 0 @('components','--cuda','--check') 'CUDA: OK'
        Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu, cuda'
    }
    $target="$private/cuda"
    $env:SCRIBA_VERIFY_CUDA='1'
    foreach($file in 'ggml-cuda.dll','cudart64_13.dll','cublas64_13.dll','cublasLt64_13.dll'){
        Switch-CudaByte "$target/$file"
        Invoke-CudaTest 1 @('components','--cuda','--verify')
        Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
        Switch-CudaByte "$target/$file"
        Write-Host "Rejected modified $file"
    }
    $env:SCRIBA_VERIFY_CUDA='0'
    'outside package' | Set-Content "$target/other.dll"
    Invoke-CudaTest 1 @('components','--cuda')
    Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
    Remove-Item -LiteralPath "$target/other.dll"
    Remove-Item -LiteralPath "$target/cublas64_13.dll"
    Invoke-CudaTest 1 @('components','--cuda')
    Invoke-CudaTest 0 @('doctor') 'Disponíveis: cpu\s'
} finally {
    $env:LOCALAPPDATA=$old
    $env:PATH=$oldPath
    $env:SCRIBA_VERIFY_CUDA=$oldStrict
    $base=[IO.Path]::GetFullPath((Join-Path $PWD 'build'))
    if($homeDir.Parent.FullName -eq $base -and $homeDir.Name -match '^teste CUDA ç-[0-9a-f-]{36}$'){
        Remove-Item -LiteralPath $homeDir.FullName -Recurse -Force
    }
}

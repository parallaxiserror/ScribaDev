#requires -Version 7
# Original Windows command line, isolated under the ignored build/ directory.
# Requires Git, uv and curl. Run this script in a separate pwsh -File process.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'A referência usa o Python e as dependências CUDA para Windows x64.' }
Set-Location (Join-Path $PSScriptRoot '../..')
$base = Join-Path $PWD 'build/python23'
$revision = 'a1b684ea1d4d2c7ddfa2d4a972c9a60eacd9237a'
$whisper = 'd90ca5fe260221311c53c58e660288d3deb8d356'
$env:UV_CACHE_DIR = "$base/cache"
$env:UV_PYTHON_INSTALL_DIR = "$base/runtime"
$env:UV_PYTHON_BIN_DIR = "$base/bin"
$env:UV_NO_CONFIG = '1'
$env:UV_SYSTEM_CERTS = 'true'
$env:UV_LINK_MODE = 'copy'
New-Item -ItemType Directory -Force "$base/tiny" | Out-Null

# The original revision may not be reachable from a shallow clone of port/blood.
$repo = $PWD.Path
git cat-file -e "$revision^{commit}" 2>$null
if ($LASTEXITCODE) {
    $repo = "$base/upstream"
    git init -q $repo
    if ($LASTEXITCODE) { throw 'git init' }
    git -C $repo fetch --no-tags --depth=1 https://github.com/allanrmartins/ScribaDev.git $revision
    if ($LASTEXITCODE) { throw 'git fetch' }
}
git -C $repo archive --format=zip -o "$base/src.zip" $revision -- scriba pyproject.toml README.md LICENSE
if ($LASTEXITCODE) { throw 'git archive' }
[IO.Compression.ZipFile]::ExtractToDirectory("$base/src.zip", "$base/src", $true)

$py = "$base/venv/Scripts/python.exe"
if (!(Test-Path -LiteralPath $py)) {
    uv venv --python 3.12.16 "$base/venv"
    if ($LASTEXITCODE) { throw 'uv venv' }
}
# Pin the versions from the Windows benchmark, including optional CUDA libraries.
@'
anyio==4.17.0
av==18.1.1
click==8.5.1
colorama==0.4.6
ctranslate2==4.9.5
et-xmlfile==2.0.0
faster-whisper==1.2.1
filelock==4.7.0
flatbuffers==26.12.11
fsspec==2026.9.0
h11==0.16.0
hf-xet==1.8.2
httpcore2==2.18.4
httpx2==2.18.4
huggingface-hub==2.9.0
idna==3.22
numpy==2.6.0
nvidia-cublas-cu12==12.9.2.10
nvidia-cuda-nvrtc-cu12==12.9.86
nvidia-cudnn-cu12==9.29.0.40
onnxruntime==1.32.0
openpyxl==3.1.5
packaging==26.4
protobuf==7.37.1
pyaudiowpatch==0.2.12.8
pyside6==6.11.3
pyside6-addons==6.11.3
pyside6-essentials==6.11.3
pyyaml==6.0.5
shiboken6==6.11.3
tokenizers==0.23.3
tqdm==4.70.2
truststore==0.10.5
typing-extensions==4.16.0
windows-toasts==1.3.1
winrt-runtime==3.2.1
winrt-windows-data-xml-dom==3.2.1
winrt-windows-foundation==3.2.1
winrt-windows-foundation-collections==3.2.1
winrt-windows-ui-notifications==3.2.1
'@ | Set-Content "$base/constraints.txt"
uv pip install --python $py -r "$base/src/pyproject.toml" --extra cuda -c "$base/constraints.txt"
if ($LASTEXITCODE) { throw 'uv pip install' }

# No download runs inside the benchmark. Keep the model out of the user cache.
$files = @{
    'config.json'    = 'A73A28CDFE1C43CCC7202FA333D1F89C202477271407AE9A7F19AFA52039CAC8'
    'model.bin'      = 'DCB76C6586FC06CBDAC6DD21F14CFD129CC4CDD9DCE19BF4FFA62E59CBE6E6D1'
    'tokenizer.json' = 'FB7B63191E9BB045082C79FD742A3106A12C99513AB30DF4A0D47FA6CB6FD0AB'
    'vocabulary.txt' = '34CE3FE1C5041027B3F8D42912270993F986DBC4BB34CF27F951E34A1E453913'
}
foreach ($name in $files.Keys) {
    $target = "$base/tiny/$name"
    if ((Test-Path -LiteralPath $target) -and (Get-FileHash -LiteralPath $target).Hash -eq $files[$name]) { continue }
    curl.exe -fsSL --retry 3 "https://huggingface.co/Systran/faster-whisper-tiny/resolve/$whisper/$name" -o "$target.part"
    if ($LASTEXITCODE -or (Get-FileHash -LiteralPath "$target.part").Hash -ne $files[$name]) { throw "Falha ao verificar $name" }
    Move-Item -LiteralPath "$target.part" -Destination $target -Force
}
Set-Location "$base/src"
$env:USERPROFILE = $env:LOCALAPPDATA = $env:APPDATA = $env:HOME = "$base/profile"
$env:PYTHONUTF8 = $env:HF_HUB_OFFLINE = $env:PYTHONNOUSERSITE = '1'
$env:PYTHONPATH = $env:PYTHONHOME = $null
$env:PATH = "$base/venv/Scripts;$env:SystemRoot\System32;$env:SystemRoot"
# Start the interpreter directly. The venv launcher on Windows creates a
# child process, so measuring the launcher's working set misses Python.
$env:__PYVENV_LAUNCHER__ = $py
& "$base/runtime/cpython-3.12.16-windows-x86_64-none/python.exe" -m scriba.cli --version
if ($LASTEXITCODE) { throw 'Falha ao testar a CLI original' }

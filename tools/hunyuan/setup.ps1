param([string]$Python, [switch]$MultiView)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$runtimeDir = Join-Path $project '.hunyuan3d'
$sourceDir = Join-Path $runtimeDir 'upstream'
$modelDir = Join-Path $runtimeDir 'model'
$tempDir = Join-Path $runtimeDir 'tmp'
$pythonExe = Join-Path $runtimeDir 'venv/Scripts/python.exe'
$revision = 'f8db63096c8282cb27354314d896feba5ba6ff8a'
$weightHash = 'bdbcef30dd0149a281e17d5b5b1fdad1122c904e098a42f3100e04e03c247bc4'
# -MultiView adds Hunyuan3D-2mv Turbo for turnaround sheets (front, left, back, right): 4,930,777,530 bytes.
$multiDir = Join-Path $runtimeDir 'model_mv'
$multiHash = '172d7a989b99f66af760da0080d8c6f6350c72609536cf0c55b87a4afa574e45'

function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe exited with $LASTEXITCODE" }
}

New-Item -ItemType Directory -Force -Path $runtimeDir,$modelDir,$tempDir | Out-Null
$oldTemp, $oldTmp = $env:TEMP, $env:TMP
try {
    $env:TEMP = $tempDir
    $env:TMP = $tempDir
    if (!(Test-Path $pythonExe)) {
        if (!$Python) {
            $Python = @("$env:LOCALAPPDATA/Programs/Python/Python311/python.exe",
                        "$env:USERPROFILE/.pyenv/pyenv-win/versions/3.11.9/python.exe",
                        "$env:LOCALAPPDATA/Programs/Python/Python310/python.exe") |
                        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        }
        if (!$Python) { throw 'Pass -Python with the path to 64-bit Python 3.10 or 3.11.' }
        Invoke-Checked $Python @('-m','venv',(Join-Path $runtimeDir 'venv'))
    }
    if (!(Test-Path $sourceDir)) {
        Invoke-Checked git @('clone','--filter=blob:none','--sparse','https://github.com/Tencent-Hunyuan/Hunyuan3D-2.git',$sourceDir)
    }
    Invoke-Checked git @('-C',$sourceDir,'checkout','--detach',$revision)
    Invoke-Checked git @('-C',$sourceDir,'sparse-checkout','set','hy3dgen')
    Invoke-Checked $pythonExe @('-m','pip','install','--no-cache-dir','--index-url','https://download.pytorch.org/whl/cu118','torch==2.6.0','torchvision==0.21.0')
    Invoke-Checked $pythonExe @('-m','pip','install','--no-cache-dir','-r',(Join-Path $PSScriptRoot 'requirements.txt'))
    $base = 'https://huggingface.co/tencent/Hunyuan3D-2mini/resolve/f90a0f7/hunyuan3d-dit-v2-mini-turbo'
    $weights = Join-Path $modelDir 'model.fp16.safetensors'
    if (!(Test-Path $weights)) {
        Invoke-Checked curl.exe @('--fail','--location','--retry','3','--continue-at','-','--output',"$weights.part","$base/model.fp16.safetensors")
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath "$weights.part").Hash -ne $weightHash) { throw 'Model checksum mismatch.' }
        Move-Item -LiteralPath "$weights.part" -Destination $weights
    } elseif ((Get-FileHash -Algorithm SHA256 -LiteralPath $weights).Hash -ne $weightHash) {
        throw 'Existing checkpoint failed SHA-256 verification.'
    }
    Invoke-Checked curl.exe @('--fail','--location','--retry','2','--output',(Join-Path $modelDir 'config.yaml'),"$base/config.yaml")
    if ($MultiView) {
        New-Item -ItemType Directory -Force -Path $multiDir | Out-Null
        $base = 'https://huggingface.co/tencent/Hunyuan3D-2mv/resolve/main/hunyuan3d-dit-v2-mv-turbo'
        $weights = Join-Path $multiDir 'model.fp16.safetensors'
        if (!(Test-Path $weights)) {
            Invoke-Checked curl.exe @('--fail','--location','--retry','3','--continue-at','-','--output',"$weights.part","$base/model.fp16.safetensors")
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath "$weights.part").Hash -ne $multiHash) { throw 'Multi-view model checksum mismatch.' }
            Move-Item -LiteralPath "$weights.part" -Destination $weights
        } elseif ((Get-FileHash -Algorithm SHA256 -LiteralPath $weights).Hash -ne $multiHash) {
            throw 'Existing multi-view checkpoint failed SHA-256 verification.'
        }
        Invoke-Checked curl.exe @('--fail','--location','--retry','2','--output',(Join-Path $multiDir 'config.yaml'),"$base/config.yaml")
    }
    Invoke-Checked $pythonExe @('-c','import torch; print(torch.cuda.get_device_name(0))')
} finally {
    $env:TEMP, $env:TMP = $oldTemp, $oldTmp
}

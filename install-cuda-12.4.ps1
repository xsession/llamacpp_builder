$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$CudaRoot = 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.4'
$TempRoot = 'C:\TEMP\cuda-12.4-redist'

New-Item -ItemType Directory -Force -Path $CudaRoot | Out-Null
Remove-Item -Recurse -Force $TempRoot -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $TempRoot | Out-Null

# Keep these versions in sync with llama.cpp's current
# .github/actions/windows-setup-cuda/action.yml CUDA 12.4 setup.
$Packages = @(
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_cudart/windows-x86_64/cuda_cudart-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvcc/windows-x86_64/cuda_nvcc-windows-x86_64-12.4.131-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvrtc/windows-x86_64/cuda_nvrtc-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/libcublas/windows-x86_64/libcublas-windows-x86_64-12.4.5.8-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvtx/windows-x86_64/cuda_nvtx-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_profiler_api/windows-x86_64/cuda_profiler_api-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/visual_studio_integration/windows-x86_64/visual_studio_integration-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_nvprof/windows-x86_64/cuda_nvprof-windows-x86_64-12.4.127-archive.zip',
    'https://developer.download.nvidia.com/compute/cuda/redist/cuda_cccl/windows-x86_64/cuda_cccl-windows-x86_64-12.4.127-archive.zip'
)

foreach ($Url in $Packages) {
    $FileName = Split-Path $Url -Leaf
    $ZipPath = Join-Path $TempRoot $FileName
    $ExtractPath = Join-Path $TempRoot ([IO.Path]::GetFileNameWithoutExtension($FileName))

    Write-Host "Downloading $FileName"
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $ZipPath

    Write-Host "Extracting $FileName"
    Expand-Archive -Path $ZipPath -DestinationPath $ExtractPath -Force

    $TopDirs = Get-ChildItem -Path $ExtractPath -Directory
    if (-not $TopDirs) {
        throw "No top-level directory found after extracting $FileName"
    }

    foreach ($TopDir in $TopDirs) {
        Copy-Item -Path (Join-Path $TopDir.FullName '*') -Destination $CudaRoot -Recurse -Force
    }
}

Remove-Item -Recurse -Force $TempRoot

$Nvcc = Join-Path $CudaRoot 'bin\nvcc.exe'
if (-not (Test-Path $Nvcc)) {
    throw "CUDA installation failed: nvcc.exe was not found at $Nvcc"
}

Write-Host 'CUDA toolkit installed:'
& $Nvcc --version

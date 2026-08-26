$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Run-Native {
    param(
        [Parameter(Mandatory = $true)][string]$File,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments
    )

    Write-Host "> $File $($Arguments -join ' ')"
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$File failed with exit code $LASTEXITCODE"
    }
}

$RepoUrl = 'https://github.com/ggml-org/llama.cpp.git'
$RepoDir = 'C:\src\llama.cpp'
$BuildDir = 'C:\build'
$OutputDir = 'C:\output'
$CudaRoot = $env:CUDA_PATH

$Ref = if ([string]::IsNullOrWhiteSpace($env:LLAMA_REF)) { 'master' } else { $env:LLAMA_REF.Trim() }
$CudaArchs = if ([string]::IsNullOrWhiteSpace($env:CUDA_ARCHS)) { '61-real' } else { $env:CUDA_ARCHS.Trim() }
$ForceMmq = $env:FORCE_MMQ -eq '1'
$CudaFlashAttn = $env:CUDA_FLASH_ATTN -ne '0'
$CudaGraphs = $env:CUDA_GRAPHS -ne '0'
$CleanBuild = $env:CLEAN_BUILD -eq '1'
$CleanOutput = $env:CLEAN_OUTPUT -ne '0'

if ([string]::IsNullOrWhiteSpace($env:BUILD_JOBS)) {
    $Jobs = [Math]::Max(1, [Environment]::ProcessorCount - 1)
} else {
    $Jobs = [int]$env:BUILD_JOBS
    if ($Jobs -lt 1) { throw 'BUILD_JOBS must be >= 1' }
}

Write-Host '============================================================'
Write-Host ' llama.cpp Windows x64 CUDA builder'
Write-Host " ref          : $Ref"
Write-Host " CUDA toolkit : $CudaRoot"
Write-Host " CUDA archs   : $CudaArchs"
Write-Host " jobs         : $Jobs"
Write-Host " force MMQ    : $ForceMmq"
Write-Host " flash attn   : $CudaFlashAttn"
Write-Host " CUDA graphs  : $CudaGraphs"
Write-Host '============================================================'

if (-not (Test-Path (Join-Path $CudaRoot 'bin\nvcc.exe'))) {
    throw "nvcc.exe not found under CUDA_PATH=$CudaRoot"
}

# The source volume is persistent, but master is always fetched/refreshed.
if (-not (Test-Path (Join-Path $RepoDir '.git'))) {
    # RepoDir can itself be a Docker volume mount point, so keep the root
    # directory and only clear its contents.
    New-Item -ItemType Directory -Force -Path $RepoDir | Out-Null
    Get-ChildItem -Force $RepoDir -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
    Run-Native git clone --filter=blob:none $RepoUrl $RepoDir
}

Push-Location $RepoDir
try {
    Run-Native git remote set-url origin $RepoUrl
    Run-Native git fetch --force --prune --tags origin

    if ($Ref -eq 'master') {
        Run-Native git checkout -B master origin/master
        Run-Native git reset --hard origin/master
    } else {
        $Commit = $null

        & git rev-parse --verify "$Ref^{commit}" *> $null
        if ($LASTEXITCODE -eq 0) {
            $Commit = (& git rev-parse "$Ref^{commit}").Trim()
        } else {
            & git rev-parse --verify "origin/$Ref^{commit}" *> $null
            if ($LASTEXITCODE -eq 0) {
                $Commit = (& git rev-parse "origin/$Ref^{commit}").Trim()
            }
        }

        if (-not $Commit) {
            throw "Unable to resolve LLAMA_REF '$Ref' after fetching origin and tags."
        }

        Run-Native git checkout --detach $Commit
        Run-Native git reset --hard $Commit
    }

    Run-Native git clean -ffd
    Run-Native git submodule update --init --recursive

    $GitCommit = (& git rev-parse HEAD).Trim()
    $GitDescribe = (& git describe --always --dirty --tags).Trim()
    $GitDate = (& git show -s --format=%cI HEAD).Trim()
}
finally {
    Pop-Location
}

New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null
if ($CleanBuild) {
    Write-Host 'Clearing persistent CMake build cache because CLEAN_BUILD=1'
    # BuildDir is a Docker volume mount point; clear children, not the mount root.
    Get-ChildItem -Force $BuildDir -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
}

$CMakeArgs = @(
    '-S', $RepoDir,
    '-B', $BuildDir,
    '-G', 'Ninja Multi-Config',
    '-DGGML_BACKEND_DL=ON',
    '-DGGML_NATIVE=OFF',
    '-DGGML_CPU=ON',
    '-DGGML_CUDA=ON',
    '-DGGML_CUDA_CUB_3DOT2=ON',
    "-DGGML_CUDA_FA=$($CudaFlashAttn.ToString().ToUpperInvariant())",
    "-DGGML_CUDA_GRAPHS=$($CudaGraphs.ToString().ToUpperInvariant())",
    '-DGGML_OPENMP=ON',
    '-DLLAMA_BUILD_BORINGSSL=ON',
    '-DLLAMA_BUILD_UI=OFF',
    "-DCMAKE_CUDA_ARCHITECTURES=$CudaArchs"
)
if ($ForceMmq) {
    $CMakeArgs += '-DGGML_CUDA_FORCE_MMQ=ON'
}

Run-Native cmake @CMakeArgs

$BuildArgs = @('--build', $BuildDir, '--config', 'Release', '--parallel', "$Jobs")
if (-not [string]::IsNullOrWhiteSpace($env:BUILD_TARGETS)) {
    $Targets = $env:BUILD_TARGETS.Split(';', [System.StringSplitOptions]::RemoveEmptyEntries)
    if ($Targets.Count -gt 0) {
        $BuildArgs += '--target'
        $BuildArgs += $Targets
    }
}
Run-Native cmake @BuildArgs

$BinDir = Join-Path $BuildDir 'bin\Release'
if (-not (Test-Path $BinDir)) {
    # Fallback for generators that emit directly into build\bin.
    $BinDir = Join-Path $BuildDir 'bin'
}
if (-not (Test-Path $BinDir)) {
    throw "Build completed but the binary directory was not found under $BuildDir\bin"
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
if ($CleanOutput) {
    Get-ChildItem -Force $OutputDir -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
}

Write-Host "Copying llama.cpp binaries from $BinDir"
Copy-Item -Path (Join-Path $BinDir '*') -Destination $OutputDir -Recurse -Force
Copy-Item -Path (Join-Path $RepoDir 'LICENSE') -Destination $OutputDir -Force

# Make the result runnable on another Windows host without installing the
# complete CUDA Toolkit. These are the DLLs used by the CUDA backend.
$CudaRuntimePatterns = @(
    'cudart64_*.dll',
    'cublas64_*.dll',
    'cublasLt64_*.dll',
    'nvrtc64_*.dll',
    'nvrtc-builtins64_*.dll'
)
foreach ($Pattern in $CudaRuntimePatterns) {
    Get-ChildItem -Path (Join-Path $CudaRoot 'bin') -Filter $Pattern -ErrorAction SilentlyContinue |
        ForEach-Object { Copy-Item $_.FullName -Destination $OutputDir -Force }
}

# Copy the MSVC runtime DLLs as well, making output more portable.
if (-not [string]::IsNullOrWhiteSpace($env:VCToolsRedistDir) -and (Test-Path $env:VCToolsRedistDir)) {
    $CrtDir = Get-ChildItem -Path $env:VCToolsRedistDir -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match 'x64\\Microsoft\.VC\d+\.CRT$' } |
        Select-Object -First 1

    if ($CrtDir) {
        Copy-Item -Path (Join-Path $CrtDir.FullName '*.dll') -Destination $OutputDir -Force
    }
}

# The upstream project primarily names its CLI llama-cli.exe (and currently
# also has a unified app in some configurations). Provide the requested
# llamacpp.exe convenience alias without removing upstream filenames.
$AliasSource = $null
foreach ($Candidate in @('llama.exe', 'llama-cli.exe')) {
    $CandidatePath = Join-Path $OutputDir $Candidate
    if (Test-Path $CandidatePath) {
        $AliasSource = $CandidatePath
        break
    }
}
if ($AliasSource) {
    Copy-Item $AliasSource (Join-Path $OutputDir 'llamacpp.exe') -Force
}

$NvccVersion = (& (Join-Path $CudaRoot 'bin\nvcc.exe') --version) -join [Environment]::NewLine
$CMakeVersion = (& cmake --version | Select-Object -First 1)
$CompilerVersion = (& cl 2>&1 | Select-Object -First 1)

$Info = @"
repository=$RepoUrl
requested_ref=$Ref
commit=$GitCommit
describe=$GitDescribe
commit_date=$GitDate
built_at_utc=$([DateTime]::UtcNow.ToString('o'))
target=windows-x86_64
backend=CUDA
gpu_profile=GeForce_GTX_1080_Pascal_SM61
cuda_architectures=$CudaArchs
force_mmq=$ForceMmq
cuda_flash_attention=$CudaFlashAttn
cuda_graphs=$CudaGraphs
cmake=$CMakeVersion
compiler=$CompilerVersion

$NvccVersion
"@
$Info | Set-Content -Path (Join-Path $OutputDir 'build-info.txt') -Encoding UTF8

$ExeCount = (Get-ChildItem $OutputDir -Filter '*.exe' -File -ErrorAction SilentlyContinue).Count
$DllCount = (Get-ChildItem $OutputDir -Filter '*.dll' -File -ErrorAction SilentlyContinue).Count

Write-Host ''
Write-Host '============================================================'
Write-Host ' BUILD COMPLETE'
Write-Host " llama.cpp : $GitDescribe ($GitCommit)"
Write-Host " output    : $OutputDir"
Write-Host " exe files : $ExeCount"
Write-Host " dll files : $DllCount"
Write-Host '============================================================'
Get-ChildItem $OutputDir | Sort-Object Name | Format-Table Name, Length -AutoSize

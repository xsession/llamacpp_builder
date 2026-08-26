$ErrorActionPreference = 'Stop'

function Get-DockerOs {
    $dockerOs = (docker info --format '{{.OSType}}' 2>$null).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw 'Docker is not running.'
    }

    return $dockerOs
}

function Get-DockerCliPath {
    $candidates = @(
        'C:\Program Files\Docker\Docker\DockerCli.exe',
        (Join-Path $Env:ProgramFiles 'Docker\Docker\DockerCli.exe')
    ) | Where-Object { $_ -and (Test-Path $_) }

    return $candidates | Select-Object -First 1
}

function Invoke-DockerBuildWithRetry {
    param(
        [string[]]$Arguments,
        [int]$MaxAttempts = 3
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        try {
            docker @Arguments
            if ($LASTEXITCODE -eq 0) {
                return
            }

            if ($attempt -eq $MaxAttempts) {
                exit $LASTEXITCODE
            }
        }
        catch {
            $message = $_.Exception.Message
            $isTransient = $message -match 'unexpected EOF|connection reset|TLS handshake timeout|i/o timeout|context canceled'
            if (-not $isTransient -or $attempt -eq $MaxAttempts) {
                throw
            }
        }

        Write-Host "Docker build failed on attempt $attempt of $MaxAttempts. Retrying..." -ForegroundColor Yellow
    }
}

Write-Host 'Checking Docker engine...'
$DockerOs = Get-DockerOs

if ($DockerOs -ne 'windows') {
    $dockerCliPath = Get-DockerCliPath
    if ($dockerCliPath) {
        Write-Host 'Attempting to switch Docker Desktop to Windows containers...'
        & $dockerCliPath -SwitchWindowsEngine | Out-Null
        $DockerOs = (docker info --format '{{.OSType}}' 2>$null).Trim()
    }

    if ($DockerOs -eq 'windows') {
        Write-Host 'Docker Desktop is now using Windows containers.' -ForegroundColor Green
    }
    else {
    Write-Host ''
    Write-Host 'Docker Desktop is currently using Linux containers.' -ForegroundColor Yellow
    Write-Host 'This CUDA build needs a native Windows/MSVC container.' -ForegroundColor Yellow
    if ($dockerCliPath) {
        Write-Host 'An automatic switch to Windows containers was attempted but did not complete.' -ForegroundColor Yellow
        Write-Host 'If Docker Desktop reports that Windows containers are disabled, enable the Windows "Containers" feature and restart Docker Desktop.' -ForegroundColor Yellow
    }
    else {
        Write-Host 'In Docker Desktop choose: Switch to Windows containers...' -ForegroundColor Yellow
    }
    Write-Host 'Then run this script again.' -ForegroundColor Yellow
    exit 2
    }
}

New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot 'output') | Out-Null

Push-Location $PSScriptRoot
try {
    Write-Host 'Building/updating the Windows CUDA builder image...'
    $dockerBuildMemory = '3GB'
    if ($env:DOCKER_BUILD_MEMORY) {
        $dockerBuildMemory = $env:DOCKER_BUILD_MEMORY
    }
    $dockerBuildArgs = @(
        'build'
        '--memory'
        $dockerBuildMemory
        '--isolation=hyperv'
        '--tag'
        'llamacpp-windows-cuda-builder:cuda12.4'
        '--file'
        'Dockerfile'
    )
    if ($env:WINDOWS_BASE_TAG) {
        $dockerBuildArgs += @('--build-arg', "WINDOWS_BASE_TAG=$($env:WINDOWS_BASE_TAG)")
    }
    $dockerBuildArgs += '.'
    Invoke-DockerBuildWithRetry -Arguments $dockerBuildArgs

    Write-Host 'Fetching latest llama.cpp and compiling it...'
    docker compose run --rm builder
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
finally {
    Pop-Location
}

Write-Host ''
Write-Host "Done. Native Windows CUDA binaries are in: $PSScriptRoot\output" -ForegroundColor Green

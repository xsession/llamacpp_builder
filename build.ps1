$ErrorActionPreference = 'Stop'

Write-Host 'Checking Docker engine...'
$DockerOs = (docker info --format '{{.OSType}}' 2>$null).Trim()
if ($LASTEXITCODE -ne 0) {
    throw 'Docker is not running.'
}

if ($DockerOs -ne 'windows') {
    Write-Host ''
    Write-Host 'Docker Desktop is currently using Linux containers.' -ForegroundColor Yellow
    Write-Host 'This CUDA build needs a native Windows/MSVC container.' -ForegroundColor Yellow
    Write-Host 'In Docker Desktop choose: Switch to Windows containers...' -ForegroundColor Yellow
    Write-Host 'Then run this script again.' -ForegroundColor Yellow
    exit 2
}

New-Item -ItemType Directory -Force -Path (Join-Path $PSScriptRoot 'output') | Out-Null

Push-Location $PSScriptRoot
try {
    Write-Host 'Building/updating the Windows CUDA builder image...'
    docker compose build builder
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host 'Fetching latest llama.cpp and compiling it...'
    docker compose run --rm builder
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
finally {
    Pop-Location
}

Write-Host ''
Write-Host "Done. Native Windows CUDA binaries are in: $PSScriptRoot\output" -ForegroundColor Green

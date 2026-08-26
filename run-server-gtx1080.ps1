param(
    [Parameter(Mandatory=$true)][string]$Model,
    [int]$Port = 8080,
    [int]$Context = 4096,
    [ValidateSet('f16','q8_0')][string]$KvCache = 'q8_0',
    [switch]$NoFlashAttention
)

$ErrorActionPreference = 'Stop'
$Server = Join-Path $PSScriptRoot 'output\llama-server.exe'
if (-not (Test-Path $Server)) { throw "Build output not found: $Server" }
if (-not (Test-Path $Model)) { throw "Model not found: $Model" }

# GTX 1080 has 8 GiB VRAM. This preset prioritizes fitting useful models and
# KV cache while preserving GPU offload. q8_0 KV is a good starting point for
# constrained VRAM; switch to f16 when the model leaves ample headroom.
$args = @(
    '--model', (Resolve-Path $Model).Path,
    '--host', '127.0.0.1',
    '--port', "$Port",
    '--n-gpu-layers', '999',
    '--ctx-size', "$Context",
    '--parallel', '1',
    '--batch-size', '512',
    '--ubatch-size', '128',
    '--cache-type-k', $KvCache,
    '--cache-type-v', $KvCache,
    '--kv-offload'
)

if (-not $NoFlashAttention) {
    $args += @('--flash-attn', 'on')
}

Write-Host "Starting GTX 1080 profile:" -ForegroundColor Cyan
Write-Host "$Server $($args -join ' ')"
& $Server @args
exit $LASTEXITCODE

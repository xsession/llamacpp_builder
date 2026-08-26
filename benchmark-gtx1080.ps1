param(
    [Parameter(Mandatory=$true)][string]$Model
)

$ErrorActionPreference = 'Stop'
$Bench = Join-Path $PSScriptRoot 'output\llama-bench.exe'
if (-not (Test-Path $Bench)) { throw "Build output not found: $Bench" }
if (-not (Test-Path $Model)) { throw "Model not found: $Model" }

# Full GPU offload where VRAM permits. llama-bench reports prompt-processing
# and token-generation throughput so the same GGUF can be compared after
# changing drivers, clocks, batch sizes or llama.cpp revisions.
& $Bench -m (Resolve-Path $Model).Path -ngl 999 -p 512 -n 128
exit $LASTEXITCODE

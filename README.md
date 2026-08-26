# llama.cpp Windows CUDA Docker builder — GTX 1080 optimized

This project uses a **Windows Docker container** as a reproducible build environment. Every invocation refreshes `ggml-org/llama.cpp` and compiles native Windows x64 CUDA binaries with MSVC + CUDA 12.4. The finished `.exe`/`.dll` files are copied into the host-mounted `./output` directory.

## GTX 1080 optimization

The GeForce GTX 1080 is a Pascal GPU with 8 GiB GDDR5X and CUDA Compute Capability **6.1 (SM61)**. This project therefore defaults to:

```dotenv
CUDA_ARCHS=61-real
```

`61-real` tells CMake/NVCC to emit native SM61 machine code only. Compared with a broad multi-generation build this:

- removes unused Volta/Turing/Ampere/Ada/Hopper kernels;
- reduces CUDA DLL size and build time;
- avoids first-run PTX JIT for the intended GPU;
- guarantees that Pascal SM61 code is actually present, unlike some generic/prebuilt packages.

Current llama.cpp identifies SM61 as Pascal and the architecture where `__dp4a` integer dot-product instructions become available. Quantized matrix multiplication already selects the appropriate Pascal path at runtime, so `GGML_CUDA_FORCE_MMQ` is **not** forced by default.

CUDA FlashAttention kernels and CUDA Graphs are compiled in. FlashAttention is useful for memory pressure and can improve prompt processing on Pascal for supported model shapes, but it remains model-dependent and can be disabled at runtime.

## Requirements

- Windows 10/11 Pro/Enterprise or Windows Server with Windows containers support
- Docker Desktop switched to **Windows containers**
- roughly 30+ GB free disk space for Windows Server Core, VS Build Tools, CUDA and caches
- an NVIDIA driver new enough to run a CUDA 12.x application on the target Windows system

A GPU is not required inside the build container. The GTX 1080 is needed only to run/test the produced binaries.

## Quick start

```powershell
Copy-Item .env.example .env
.\build.ps1
```

Or:

```powershell
docker build --isolation=hyperv --tag llamacpp-windows-cuda-builder:cuda12.4 --file Dockerfile .
docker compose run --rm builder
```

The default base image is `.NET Framework 4.8` on `windowsservercore-ltsc2019`, so the build works on Windows 10 hosts. On a Windows 11 or Server 2022 host you can opt into the newer LTSC 2022 base image:

```powershell
$env:WINDOWS_BASE_TAG='windowsservercore-ltsc2022'
\build.ps1
```

Output:

```text
output\
  llama-cli.exe
  llama-server.exe
  llama-bench.exe
  llama-quantize.exe
  llamacpp.exe
  ggml-cuda.dll
  ggml*.dll
  llama.dll
  cudart64_12.dll
  cublas64_12.dll
  cublasLt64_12.dll
  nvrtc*.dll
  build-info.txt
```

## Latest source on every run

`llama_source` is a persistent Docker volume, but every invocation executes a fresh `git fetch`. With:

```dotenv
LLAMA_REF=master
```

it hard-resets to current `origin/master` before compiling. The exact source commit is stored in `output\build-info.txt`.

For a reproducible tag/commit:

```powershell
$env:LLAMA_REF='b10516'
docker compose run --rm builder
```

## Build profile

Default `.env` values:

```dotenv
CUDA_ARCHS=61-real
BUILD_TARGETS=llama-cli;llama-server;llama-bench;llama-quantize
FORCE_MMQ=0
CUDA_FLASH_ATTN=1
CUDA_GRAPHS=1
CLEAN_BUILD=0
CLEAN_OUTPUT=1
```

### Why FORCE_MMQ=0?

Pascal has no tensor cores, and current llama.cpp's CUDA MMQ selection already routes suitable quantized work to the DP4A/custom-kernel path. Forcing MMQ globally is therefore unnecessary for a GTX 1080 and can remove llama.cpp's ability to choose the better implementation for a particular workload.

If you specifically want to A/B test it:

```powershell
$env:FORCE_MMQ='1'
$env:CLEAN_BUILD='1'
docker compose run --rm builder
```

## Incremental vs clean rebuild

Normal daily/latest-source rebuild:

```powershell
docker compose run --rm builder
```

Full clean rebuild after changing architecture or compile flags:

```powershell
$env:CLEAN_BUILD='1'
docker compose run --rm builder
```

When switching from an older V100/SM70 build to this GTX 1080 profile, do **one clean build**.

## Recommended GTX 1080 server preset

The included helper is tuned as a conservative starting point for the card's 8 GiB VRAM:

```powershell
.\run-server-gtx1080.ps1 -Model 'D:\models\model.gguf'
```

Defaults:

```text
--n-gpu-layers 999
--ctx-size 4096
--parallel 1
--batch-size 512
--ubatch-size 128
--cache-type-k q8_0
--cache-type-v q8_0
--kv-offload
--flash-attn on
```

If the complete model and F16 KV cache fit comfortably in VRAM:

```powershell
.\run-server-gtx1080.ps1 -Model 'D:\models\model.gguf' -KvCache f16
```

To disable FlashAttention for an incompatible model/head shape or for an A/B test:

```powershell
.\run-server-gtx1080.ps1 -Model 'D:\models\model.gguf' -NoFlashAttention
```

For larger models that do not fit fully into 8 GiB, llama.cpp will need fewer GPU layers. Run `llama-server --help` and tune `--n-gpu-layers` based on model size and the free VRAM reported during model load.

## Benchmark

```powershell
.\benchmark-gtx1080.ps1 -Model 'D:\models\model.gguf'
```

This runs `llama-bench` with full GPU offload where possible and measures prompt processing (`pp512`) plus generation (`tg128`). It is the recommended way to compare changes rather than assuming a build flag is faster.

## Multi-GPU note

This profile is for one or more **SM61 Pascal cards**. If you later mix the GTX 1080 with a GPU of another compute capability, add both architectures, for example:

```dotenv
CUDA_ARCHS=61-real;70-real
```

Do a clean build after changing that setting.

## Docker Desktop note

If:

```powershell
docker info --format '{{.OSType}}'
```

returns `linux`, switch Docker Desktop to **Windows containers** first. The Windows CUDA build uses MSVC + Windows NVCC, matching llama.cpp's upstream Windows CUDA build strategy.

# escape=`

# Microsoft recommends a .NET Framework Windows Server Core base for
# Visual Studio Build Tools containers.
ARG WINDOWS_BASE_TAG=windowsservercore-ltsc2019
FROM mcr.microsoft.com/dotnet/framework/runtime:4.8-${WINDOWS_BASE_TAG}

SHELL ["cmd", "/S", "/C"]

COPY install-vs-buildtools.cmd C:\scripts\install-vs-buildtools.cmd

# Install Visual Studio 2022 Build Tools with the native C++ workload.
RUN C:\scripts\install-vs-buildtools.cmd

SHELL ["powershell.exe", "-NoLogo", "-ExecutionPolicy", "Bypass", "-Command", "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue';"]

# Install command-line build dependencies.
RUN [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; `
    Invoke-Expression ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1')); `
    choco feature disable --name showDownloadProgress; `
    choco install git cmake ninja -y --no-progress

ENV PATH="C:\Program Files\Git\cmd;C:\Program Files\CMake\bin;C:\ProgramData\chocolatey\bin;${PATH}"

COPY install-cuda-12.4.ps1 C:\scripts\install-cuda-12.4.ps1
RUN C:\scripts\install-cuda-12.4.ps1

ENV CUDA_PATH="C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.4"
ENV CUDA_PATH_V12_4="C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.4"
ENV PATH="C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.4\bin;${PATH}"

COPY build-llamacpp.ps1 C:\scripts\build-llamacpp.ps1
COPY entrypoint.cmd C:\scripts\entrypoint.cmd

WORKDIR C:\src
ENTRYPOINT ["C:\\scripts\\entrypoint.cmd"]

# escape=`

# Microsoft recommends a .NET Framework Windows Server Core base for
# Visual Studio Build Tools containers.
FROM mcr.microsoft.com/dotnet/framework/runtime:4.8.1-windowsservercore-ltsc2022

SHELL ["cmd", "/S", "/C"]

# Install Visual Studio 2022 Build Tools with the native C++ workload.
RUN curl -SL --output C:\TEMP\vs_buildtools.exe https://aka.ms/vs/17/release/vs_buildtools.exe `
    && (start /w C:\TEMP\vs_buildtools.exe --quiet --wait --norestart --nocache `
        --installPath "%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools" `
        --add Microsoft.VisualStudio.Workload.VCTools `
        --includeRecommended `
        --remove Microsoft.VisualStudio.Component.Windows10SDK.10240 `
        --remove Microsoft.VisualStudio.Component.Windows10SDK.10586 `
        --remove Microsoft.VisualStudio.Component.Windows10SDK.14393 `
        --remove Microsoft.VisualStudio.Component.Windows81SDK `
        || IF "%ERRORLEVEL%"=="3010" EXIT 0) `
    && del /q C:\TEMP\vs_buildtools.exe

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

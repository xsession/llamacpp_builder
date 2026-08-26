@echo off
setlocal EnableExtensions

if not exist C:\TEMP mkdir C:\TEMP

curl -SL --output C:\TEMP\vs_buildtools.exe https://aka.ms/vs/16/release/vs_buildtools.exe
if errorlevel 1 exit /b %errorlevel%

curl -SL --output C:\TEMP\VisualStudio.chman https://aka.ms/vs/16/release/channel
if errorlevel 1 exit /b %errorlevel%

start /w C:\TEMP\vs_buildtools.exe --quiet --wait --norestart install --log C:\TEMP\vs_buildtools.log ^
  --channelId VisualStudio.16.Release ^
  --channelUri C:\TEMP\VisualStudio.chman ^
  --installChannelUri C:\TEMP\VisualStudio.chman ^
  --productId Microsoft.VisualStudio.Product.BuildTools ^
  --noUpdateInstaller ^
  --installPath "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools" ^
  --add Microsoft.VisualStudio.Workload.VCTools ^
  --remove Microsoft.VisualStudio.Component.Windows10SDK.10240 ^
  --remove Microsoft.VisualStudio.Component.Windows10SDK.10586 ^
  --remove Microsoft.VisualStudio.Component.Windows10SDK.14393 ^
  --remove Microsoft.VisualStudio.Component.Windows81SDK

set "VS_EXIT=%ERRORLEVEL%"
if "%VS_EXIT%"=="3010" set "VS_EXIT=0"
if not "%VS_EXIT%"=="0" (
  echo Visual Studio Build Tools install failed with exit code %VS_EXIT%.
  if exist C:\TEMP\vs_buildtools.log (
    echo --- C:\TEMP\vs_buildtools.log
    type C:\TEMP\vs_buildtools.log
  )
  powershell -NoLogo -ExecutionPolicy Bypass -Command "$logs = Get-ChildItem $env:TEMP -Filter 'dd_setup*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 5; foreach ($log in $logs) { Write-Host ('--- ' + $log.FullName); Get-Content $log.FullName }"
)

del /q C:\TEMP\vs_buildtools.exe
del /q C:\TEMP\VisualStudio.chman
exit /b %VS_EXIT%
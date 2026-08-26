@echo off
setlocal

set "VSDEVCMD=%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VSDEVCMD%" (
  echo ERROR: Visual Studio x64 environment script not found: %VSDEVCMD%
  exit /b 2
)

call "%VSDEVCMD%"
if errorlevel 1 exit /b %errorlevel%

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File C:\scripts\build-llamacpp.ps1
exit /b %errorlevel%

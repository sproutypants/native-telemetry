@echo off
setlocal
cd /d "%~dp0"
where clang.exe >nul 2>&1 || (echo LLVM clang.exe not found on PATH. & pause & exit /b 1)
where lld-link.exe >nul 2>&1 || (echo LLVM lld-link.exe not found on PATH. & pause & exit /b 1)
if not exist build mkdir build
if not exist bin mkdir bin
clang --target=x86_64-pc-windows-msvc -c src/main.s -o build/main.obj
if errorlevel 1 (echo Build failed. & pause & exit /b 1)
for %%L in (kernel32 user32 gdi32 setupapi shell32 netapi32 crypt32 hid dwmapi pdh) do (
  lld-link /lib /def:imports/%%L.def /machine:x64 /out:build/%%L.lib
  if errorlevel 1 (echo Build failed. & pause & exit /b 1)
)
lld-link /entry:main /subsystem:windows /machine:x64 /nodefaultlib /dynamicbase /nxcompat /out:bin/NativeTelemetry.exe build/main.obj build/kernel32.lib build/user32.lib build/gdi32.lib build/setupapi.lib build/shell32.lib build/netapi32.lib build/crypt32.lib build/hid.lib build/dwmapi.lib build/pdh.lib
if errorlevel 1 (echo Build failed. & pause & exit /b 1)
for %%F in (bin\NativeTelemetry.exe) do echo Built %%F ^(%%~zF bytes^)

pause

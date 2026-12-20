@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist bin\MonitorPanel.exe call Build.bat
if not exist bin\MonitorPanel.exe (
    pause
    exit /b 1
)
start "" "%~dp0bin\MonitorPanel.exe"
popd

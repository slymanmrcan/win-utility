@echo off
setlocal
if exist "%~dp0Build.bat" (
    call "%~dp0Build.bat"
    if errorlevel 1 exit /b 1
)
if not exist "%~dp0bin\DesktopPanel.exe" (
    echo DesktopPanel.exe is missing. Extract the full release ZIP.
    pause
    exit /b 1
)
start "" "%~dp0bin\DesktopPanel.exe"

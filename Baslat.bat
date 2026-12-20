@echo off
title Win11 Kit
cd /d "%~dp0"

if not exist "%~dp0win11-kit.ps1" (
    echo.
    echo  win11-kit.ps1 bulunamadi.
    echo  Zip dosyasini once bir klasore cikar, sonra Baslat.bat'i oradan calistir.
    echo.
    pause
    exit /b 1
)

echo Win11 Kit aciliyor... Yonetici izni sorulunca "Evet" de.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0win11-kit.ps1"

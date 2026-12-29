@echo off
setlocal DisableDelayedExpansion
title Gernam Remover
set "GR_BAT=%~f0"
set "GR_PS1=%~dp0GernamRemover.ps1"
if not exist "%GR_PS1%" (
    echo GernamRemover.ps1 must be in the same folder as this file.
    pause
    exit /b 2
)

rem With arguments: run as is. Without: ask for administrator rights, then show the menu.
if not "%~1"=="" goto run
fltmc >nul 2>&1
if not errorlevel 1 goto run
echo Asking for administrator rights...
powershell -NoProfile -Command "try { Start-Process -FilePath $env:GR_BAT -Verb RunAs -ErrorAction Stop } catch { exit 1 }"
if not errorlevel 1 exit /b 0
echo Continuing without administrator rights.

:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%GR_PS1%" %*
exit /b %errorlevel%

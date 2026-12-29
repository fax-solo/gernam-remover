@echo off
setlocal DisableDelayedExpansion
title Gernam Remover
set "GR_PS1=%~dp0GernamRemover.ps1"
set "GR_GUI=%~dp0GernamRemover-GUI.ps1"
if not exist "%GR_PS1%" goto missing

rem With arguments: command line. Without: open the window, as administrator if allowed.
if "%~1"=="" goto window
powershell -NoProfile -ExecutionPolicy Bypass -File "%GR_PS1%" %*
exit /b %errorlevel%

:window
if not exist "%GR_GUI%" goto missing
powershell -NoProfile -Command "$a = '-NoProfile -STA -ExecutionPolicy Bypass -File \"' + $env:GR_GUI + '\"'; try { Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $a -ErrorAction Stop } catch { Start-Process powershell.exe -WindowStyle Hidden -ArgumentList $a }"
exit /b %errorlevel%

:missing
echo Keep GernamRemover.bat, GernamRemover.ps1 and GernamRemover-GUI.ps1 in the same folder.
pause
exit /b 2

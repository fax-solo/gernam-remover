@echo off
setlocal EnableDelayedExpansion

set "TARGET_DIR=%~1"
if "%TARGET_DIR%"=="" set "TARGET_DIR=%CD%"
if "%TARGET_DIR:~-1%"=="\" set "TARGET_DIR=%TARGET_DIR:~0,-1%"

if not exist "%TARGET_DIR%" (
    echo Folder not found: "%TARGET_DIR%"
    pause
    exit /b 1
)

set "STAGE_ROOT=%TEMP%\g_exe_stage_%RANDOM%"
set "MANIFEST=%STAGE_ROOT%\paths_manifest.txt"
set "ZIP_PATH=%CD%\G_exes_backup.zip"

mkdir "%STAGE_ROOT%" >nul 2>&1
> "%MANIFEST%" echo ScanRoot=%TARGET_DIR%
>> "%MANIFEST%" echo ============================================================================

echo Scanning "%TARGET_DIR%" for G*.exe / g*.exe files (including hidden/system)...
set "COUNT=0"

for /f "delims=" %%F in ('dir /s /b /a-d "%TARGET_DIR%\g*.exe" 2^>nul') do (
    set "FULLPATH=%%~fF"
    set "FILENAME=%%~nxF"
    set "RELDIR=%%~dpF"

    set "DRIVE_CHAR=!RELDIR:~0,1!"
    set "TAIL_PATH=!RELDIR:~3!"
    if "!TAIL_PATH:~-1!"=="\" set "TAIL_PATH=!TAIL_PATH:~0,-1!"

    if defined TAIL_PATH (
        set "ZIP_SUBDIR=!DRIVE_CHAR!\!TAIL_PATH!"
    ) else (
        set "ZIP_SUBDIR=!DRIVE_CHAR!"
    )

    set "DEST_DIR=%STAGE_ROOT%\!ZIP_SUBDIR!"
    mkdir "!DEST_DIR!" >nul 2>&1

    powershell -NoProfile -Command "try { Copy-Item -LiteralPath '!FULLPATH!' -Destination '!DEST_DIR!\!FILENAME!' -Force -ErrorAction Stop } catch { Write-Host ('[ERROR] ' + $_.Exception.Message); exit 1 }"

    if exist "!DEST_DIR!\!FILENAME!" (
        :: Clear Hidden/System attributes ONLY on the staged copy so Compress-Archive includes it
        attrib -h -s "!DEST_DIR!\!FILENAME!" >nul 2>&1
        set /a COUNT+=1
        >> "%MANIFEST%" echo [!COUNT!] !FULLPATH!
        echo [ADDED] !FULLPATH!
    ) else (
        echo [LOCKED BY AV/PROCESS] !FULLPATH!
    )
)

echo.
if "!COUNT!"=="0" (
    echo No accessible g*.exe files could be copied under "%TARGET_DIR%".
    rmdir /s /q "%STAGE_ROOT%" >nul 2>&1
    pause
    exit /b 0
)

echo Packing !COUNT! file^(s^) into "%ZIP_PATH%"...
if exist "%ZIP_PATH%" del /f /q "%ZIP_PATH%"

:: Use .NET ZipFile directly so it reliably packs everything inside STAGE_ROOT
powershell -NoProfile -Command "Add-Type -AssemblyName System.IO.Compression.FileSystem; [System.IO.Compression.ZipFile]::CreateFromDirectory('%STAGE_ROOT%', '%ZIP_PATH%')"

rmdir /s /q "%STAGE_ROOT%" >nul 2>&1

if exist "%ZIP_PATH%" (
    echo [DONE] Saved !COUNT! file^(s^) with full folder paths to "%ZIP_PATH%".
) else (
    echo [ERROR] Failed to create "%ZIP_PATH%".
)

pause

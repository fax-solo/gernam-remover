@echo off
setlocal EnableDelayedExpansion

set "ZIP_FILE=%~1"
if "%ZIP_FILE%"=="" set "ZIP_FILE=%CD%\G_exes_backup.zip"

if not exist "%ZIP_FILE%" (
    echo Zip file not found: "%ZIP_FILE%"
    pause
    exit /b 1
)

set "EXTRACT_DIR=%TEMP%\gernam_restore_%RANDOM%"
set "STAGING_OUT=%CD%\restored_exes"
set "FOLDER_LIST=%EXTRACT_DIR%\_folders.txt"
mkdir "%EXTRACT_DIR%" >nul 2>&1

echo Extracting "%ZIP_FILE%"...
powershell -NoProfile -Command "Expand-Archive -LiteralPath '%ZIP_FILE%' -DestinationPath '%EXTRACT_DIR%' -Force"

if errorlevel 1 (
    echo [ERROR] Failed to extract zip archive.
    rmdir /s /q "%EXTRACT_DIR%" >nul 2>&1
    pause
    exit /b 1
)

:: Collect unique folders inside EXTRACT_DIR that contain g*.exe / G*.exe
type nul > "%FOLDER_LIST%"
for /f "delims=" %%F in ('dir /s /b /a-d "%EXTRACT_DIR%\g*.exe" 2^>nul') do (
    set "EXEDIR=%%~dpF"
    if "!EXEDIR:~-1!"=="\" set "EXEDIR=!EXEDIR:~0,-1!"
    findstr /x /i /c:"!EXEDIR!" "%FOLDER_LIST%" >nul 2>&1
    if errorlevel 1 (
        >> "%FOLDER_LIST%" echo !EXEDIR!
    )
)

set "TOTAL_RESTORED=0"

for /f "usebackq delims=" %%D in ("%FOLDER_LIST%") do (
    set "STAGE_FOLDER=%%D"

    :: Convert "<EXTRACT_DIR>\C\Games\Cyberpunk 2077" -> "C:\Games\Cyberpunk 2077"
    set "REL_PATH=!STAGE_FOLDER:%EXTRACT_DIR%\=!"
    set "ORIG_DRIVE=!REL_PATH:~0,1!:"
    set "REST_PATH=!REL_PATH:~2!"
    if defined REST_PATH (
        set "TARGET_FOLDER=!ORIG_DRIVE!\!REST_PATH!"
    ) else (
        set "TARGET_FOLDER=!ORIG_DRIVE!\"
    )

    :: Count g*.exe files directly in this folder
    set "FCOUNT=0"
    for /f "delims=" %%X in ('dir /b /a-d "!STAGE_FOLDER!\g*.exe" 2^>nul') do (
        set /a FCOUNT+=1
    )

    if !FCOUNT! GTR 0 (
        echo ============================================================================
        echo Folder : "!TARGET_FOLDER!"
        echo Files  : !FCOUNT! G/g-prefixed .exe file^(s^)
        for /f "delims=" %%X in ('dir /b /a-d "!STAGE_FOLDER!\g*.exe" 2^>nul') do (
            set "SAMPLE=%%X"
            echo   - !SAMPLE!  --^>  !SAMPLE:~1!
        )
        echo.

        set "CHOICE="
        set /p "CHOICE=Restore ALL !FCOUNT! file(s) in this folder [Y=Restore folder / S=Save to restored_exes / N=Skip folder]? "

        if /I "!CHOICE!"=="Y" (
            if not exist "!TARGET_FOLDER!" mkdir "!TARGET_FOLDER!" >nul 2>&1
            for /f "delims=" %%X in ('dir /b /a-d "!STAGE_FOLDER!\g*.exe" 2^>nul') do (
                set "OLD_NAME=%%X"
                set "NEW_NAME=!OLD_NAME:~1!"
                if defined NEW_NAME (
                    copy /y "!STAGE_FOLDER!\!OLD_NAME!" "!TARGET_FOLDER!\!NEW_NAME!" >nul 2>&1
                    if exist "!TARGET_FOLDER!\!NEW_NAME!" (
                        set /a TOTAL_RESTORED+=1
                        echo   [RESTORED] "!TARGET_FOLDER!\!NEW_NAME!"
                    ) else (
                        echo   [ERROR] Failed to write "!TARGET_FOLDER!\!NEW_NAME!"
                    )
                )
            )
        ) else if /I "!CHOICE!"=="S" (
            for /f "delims=" %%X in ('dir /b /a-d "!STAGE_FOLDER!\g*.exe" 2^>nul') do (
                set "OLD_NAME=%%X"
                set "NEW_NAME=!OLD_NAME:~1!"
                if defined NEW_NAME (
                    set "SAFE_SUB=%STAGING_OUT%\!ORIG_DRIVE:~0,1!\!REST_PATH!"
                    mkdir "!SAFE_SUB!" >nul 2>&1
                    copy /y "!STAGE_FOLDER!\!OLD_NAME!" "!SAFE_SUB!\!NEW_NAME!" >nul 2>&1
                    if exist "!SAFE_SUB!\!NEW_NAME!" (
                        set /a TOTAL_RESTORED+=1
                        echo   [SAVED] "!SAFE_SUB!\!NEW_NAME!"
                    )
                )
            )
        ) else (
            echo   [SKIPPED] Folder skipped.
        )
        echo.
    )
)

rmdir /s /q "%EXTRACT_DIR%" >nul 2>&1
echo ============================================================================
echo Done. Restored !TOTAL_RESTORED! file^(s^) total.
pause

@echo off
setlocal
cd /d "%~dp0"

set "SC_EXE=C:\Program Files\SuperCollider-3.14.1\sclang.exe"
set "SCD_FILE=%~n0.scd"

if not exist "%SCD_FILE%" (
    for %%F in (*.scd) do (
        set "SCD_FILE=%%~nxF"
        goto :launch
    )
)

:launch
if not exist "%SCD_FILE%" (
    echo Nessun file .scd trovato nella cartella "%~dp0".
    pause
    exit /b 1
)

start "" "%SC_EXE%" "%SCD_FILE%"
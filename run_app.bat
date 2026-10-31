@echo off
title FlightDelayIQ Platform Launcher
echo ============================================================
echo   FlightDelayIQ - Probabilistic Aviation Intelligence
echo ============================================================

:: Free port 3838 if already in use by a previous session
for /f "tokens=5" %%a in ('netstat -aon ^| findstr ":3838" ^| findstr "LISTENING"') do (
    echo Freeing port 3838 (PID: %%a)...
    taskkill /F /PID %%a >nul 2>&1
)

echo Starting Shiny application on http://127.0.0.1:3838 ...

if exist "C:\Program Files\R\R-4.6.1\bin\Rscript.exe" (
    "C:\Program Files\R\R-4.6.1\bin\Rscript.exe" run_app.R
) else (
    Rscript run_app.R
)

pause

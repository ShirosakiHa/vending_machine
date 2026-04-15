@echo off
REM ASCII-only. Runs scripts\init-db.ps1 (interactive prompts for MySQL).

setlocal EnableDelayedExpansion
cd /d "%~dp0"
if not exist "%~dp0scripts\init-db.ps1" (
  echo [BAT] ERROR: scripts\init-db.ps1 not found
  pause
  exit /b 1
)

title vending-init-db

echo ========================================
echo   Database init - scripts\init-db.ps1
echo ========================================
echo [BAT] Directory: %CD%
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\init-db.ps1"
set EC=!ERRORLEVEL!

echo.
echo [BAT] Exit code: !EC!
echo Press any key to close...
pause
exit /b !EC!

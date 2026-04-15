@echo off
REM Keep this file ASCII-only: GBK/UTF-8 mixing breaks cmd.exe on Chinese Windows.

setlocal EnableDelayedExpansion
cd /d "%~dp0"
if not exist "%~dp0start-all.ps1" (
  echo [BAT] ERROR: start-all.ps1 not found in:
  echo %~dp0
  echo Press any key to exit...
  pause
  exit /b 1
)

title vending-start-all

echo.
echo ========================================
echo   Vending machine - start-all
echo ========================================
echo [BAT] Directory: %CD%
echo [BAT] Launching PowerShell start-all.ps1 ...
echo ========================================
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-all.ps1"
set EXITCODE=!ERRORLEVEL!

echo.
echo ========================================
if "!EXITCODE!"=="0" (
  echo [BAT] Exit code: 0
  echo [BAT] If servers still run, this window stays open - normal.
) else (
  echo [BAT] Exit code: !EXITCODE!
  echo [BAT] Scroll up for red error text.
)
echo ========================================
echo.
echo Press any key to close this window...
pause
exit /b !EXITCODE!

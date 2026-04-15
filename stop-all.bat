@echo off
REM ASCII-only batch for Chinese Windows cmd.exe

setlocal EnableDelayedExpansion
cd /d "%~dp0"

title vending-stop-all

echo ========================================
echo   stop-all: ports 5173 8080 1883 3306
echo   Add -DevOnly for frontend+backend only
echo ========================================
echo.

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0stop-all.ps1" %*
set EC=!ERRORLEVEL!

echo.
echo [BAT] Exit code: !EC!
echo Press any key to close...
pause
exit /b !EC!

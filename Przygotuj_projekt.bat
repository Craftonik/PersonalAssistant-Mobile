@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Przygotuj_Android.ps1"
if errorlevel 1 (
  echo Przygotowanie nie powiodlo sie.
  pause
  exit /b 1
)
pause

@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Przygotuj_Android.ps1" -Build
if errorlevel 1 (
  echo.
  echo Budowa nie powiodla sie. Skopiuj tresc bledu lub zrob zrzut ekranu.
  pause
  exit /b 1
)
echo.
echo Gotowy plik APK jest w podfolderze dist.
pause

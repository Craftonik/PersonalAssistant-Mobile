@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Przygotuj_Android.ps1" -Build -Release
if errorlevel 1 (
  echo Budowa wydania nie powiodla sie. Sprawdz AKTUALIZACJE.md.
  pause
  exit /b 1
)
echo Gotowy podpisany APK w dist. Opublikuj go zgodnie z AKTUALIZACJE.md.
pause

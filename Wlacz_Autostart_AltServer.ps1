param([switch]$Disable, [string]$AltServerPath = "")
$ErrorActionPreference = 'Stop'
$startup = [Environment]::GetFolderPath('Startup')
$link = Join-Path $startup 'AltServer - Personal Assistant.lnk'
if ($Disable) {
    if (Test-Path $link) { Remove-Item $link -Force }
    Write-Host "Wylaczono skrot autostartu dodany przez ten skrypt."
    exit
}
if (-not $AltServerPath) {
    $choices = @()
    if (${env:ProgramFiles(x86)}) { $choices += (Join-Path ${env:ProgramFiles(x86)} 'AltServer\AltServer.exe') }
    if ($env:ProgramFiles) { $choices += (Join-Path $env:ProgramFiles 'AltServer\AltServer.exe') }
    $AltServerPath = $choices | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
}
if (-not $AltServerPath) { throw 'Nie znaleziono AltServer. Zainstaluj go z oficjalnej strony lub podaj -AltServerPath.' }
$exe = Get-Item -LiteralPath $AltServerPath
if ($exe.Name -ne 'AltServer.exe') { throw 'Wskaz plik AltServer.exe.' }
$w = New-Object -ComObject WScript.Shell
$s = $w.CreateShortcut($link)
$s.TargetPath = $exe.FullName
$s.WorkingDirectory = $exe.DirectoryName
$s.Save()
Write-Host 'AltServer uruchomi sie po zalogowaniu do Windows. Upewnij sie, ze nie jest blokowany i ze synchronizacja Wi-Fi dziala.'

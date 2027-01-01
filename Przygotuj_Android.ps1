param([switch]$Build,[switch]$Release)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if ($Release -and -not $Build) { throw 'Release requires -Build.' }
if ($Release -and -not (Test-Path 'android/key.properties')) { throw 'Missing android/key.properties. Read AKTUALIZACJE.md; never publish debug builds.' }
$flutter = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutter) {
    throw 'Flutter was not found. Install the stable Flutter SDK, add flutter/bin to PATH, then run flutter doctor.'
}
function Invoke-Flutter {
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter command failed (exit $LASTEXITCODE): $args" }
}
Invoke-Flutter --version
if (-not (Test-Path 'android/app/src/main/AndroidManifest.xml')) {
    $scaffold = Join-Path ([System.IO.Path]::GetTempPath()) ('pa_scaffold_' + [Guid]::NewGuid().ToString('N'))
    try {
        Invoke-Flutter create --no-pub --platforms=android --org pl.personalassistant --project-name personal_assistant $scaffold
        Copy-Item (Join-Path $scaffold 'android') -Destination 'android' -Recurse
        if (Test-Path (Join-Path $scaffold '.metadata')) { Copy-Item (Join-Path $scaffold '.metadata') '.metadata' }
    } finally { if (Test-Path $scaffold) { Remove-Item $scaffold -Recurse -Force } }
}
$main = Join-Path $PSScriptRoot 'android/app/src/main'
$kotlin = Join-Path $main 'kotlin/pl/personalassistant/personal_assistant'
New-Item $kotlin -ItemType Directory -Force | Out-Null
Copy-Item 'native/android/kotlin/*.kt' $kotlin -Force
Copy-Item 'native/android/AndroidManifest.xml' (Join-Path $main 'AndroidManifest.xml') -Force
Get-ChildItem 'native/android/res' -Directory | ForEach-Object {
    $dest = Join-Path (Join-Path $main 'res') $_.Name
    New-Item $dest -ItemType Directory -Force | Out-Null
    Copy-Item (Join-Path $_.FullName '*') $dest -Force
}
# local_auth on Android needs an AppCompat theme and a FragmentActivity.
$utf8 = New-Object System.Text.UTF8Encoding($false)
Get-ChildItem (Join-Path $main 'res') -Filter 'styles.xml' -Recurse | ForEach-Object {
    $s = [System.IO.File]::ReadAllText($_.FullName)
    $s = $s -replace '@android:style/Theme.Light.NoTitleBar','Theme.AppCompat.Light.NoActionBar'
    $s = $s -replace '@android:style/Theme.Black.NoTitleBar','Theme.AppCompat.DayNight.NoActionBar'
    [System.IO.File]::WriteAllText($_.FullName,$s,$utf8)
}
$kts = Join-Path $PSScriptRoot 'android/app/build.gradle.kts'
$groovy = Join-Path $PSScriptRoot 'android/app/build.gradle'
if (Test-Path $kts) {
    $s = [System.IO.File]::ReadAllText($kts)
    $s = $s -replace 'minSdk\s*=\s*flutter.minSdkVersion','minSdk = maxOf(flutter.minSdkVersion, 23)'
    if ($s -notmatch 'androidx.appcompat:appcompat') {
        $s += [Environment]::NewLine + 'dependencies { implementation("androidx.appcompat:appcompat:1.7.0") }' + [Environment]::NewLine
    }
    if ($s -notmatch 'com.google.mlkit:text-recognition:') {
        $s += [Environment]::NewLine + 'dependencies { implementation("com.google.mlkit:text-recognition:16.0.1") }' + [Environment]::NewLine
    }
    if ($s -notmatch 'androidx.exifinterface:exifinterface:') {
        $s += [Environment]::NewLine + 'dependencies { implementation("androidx.exifinterface:exifinterface:1.3.7") }' + [Environment]::NewLine
    }
    if ($s -notmatch 'PA_RELEASE_SIGNING') {
        $s = "import java.util.Properties" + [Environment]::NewLine + $s
        $s += @'

// PA_RELEASE_SIGNING
val paKeyFile = rootProject.file("key.properties")
if (paKeyFile.isFile) {
    val paKeys = Properties()
    paKeyFile.inputStream().use { paKeys.load(it) }
    android {
        val paSigning = signingConfigs.create("paRelease") {
            keyAlias = requireNotNull(paKeys.getProperty("keyAlias"))
            keyPassword = requireNotNull(paKeys.getProperty("keyPassword"))
            storeFile = file(requireNotNull(paKeys.getProperty("storeFile")))
            storePassword = requireNotNull(paKeys.getProperty("storePassword"))
        }
        buildTypes.getByName("release").signingConfig = paSigning
    }
}
'@
    }
    [System.IO.File]::WriteAllText($kts,$s,$utf8)
} elseif (Test-Path $groovy) {
    $s = [System.IO.File]::ReadAllText($groovy)
    $s = $s -replace 'minSdkVersion\s+flutter.minSdkVersion','minSdkVersion Math.max(flutter.minSdkVersion, 23)'
    if ($s -notmatch 'androidx.appcompat:appcompat') {
        $s += [Environment]::NewLine + "dependencies { implementation 'androidx.appcompat:appcompat:1.7.0' }" + [Environment]::NewLine
    }
    if ($s -notmatch 'com.google.mlkit:text-recognition:') {
        $s += [Environment]::NewLine + "dependencies { implementation 'com.google.mlkit:text-recognition:16.0.1' }" + [Environment]::NewLine
    }
    if ($s -notmatch 'androidx.exifinterface:exifinterface:') {
        $s += [Environment]::NewLine + "dependencies { implementation 'androidx.exifinterface:exifinterface:1.3.7' }" + [Environment]::NewLine
    }
    if ($s -notmatch 'PA_RELEASE_SIGNING') {
        $s += @'

// PA_RELEASE_SIGNING
def paKeyFile = rootProject.file('key.properties')
if (paKeyFile.isFile()) {
    def paKeys = new java.util.Properties()
    paKeyFile.withInputStream { paKeys.load(it) }
    android {
        signingConfigs {
            paRelease {
                keyAlias paKeys.getProperty('keyAlias')
                keyPassword paKeys.getProperty('keyPassword')
                storeFile file(paKeys.getProperty('storeFile'))
                storePassword paKeys.getProperty('storePassword')
            }
        }
        buildTypes.release.signingConfig = signingConfigs.paRelease
    }
}
'@
    }
    [System.IO.File]::WriteAllText($groovy,$s,$utf8)
} else {
    throw 'Android build.gradle was not generated.'
}
Invoke-Flutter pub get
Invoke-Flutter analyze --no-fatal-infos --no-fatal-warnings
Invoke-Flutter test
if ($Build) {
    $versionLine = Get-Content pubspec.yaml | Where-Object { $_ -match '^version:\s*[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+\s*$' } | Select-Object -First 1
    if (-not $versionLine) { throw 'Invalid version in pubspec.yaml.' }
    $version = ($versionLine -replace '^version:\s*','').Trim()
    New-Item 'dist' -ItemType Directory -Force | Out-Null
    if ($Release) {
        # Remove stale output before a new build; never distribute a prior build by mistake.
        if (Test-Path 'dist/PersonalAssistant.apk') { Remove-Item 'dist/PersonalAssistant.apk' -Force }
        Invoke-Flutter build apk --release
        Copy-Item 'build/app/outputs/flutter-apk/app-release.apk' 'dist/PersonalAssistant.apk' -Force
        $hash = (Get-FileHash 'dist/PersonalAssistant.apk' -Algorithm SHA256).Hash.ToLowerInvariant()
        Write-Host "Release tag: v$version" -ForegroundColor Green
        Write-Host "SHA-256: $hash"
        Write-Host "APK: $PSScriptRoot\dist\PersonalAssistant.apk" -ForegroundColor Green
    } else {
        Invoke-Flutter build apk --debug
        $name = 'dist/PersonalAssistant_' + ($version -split '\+')[0] + '_test.apk'
        Copy-Item 'build/app/outputs/flutter-apk/app-debug.apk' $name -Force
        Write-Host "APK: $PSScriptRoot\$name" -ForegroundColor Green
    }
} else {
    Write-Host 'Project prepared. Open it in Android Studio or use Buduj_APK.bat.' -ForegroundColor Green
}

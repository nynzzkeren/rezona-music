$ErrorActionPreference = "Stop"
$flutter = "C:\src\flutter\bin\flutter.bat"

if (-not (Test-Path $flutter)) {
    Write-Host "Flutter belum ada di C:\src\flutter. Menjalankan git clone..."
    New-Item -ItemType Directory -Force -Path "C:\src" | Out-Null
    git clone --depth 1 -b stable https://github.com/flutter/flutter.git C:\src\flutter
}

if (-not (Test-Path "android")) {
    & $flutter create --platforms=android --org com.aetherani --project-name aether_ani .
    $manifestPath = "android\app\src\main\AndroidManifest.xml"
    if (Test-Path $manifestPath) {
        $xml = Get-Content $manifestPath -Raw
        if ($xml -notmatch "android.permission.INTERNET") {
            $xml = $xml -replace "<application", "<uses-permission android:name=`"android.permission.INTERNET`"/>`n    <application"
            Set-Content -Path $manifestPath -Value $xml -Encoding UTF8
        }
    }
}

& $flutter pub get
& $flutter analyze
& $flutter test
& $flutter build apk --release
Write-Host "SELESAI! APK ada di: build\app\outputs\flutter-apk\app-release.apk"

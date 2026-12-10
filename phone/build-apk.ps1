# Tạo file cài Android đã ký: D:\DeckApp\dist\DeckApp-<phiên bản>.apk (bản cho điện thoại 64-bit)
# Chạy trong tab Terminal: powershell -ExecutionPolicy Bypass -File D:\DeckApp\phone\build-apk.ps1
# Cần android\key.properties và file khóa ký (xem phần ký trong android\app\build.gradle.kts).
$ErrorActionPreference = 'Stop'
# Phiên bản hiện trong Cài đặt › Ứng dụng. Bản sau: tăng $version (1.1, 1.2...) và luôn tăng $build thêm 1,
# Android chỉ cho cài đè khi $build lớn hơn bản đang cài.
$version = '2.1'
$build = 3

Set-Location $PSScriptRoot
flutter build apk --release --target-platform android-arm64 --build-name=$version --build-number=$build
if ($LASTEXITCODE -ne 0) { throw 'Build APK lỗi' }

$dist = Join-Path (Split-Path $PSScriptRoot -Parent) 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$apk = Join-Path $dist "DeckApp-$version.apk"
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' $apk -Force
Write-Host "Xong: $apk"

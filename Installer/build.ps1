# Tạo bộ cài Windows: D:\DeckApp\dist\DeckApp-Setup.msi
# Chạy: powershell -ExecutionPolicy Bypass -File D:\DeckApp\Installer\build.ps1
# Mọi file tạm và gói NuGet để ở D:\DeckApp\.build (ổ C gần đầy).
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$env:NUGET_PACKAGES = Join-Path $root '.build\nuget'
$env:NUGET_HTTP_CACHE_PATH = Join-Path $root '.build\nuget-http'
# WiX nén file trong thư mục tạm: để ở ổ D luôn
$env:TEMP = $env:TMP = Join-Path $root '.build\tmp'
New-Item -ItemType Directory -Force $env:TEMP | Out-Null
$publish = Join-Path $root '.build\publish'
$dist = Join-Path $root 'dist'

if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
dotnet publish (Join-Path $root 'Agent\Agent.csproj') -c Release -r win-x64 --self-contained true -o $publish
if ($LASTEXITCODE -ne 0) { throw 'Publish DeckAgent lỗi' }

dotnet build (Join-Path $PSScriptRoot 'DeckApp.Installer.wixproj') -c Release
if ($LASTEXITCODE -ne 0) { throw 'Đóng gói .msi lỗi' }

New-Item -ItemType Directory -Force $dist | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'bin\Release\DeckApp-Setup.msi') $dist -Force
Write-Host "Xong: $dist\DeckApp-Setup.msi"

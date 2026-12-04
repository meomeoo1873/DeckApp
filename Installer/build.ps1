# Tạo bộ cài Windows: D:\DeckApp\dist\DeckApp-Setup-<phiên bản>.exe và .msi (phiên bản lấy từ <Version> trong Agent\Agent.csproj)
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
$version = ([xml](Get-Content (Join-Path $root 'Agent\Agent.csproj') -Encoding UTF8)).Project.PropertyGroup.Version | Where-Object { $_ } | Select-Object -First 1
if (-not $version) { throw 'Thiếu <Version> trong Agent\Agent.csproj' }

if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
dotnet publish (Join-Path $root 'Agent\Agent.csproj') -c Release -r win-x64 --self-contained true -o $publish
if ($LASTEXITCODE -ne 0) { throw 'Publish DeckAgent lỗi' }

dotnet build (Join-Path $PSScriptRoot 'DeckApp.Installer.wixproj') -c Release -p:DeckVersion=$version
if ($LASTEXITCODE -ne 0) { throw 'Đóng gói .msi lỗi' }

dotnet build (Join-Path $PSScriptRoot 'Exe\DeckApp.Setup.wixproj') -c Release -p:DeckVersion=$version
if ($LASTEXITCODE -ne 0) { throw 'Đóng gói .exe lỗi' }

New-Item -ItemType Directory -Force $dist | Out-Null
$msi = Join-Path $dist "DeckApp-Setup-$version.msi"
$exe = Join-Path $dist "DeckApp-Setup-$version.exe"
Copy-Item (Join-Path $PSScriptRoot 'bin\Release\DeckApp-Setup.msi') $msi -Force
Copy-Item (Join-Path $PSScriptRoot 'Exe\bin\Release\DeckApp-Setup.exe') $exe -Force
Write-Host "Xong: $exe"
Write-Host "      $msi"

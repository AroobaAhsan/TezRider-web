$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

Write-Host 'Stopping Flutter, Dart, and Chrome processes...' -ForegroundColor Cyan
Get-Process flutter, dart, chrome -ErrorAction SilentlyContinue | Stop-Process -Force

Write-Host 'Cleaning stale Flutter build output...' -ForegroundColor Cyan
flutter clean

Write-Host 'Refreshing packages...' -ForegroundColor Cyan
flutter pub get

$env:DART_VM_OPTIONS = '--old_gen_heap_size=2048'
Write-Host 'Launching Chrome with a larger Dart VM heap...' -ForegroundColor Cyan
flutter run -d chrome --no-pub

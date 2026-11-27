$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $root
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK not found. Install Flutter for Windows and add its bin folder to PATH.'
}
Write-Host 'Preparing Ready to Go for Chrome preview (no Android Studio required)...'
flutter config --enable-web
if ($LASTEXITCODE -ne 0) { throw 'flutter config failed' }
flutter create --project-name ready_to_go --org com.readytogo --platforms=web .
if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
Write-Host 'Launching Chrome. Debug builds without a configured API use SRS-based preview schools.'
flutter run -d chrome
if ($LASTEXITCODE -ne 0) { throw 'flutter run failed' }

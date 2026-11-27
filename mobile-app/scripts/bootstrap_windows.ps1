$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $root
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK was not found on PATH. Install Flutter and retry.'
}
flutter create --project-name ready_to_go --org com.readytogo --platforms=android .
if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }
$manifest = 'android/app/src/main/AndroidManifest.xml'
$content = Get-Content $manifest -Raw
$permission = '<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />'
if (-not $content.Contains($permission)) {
  $content = [regex]::Replace($content, '(?s)(<manifest\b[^>]*>)', ('$1' + "`r`n    " + $permission), 1)
  [System.IO.File]::WriteAllText((Join-Path $root $manifest), $content)
}
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
Write-Host 'Stage 1 setup and Dart checks completed. Configure your real API before running.'

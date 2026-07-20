# Build Android APK (arm64) + strip engine debug symbols + re-sign
# Usage:
#   .\scripts\build-apk.ps1
#   .\scripts\build-apk.ps1 -ApiBaseUrl "http://192.168.10.105:8000/api"

param(
  [string]$ApiBaseUrl = "",
  [switch]$Emulator,
  [switch]$SkipStrip
)

$ErrorActionPreference = "Stop"
$front = (Resolve-Path (Join-Path $PSScriptRoot "..\BabyGo-front")).Path

if (Test-Path -LiteralPath "C:\flutter\bin\flutter.bat") {
  $flutter = "C:\flutter\bin\flutter.bat"
} else {
  $flutter = Join-Path $env:USERPROFILE "fvm\flutter\bin\flutter.bat"
  if (-not (Test-Path -LiteralPath $flutter)) { $flutter = "flutter" }
}

if (-not $env:PUB_HOSTED_URL) { $env:PUB_HOSTED_URL = "https://pub.flutter-io.cn" }
if (-not $env:FLUTTER_STORAGE_BASE_URL) { $env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn" }
if (-not $env:ANDROID_HOME -and (Test-Path "D:\AndroidSDK")) { $env:ANDROID_HOME = "D:\AndroidSDK"; $env:ANDROID_SDK_ROOT = "D:\AndroidSDK" }
if (-not $env:JAVA_HOME -and (Test-Path "D:\Android\Android Studio\jbr")) { $env:JAVA_HOME = "D:\Android\Android Studio\jbr" }
if ($env:JAVA_HOME) { $env:Path = "$env:JAVA_HOME\bin;" + $env:Path }

$lp = Join-Path $front "android\local.properties"
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "D:\AndroidSDK" }
$flutterSdk = if (Test-Path "C:\flutter") { "C:\\flutter" } else { ($flutter | Split-Path | Split-Path) -replace '\\','\\' }
@"
flutter.sdk=$flutterSdk
sdk.dir=$($sdk -replace '\\','\\')
"@ | Set-Content -Path $lp -Encoding ASCII

Set-Location $front

if ($ApiBaseUrl) {
  $url = $ApiBaseUrl
  $emu = "false"
} elseif ($Emulator) {
  $url = "http://10.0.2.2:8000/api"
  $emu = "true"
} else {
  $url = "http://192.168.10.105:8000/api"
  $emu = "false"
}

Write-Host "API_BASE_URL=$url"
Write-Host "flutter pub get..."
& $flutter pub get
if ($LASTEXITCODE -ne 0) { throw "pub get failed" }

Write-Host "Building release APK (arm64-v8a)..."
& $flutter build apk --release --target-platform android-arm64 `
  --dart-define="API_BASE_URL=$url" `
  --dart-define="ANDROID_EMULATOR=$emu"
if ($LASTEXITCODE -ne 0) { throw "build failed" }

$apkDir = Join-Path $front "build\app\outputs\flutter-apk"
$apk = Join-Path $apkDir "app-release.apk"
$py = Join-Path $PSScriptRoot "..\BabyGo-backend\venv\Scripts\python.exe"
if (-not (Test-Path $py)) { $py = "python" }

function Find-BuildTool([string]$name) {
  $bt = Join-Path $sdk "build-tools"
  if (-not (Test-Path $bt)) { return $null }
  $dirs = Get-ChildItem $bt -Directory | Sort-Object Name -Descending
  foreach ($d in $dirs) {
    $p = Join-Path $d.FullName $name
    if (Test-Path -LiteralPath $p) { return $p }
  }
  return $null
}

if (-not $SkipStrip) {
  Write-Host "Post-stripping debug symbols from APK..."
  & $py (Join-Path $PSScriptRoot "strip_apk.py") $apk
  if ($LASTEXITCODE -ne 0) { throw "strip failed" }

  $zipalign = Find-BuildTool "zipalign.exe"
  $apksigner = Find-BuildTool "apksigner.bat"
  $keystore = Join-Path $env:USERPROFILE ".android\debug.keystore"
  if (-not (Test-Path $keystore)) { throw "debug.keystore not found: $keystore" }
  if (-not $zipalign -or -not $apksigner) { throw "zipalign/apksigner not found under $sdk\build-tools" }

  $aligned = Join-Path $apkDir "app-release-aligned.apk"
  if (Test-Path $aligned) { Remove-Item $aligned -Force }
  Write-Host "zipalign..."
  & $zipalign -f -p 4 $apk $aligned
  if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }

  Write-Host "apksigner (debug)..."
  & $apksigner sign `
    --ks $keystore `
    --ks-pass pass:android `
    --key-pass pass:android `
    --ks-key-alias androiddebugkey `
    --out $apk `
    $aligned
  if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }
  Remove-Item $aligned -Force -ErrorAction SilentlyContinue

  Write-Host "verify..."
  & $apksigner verify --verbose $apk
  if ($LASTEXITCODE -ne 0) { throw "apk verify failed" }
}

Write-Host ""
Write-Host "APK ready: $apk"
if (Test-Path $apk) {
  Write-Host ("Size: {0:N1} MB" -f ((Get-Item $apk).Length/1MB))
}
Write-Host "Install: adb install -r `"$apk`""
Write-Host "Or download: http://192.168.10.105:8088/app-release.apk"

$ErrorActionPreference = "Continue"
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  exit
}

Write-Host "=== 1) Remove leftover C:\Users\gouhuo ==="
$dest = "C:\Users\gouhuo"
if (Test-Path $dest) {
  icacls $dest /grant Administrators:F /T /C /Q 2>$null | Out-Null
  $empty = "D:\tmp\empty-del-gouhuo"
  New-Item -ItemType Directory -Force -Path $empty | Out-Null
  robocopy $empty $dest /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
  cmd /c "rmdir /s /q `"$dest`""
  Remove-Item $empty -Force -ErrorAction SilentlyContinue
}
Write-Host "gouhuo folder gone=$(-not (Test-Path $dest))"

Write-Host "=== 2) Put Flutter on D:\flutter (ASCII forever) ==="
# Find source under C:\Users\*\fvm\flutter
$src = $null
Get-ChildItem "C:\Users" -Directory | ForEach-Object {
  $cand = Join-Path $_.FullName "fvm\flutter"
  if ((Test-Path (Join-Path $cand "bin\flutter.bat")) -and $_.Name -ne "gouhuo") {
    $src = $cand
  }
}
if (-not $src) {
  Write-Host "ERROR: cannot find existing flutter under C:\Users"
  pause
  exit 1
}
Write-Host "Source: $src"

$dst = "D:\flutter"
if (-not (Test-Path (Join-Path $dst "bin\flutter.bat"))) {
  Write-Host "Copying Flutter to D:\flutter (may take a few minutes)..."
  New-Item -ItemType Directory -Force -Path $dst | Out-Null
  robocopy $src $dst /E /COPY:DAT /R:2 /W:2 /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
  Write-Host "robocopy exit=$LASTEXITCODE"
} else {
  Write-Host "D:\flutter already has flutter.bat"
}

# Point C:\flutter -> D:\flutter
if (Test-Path "C:\flutter") { cmd /c "rmdir C:\flutter" 2>$null }
cmd /c "mklink /J C:\flutter D:\flutter"
Write-Host "C:\flutter -> D:\flutter"
Write-Host "flutter.bat=$(Test-Path 'D:\flutter\bin\flutter.bat')"

# Machine-wide env (all users, ASCII paths)
[Environment]::SetEnvironmentVariable("ANDROID_HOME", "D:\AndroidSDK", "Machine")
[Environment]::SetEnvironmentVariable("ANDROID_SDK_ROOT", "D:\AndroidSDK", "Machine")
[Environment]::SetEnvironmentVariable("JAVA_HOME", "D:\Android\Android Studio\jbr", "Machine")
[Environment]::SetEnvironmentVariable("PUB_HOSTED_URL", "https://pub.flutter-io.cn", "Machine")
[Environment]::SetEnvironmentVariable("FLUTTER_STORAGE_BASE_URL", "https://storage.flutter-io.cn", "Machine")
$mp = [Environment]::GetEnvironmentVariable("Path", "Machine")
if (-not $mp) { $mp = "" }
if ($mp -notlike "*D:\flutter\bin*") {
  [Environment]::SetEnvironmentVariable("Path", ($mp.TrimEnd(";") + ";D:\flutter\bin"), "Machine")
}
Write-Host "Machine env updated"

if (Test-Path "D:\gouhuo-migrate") {
  Remove-Item "D:\gouhuo-migrate" -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "DONE"
Write-Host "Dev paths (all ASCII):"
Write-Host "  Flutter  D:\flutter"
Write-Host "  Project  D:\Project\BabyGo"
Write-Host "  Android  D:\AndroidSDK"
Write-Host "Continue using your current Windows account; Chinese username no longer affects builds."
pause

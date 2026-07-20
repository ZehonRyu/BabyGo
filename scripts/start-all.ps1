# BabyGo one-click start (Windows PowerShell)
# Usage: .\scripts\start-all.ps1

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path "$Root\BabyGo-backend")) { $Root = "D:\Project\BabyGo" }

Write-Host "==> Start MySQL + Redis (docker profile: core)"
Set-Location "$Root\BabyGo-backend\docker"
docker compose --profile core up -d mysql redis

Write-Host "==> Wait MySQL"
for ($i = 0; $i -lt 40; $i++) {
  $out = docker exec babygo_mysql mysqladmin ping -h 127.0.0.1 -uroot -proot123 2>&1 | Out-String
  if ($out -match "mysqld is alive") { break }
  Start-Sleep -Seconds 2
}

Write-Host "==> Start backend :8000"
$venvPy = "$Root\BabyGo-backend\venv\Scripts\python.exe"
if (-not (Test-Path $venvPy)) { $venvPy = "python" }
Start-Process -FilePath "cmd.exe" -ArgumentList "/c","`"$venvPy`" -m uvicorn app.main:app --host 0.0.0.0 --port 8000 > `"$Root\backend_run.log`" 2>&1" -WorkingDirectory "$Root\BabyGo-backend" -WindowStyle Hidden

Write-Host "==> Start Flutter web :5001"
$flutter = "$env:USERPROFILE\fvm\flutter\bin\flutter.bat"
if (-not (Test-Path $flutter)) { $flutter = "flutter" }
Start-Process -FilePath "cmd.exe" -ArgumentList "/c","`"$flutter`" run -d web-server --web-hostname localhost --web-port 5001 > `"$Root\flutter_run.log`" 2>&1" -WorkingDirectory "$Root\BabyGo-front" -WindowStyle Hidden

Write-Host "==> Start Admin :3000 (optional)"
if (Test-Path "$Root\BabyGo-admin\package.json") {
  Start-Process -FilePath "cmd.exe" -ArgumentList "/c","npm run dev > `"$Root\admin_run.log`" 2>&1" -WorkingDirectory "$Root\BabyGo-admin" -WindowStyle Hidden
}

Write-Host ""
Write-Host "Started:"
Write-Host "  Frontend  http://localhost:5001"
Write-Host "  Backend   http://localhost:8000/docs"
Write-Host "  Admin     http://localhost:3000"
Write-Host "  Admin account tip: promote with scripts/ensure_admin.py"

# BabyGo stop frontend/backend processes
$ErrorActionPreference = "SilentlyContinue"

Get-CimInstance Win32_Process | Where-Object {
  $_.CommandLine -match 'uvicorn app.main|web-port 5001|flutter_tools.snapshot run -d web-server|vite'
} | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

@(5001, 8000, 3000) | ForEach-Object {
  Get-NetTCPConnection -LocalPort $_ -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
    Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue
  }
}

Write-Host "Frontend/backend/admin stopped. MySQL/Redis containers kept running."
Write-Host "Stop DB: docker compose --profile core -f BabyGo-backend/docker/docker-compose.yml stop"

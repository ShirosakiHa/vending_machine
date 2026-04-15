$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
if (-not (Test-Path (Join-Path $Root 'node_modules'))) {
  Write-Host '首次运行：npm install ...' -ForegroundColor Yellow
  npm install
}
Write-Host '启动 Vite (5173)...' -ForegroundColor Cyan
npm run dev

#Requires -Version 5.1
param(
  [switch] $DevOnly
)
# 一键停止: 5173/8080; 默认含 1883/3306. 加 -DevOnly 仅停前后端.

[Console]::InputEncoding = [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
try { chcp 65001 | Out-Null } catch { }

$ErrorActionPreference = 'SilentlyContinue'

function W($m) { Write-Host $m -ForegroundColor Cyan }
function Ok($m) { Write-Host $m -ForegroundColor Green }

function Stop-Port([int] $Port) {
  $conns = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
  $ids = $conns | Select-Object -ExpandProperty OwningProcess -Unique
  foreach ($procId in $ids) {
    if ($procId -and $procId -gt 0) {
      Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
      Ok "已结束监听 $Port 的进程 PID=$procId"
    }
  }
}

W '========== stop-all =========='
Stop-Port 5173
Stop-Port 8080
if (-not $DevOnly) {
  W '同时停止 EMQX(1883) 与 MySQL(3306)...'
  Stop-Port 1883
  Stop-Port 3306
}
Ok '完成.'

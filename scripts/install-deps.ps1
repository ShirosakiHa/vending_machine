# 一键尝试安装 JDK17 / MySQL / EMQX（winget，需已安装 winget）
# 若包名变更导致失败，请用 winget search 自行搜索后改 ID
$ErrorActionPreference = 'Stop'
Write-Host '使用 winget 安装依赖（需管理员建议）...' -ForegroundColor Cyan

function Try-Winget($id, $name) {
  Write-Host "安装: $name ($id)..." -ForegroundColor Yellow
  try {
    winget install -e --id $id --accept-package-agreements --accept-source-agreements
  } catch {
    Write-Host "  跳过或失败: $_" -ForegroundColor Red
  }
}

Try-Winget 'EclipseAdoptium.Temurin.17.JDK' 'Temurin JDK 17'
Try-Winget 'Oracle.MySQL' 'MySQL'
Try-Winget 'EMQX.EMQX' 'EMQX'

Write-Host '完成后请重启终端，并设置 MySQL root 密码为 root（与本项目 application.yml 一致）。' -ForegroundColor Green

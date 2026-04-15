# 检查 JDK / MySQL / EMQX（仅输出，不安装）
$ErrorActionPreference = 'Continue'
Write-Host '========== 环境检查 ==========' -ForegroundColor Cyan
Write-Host '[JDK]'
try { java -version 2>&1 | Write-Host } catch { Write-Host '  未发现 java' -ForegroundColor Yellow }
Write-Host '[MySQL 客户端]'
try { & mysql --version 2>&1 | Write-Host } catch { Write-Host '  未在 PATH 发现 mysql' -ForegroundColor Yellow }
Write-Host '[MySQL 服务]'
Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'mysql' -or $_.DisplayName -match 'MySQL' } | Format-Table Name, Status -AutoSize
Write-Host '[EMQX 服务]'
Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'emqx' -or $_.DisplayName -match 'EMQX' } | Format-Table Name, Status -AutoSize
Write-Host '========================' -ForegroundColor Cyan

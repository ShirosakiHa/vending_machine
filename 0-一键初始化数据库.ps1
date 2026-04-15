#Requires -Version 5.1
# 首次或重置数据库: 按提示输入账号密码, 导入 schema + 测试数据
#
# 非交互示例（无窗口输入、适合 CI）:
#   .\0-一键初始化数据库.ps1 -NonInteractive -DbHost 127.0.0.1 -DbUser root -DbPassword '你的密码' -SkipYml
# 空密码:
#   .\0-一键初始化数据库.ps1 -NonInteractive -DbHost 127.0.0.1 -DbUser root -DbPassword '' -SkipYml
#
# 找不到 mysql.exe 时指定客户端路径:
#   $env:VENDING_MYSQL_EXE = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe'
# 或: .\0-一键初始化数据库.ps1 -MysqlExe 'C:\...\mysql.exe'
#
# Set-ExecutionPolicy 若提示被更具体策略覆盖，可忽略（当前会话多为 Bypass，不影响运行）。

param(
  [string]$MysqlExe,
  [string]$DbHost,
  [string]$DbUser,
  [string]$DbPassword,
  [switch]$NonInteractive,
  [switch]$SkipYml,
  [switch]$Quiet
)

[Console]::InputEncoding = [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
try { chcp 65001 | Out-Null } catch { }

$ErrorActionPreference = 'Stop'

$init = Join-Path $PSScriptRoot 'scripts\init-db.ps1'
& $init @PSBoundParameters
$code = $LASTEXITCODE
if ($code -ne 0) {
  Write-Host "脚本以代码 $code 退出." -ForegroundColor Red
}
if (-not $NonInteractive) {
  Read-Host '按 Enter 关闭窗口'
}
exit $code

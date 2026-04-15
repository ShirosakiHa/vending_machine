#Requires -Version 5.1
# 一键建库: 执行 schema.sql (含测试数据), 可选同步 backend application.yml
#
# 交互（默认）:
#   .\scripts\init-db.ps1
# 非交互（适合自动化 / 无控制台输入）:
#   .\scripts\init-db.ps1 -NonInteractive -DbHost 127.0.0.1 -DbUser root -DbPassword '你的密码'
# 也可用环境变量: VENDING_DB_HOST, VENDING_DB_USER, VENDING_DB_PASSWORD
# mysql.exe 查找顺序: 参数 -MysqlExe → 环境变量 VENDING_MYSQL_EXE → MYSQL_HOME → 本仓库 tools\mysql\bin → 常见安装路径 → PATH(where)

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

$Root = Split-Path -Parent $PSScriptRoot
$Sql = Join-Path $Root 'backend\src\main\resources\db\schema.sql'
$Yml = Join-Path $Root 'backend\src\main\resources\application.yml'

function Find-MysqlExe {
  param(
    [string]$ProjectRoot,
    [string]$ExplicitPath
  )

  function Test-ReturnExe([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    if (Test-Path -LiteralPath $Path) { return (Resolve-Path -LiteralPath $Path).Path }
    return $null
  }

  $try = Test-ReturnExe $ExplicitPath
  if ($try) { return $try }

  if (-not [string]::IsNullOrWhiteSpace($env:VENDING_MYSQL_EXE)) {
    $v = $env:VENDING_MYSQL_EXE.Trim()
    $try = Test-ReturnExe $v
    if ($try) { return $try }
    if (-not $Quiet) {
      Write-Warning "VENDING_MYSQL_EXE 路径不存在，已忽略，继续自动查找: $v"
    }
  }

  if (-not [string]::IsNullOrWhiteSpace($env:MYSQL_HOME)) {
    $try = Test-ReturnExe (Join-Path $env:MYSQL_HOME.TrimEnd('\') 'bin\mysql.exe')
    if ($try) { return $try }
  }

  $candidates = @(
    'C:\Program Files\MySQL\MySQL Server 9.1\bin\mysql.exe',
    'C:\Program Files\MySQL\MySQL Server 9.0\bin\mysql.exe',
    'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe',
    'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe',
    'C:\Program Files\MySQL\MySQL Server 5.7\bin\mysql.exe',
    "${env:ProgramFiles(x86)}\MySQL\MySQL Server 8.0\bin\mysql.exe",
    'C:\xampp\mysql\bin\mysql.exe'
  )
  foreach ($p in $candidates) {
    $try = Test-ReturnExe $p
    if ($try) { return $try }
  }

  $wampMysql = 'C:\wamp64\bin\mysql'
  if (Test-Path -LiteralPath $wampMysql) {
    foreach ($d in Get-ChildItem -LiteralPath $wampMysql -Directory -ErrorAction SilentlyContinue) {
      $try = Test-ReturnExe (Join-Path $d.FullName 'bin\mysql.exe')
      if ($try) { return $try }
    }
  }

  $laragon = 'C:\laragon\bin\mysql'
  if (Test-Path -LiteralPath $laragon) {
    $dirs = Get-ChildItem -LiteralPath $laragon -Directory -ErrorAction SilentlyContinue
    foreach ($d in $dirs) {
      $try = Test-ReturnExe (Join-Path $d.FullName 'bin\mysql.exe')
      if ($try) { return $try }
    }
  }

  $pfMysql = Join-Path ${env:ProgramFiles} 'MySQL'
  if (Test-Path -LiteralPath $pfMysql) {
    foreach ($d in Get-ChildItem -LiteralPath $pfMysql -Directory -ErrorAction SilentlyContinue) {
      $try = Test-ReturnExe (Join-Path $d.FullName 'bin\mysql.exe')
      if ($try) { return $try }
    }
  }

  $c = Get-Command mysql.exe -ErrorAction SilentlyContinue
  if ($c -and $c.Source) { return $c.Source }

  $whereOut = & where.exe mysql 2>$null
  if ($LASTEXITCODE -eq 0 -and $whereOut) {
    $first = ($whereOut | Select-Object -First 1).ToString().Trim()
    $try = Test-ReturnExe $first
    if ($try) { return $try }
  }

  if (-not [string]::IsNullOrWhiteSpace($ProjectRoot)) {
    $try = Test-ReturnExe (Join-Path $ProjectRoot 'tools\mysql\bin\mysql.exe')
    if ($try) { return $try }
  }

  return $null
}

function Escape-YamlDoubleQuoted([string] $s) {
  if ($null -eq $s) { return '""' }
  return '"' + (($s -replace '\\', '\\') -replace '"', '\"') + '"'
}

<#
  通过 cmd 重定向 stdin 执行 SQL 文件，避免 PowerShell 管道导致 mysql 退出码丢失。
  返回进程退出码（0 表示成功）。
#>
function Invoke-MysqlImportFile {
  param(
    [Parameter(Mandatory = $true)][string]$MysqlExe,
    [Parameter(Mandatory = $true)][string[]]$MysqlArgs,
    [Parameter(Mandatory = $true)][string]$SqlPath
  )
  if (-not (Test-Path -LiteralPath $SqlPath)) {
    throw "SQL 文件不存在: $SqlPath"
  }
  $fullSql = (Resolve-Path -LiteralPath $SqlPath).Path
  $exeQ = '"' + ($MysqlExe.TrimEnd() -replace '"', '""') + '"'
  $argParts = New-Object System.Collections.Generic.List[string]
  foreach ($a in $MysqlArgs) {
    if ($null -eq $a) { continue }
    if ($a -match '\s|"') {
      $argParts.Add('"' + ($a -replace '"', '""') + '"')
    } else {
      $argParts.Add($a)
    }
  }
  $argParts.Add('--default-character-set=utf8mb4')
  $argsEncoded = ($argParts -join ' ')
  $sqlQ = '"' + ($fullSql -replace '"', '""') + '"'
  $inner = "$exeQ $argsEncoded < $sqlQ"
  cmd /c $inner
  return $LASTEXITCODE
}

function Invoke-MysqlExec {
  param(
    [Parameter(Mandatory = $true)][string]$MysqlExe,
    [Parameter(Mandatory = $true)][string[]]$MysqlArgs,
    [Parameter(Mandatory = $true)][string]$SqlOneLine
  )
  $all = $MysqlArgs + @('--default-character-set=utf8mb4', '-e', $SqlOneLine)
  & $MysqlExe @all
  return $LASTEXITCODE
}

if (-not $Quiet) {
  Write-Host ''
  Write-Host '========== 一键初始化数据库 (vending_db) ==========' -ForegroundColor Cyan
  Write-Host "将执行 SQL 文件: $Sql" -ForegroundColor Gray
}

if (-not (Test-Path -LiteralPath $Sql)) {
  Write-Host "未找到 schema.sql: $Sql" -ForegroundColor Red
  exit 1
}

$mysql = Find-MysqlExe -ProjectRoot $Root -ExplicitPath $MysqlExe
if (-not $mysql) {
  Write-Host ''
  Write-Host '未找到 mysql.exe（命令行客户端）。请任选其一：' -ForegroundColor Red
  Write-Host '  1) 安装 MySQL Server 或「MySQL Shell / 客户端」，安装时勾选或记下 bin 路径；' -ForegroundColor Yellow
  Write-Host '  2) 将 mysql.exe 所在目录加入系统 PATH 后重开终端；' -ForegroundColor Yellow
  Write-Host '  3) 设置环境变量 VENDING_MYSQL_EXE 为 mysql.exe 的完整路径（推荐）；' -ForegroundColor Yellow
  Write-Host '  4) 运行: .\scripts\init-db.ps1 -MysqlExe "C:\...\mysql.exe" ...' -ForegroundColor Yellow
  Write-Host ''
  Write-Host '若已安装 XAMPP/Laragon，脚本会尝试自动发现；仍失败请用方式 3。' -ForegroundColor Gray
  exit 1
}
if (-not $Quiet) {
  Write-Host "使用客户端: $mysql" -ForegroundColor Green
}

if ($NonInteractive) {
  if ([string]::IsNullOrWhiteSpace($DbHost)) { $DbHost = $env:VENDING_DB_HOST }
  if ([string]::IsNullOrWhiteSpace($DbUser)) { $DbUser = $env:VENDING_DB_USER }
  if ($null -eq $DbPassword) { $DbPassword = $env:VENDING_DB_PASSWORD }

  if ([string]::IsNullOrWhiteSpace($DbHost)) { $DbHost = '127.0.0.1' }
  if ([string]::IsNullOrWhiteSpace($DbUser)) { $DbUser = 'root' }
  if ($null -eq $DbPassword) { $DbPassword = '' }
} else {
  $DbHost = Read-Host 'MySQL 主机 [默认 127.0.0.1]'
  if ([string]::IsNullOrWhiteSpace($DbHost)) { $DbHost = '127.0.0.1' }

  $DbUser = Read-Host 'MySQL 用户名 [默认 root]'
  if ([string]::IsNullOrWhiteSpace($DbUser)) { $DbUser = 'root' }

  Write-Host 'MySQL 密码 (输入不回显, 直接回车表示空密码):' -ForegroundColor Yellow
  $sec = Read-Host -AsSecureString
  $BSTR = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try { $DbPassword = [Runtime.InteropServices.Marshal]::PtrToStringAuto($BSTR) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($BSTR) }
  if ($null -eq $DbPassword) { $DbPassword = '' }
}

$baseArgs = @("-h$DbHost", "-u$DbUser")
if ($DbPassword -ne '') {
  $baseArgs += "-p$DbPassword"
}

if (-not $Quiet) {
  Write-Host '正在测试连接...' -ForegroundColor Cyan
}
$testExit = Invoke-MysqlExec -MysqlExe $mysql -MysqlArgs $baseArgs -SqlOneLine 'SELECT 1 AS ok;'
if ($testExit -ne 0) {
  Write-Host '连接失败: 请检查主机/用户名/密码及 MySQL 是否已启动 (3306).' -ForegroundColor Red
  exit 1
}
if (-not $Quiet) {
  Write-Host '连接成功.' -ForegroundColor Green
}

if (-not $Quiet) {
  Write-Host '正在导入 schema.sql (建表 + 测试数据)...' -ForegroundColor Cyan
}
$importExit = Invoke-MysqlImportFile -MysqlExe $mysql -MysqlArgs $baseArgs -SqlPath $Sql
if ($importExit -ne 0) {
  Write-Host "导入失败 (退出码 $importExit), 请查看上方 mysql 报错." -ForegroundColor Red
  exit 1
}

if (-not $Quiet) {
  Write-Host '正在验证数据...' -ForegroundColor Cyan
}
$q = 'SELECT COUNT(*) AS product_cnt FROM vending_db.product; SELECT COUNT(*) AS wallet_cnt FROM vending_db.wallet;'
$verifyExit = Invoke-MysqlExec -MysqlExe $mysql -MysqlArgs $baseArgs -SqlOneLine $q
if ($verifyExit -ne 0) {
  Write-Host '验证查询失败.' -ForegroundColor Red
  exit 1
}

if (-not $Quiet) {
  Write-Host ''
  Write-Host '验证通过: 若 product_cnt>=8 且 wallet_cnt>=2 即正常.' -ForegroundColor Green
}

if ($SkipYml) {
  Write-Host ''
  Write-Host '========== 数据库初始化完成 (已跳过 application.yml) ==========' -ForegroundColor Green
  exit 0
}

$doYml = $false
if ($NonInteractive) {
  $doYml = $true
} else {
  $sync = Read-Host '是否将上述账号写入 backend\application.yml 供 Spring Boot 使用? [Y/n]'
  if ([string]::IsNullOrWhiteSpace($sync) -or $sync -match '^[Yy]') {
    $doYml = $true
  }
}

if ($doYml) {
  if (-not (Test-Path -LiteralPath $Yml)) {
    Write-Host "未找到 $Yml, 跳过写入." -ForegroundColor Yellow
  } else {
    $ymlText = [IO.File]::ReadAllText($Yml, [Text.UTF8Encoding]::new($false))
    $jdbc = "jdbc:mysql://${DbHost}:3306/vending_db?useUnicode=true&characterEncoding=utf-8&serverTimezone=Asia/Shanghai&useSSL=false"
    $ymlText = [regex]::Replace($ymlText, '(?m)^(\s*url:\s*).*$', "`$1$jdbc")
    $ymlText = [regex]::Replace($ymlText, '(?m)^(\s*username:\s*).*$', "`$1$DbUser")
    $pwYaml = Escape-YamlDoubleQuoted $DbPassword
    $ymlText = [regex]::Replace($ymlText, '(?m)^(\s*password:\s*).*$', "`$1$pwYaml")
    [IO.File]::WriteAllText($Yml, $ymlText, [Text.UTF8Encoding]::new($false))
    Write-Host '已更新 application.yml 中的 datasource 与密码格式.' -ForegroundColor Green
  }
}

Write-Host ''
Write-Host '========== 数据库初始化完成 ==========' -ForegroundColor Green
exit 0

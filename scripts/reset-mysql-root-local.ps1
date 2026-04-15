# 本机一键：skip-grant 将便携 MySQL root 设为 root（localhost + 127.0.0.1）。依赖 scripts\lib-auto-services.ps1
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot
# lib-auto-services 需要全局 VendingProjectRoot
$global:VendingProjectRoot = $Root
. (Join-Path $PSScriptRoot 'lib-auto-services.ps1')

$mysqld = Join-Path $Root 'tools\mysql\bin\mysqld.exe'
$mysql  = Join-Path $Root 'tools\mysql\bin\mysql.exe'
$ini    = Join-Path $Root 'tools\mysql\my.ini'
$def    = '--defaults-file=' + $ini
$bin    = Split-Path $mysqld

if (-not (Test-Path $mysqld)) { throw "未找到便携 mysqld: $mysqld" }

Write-Host '[1/6] 结束本仓库便携 mysqld（含 port:0 残留）并检查 3306...'
Svc-StopPortableMysqldByPath $mysqld
Start-Sleep -Seconds 2
if (Svc-TestTcp -Port 3306) {
  if (Svc-IsForeignMysqlOn3306) {
    Write-Host 'ERROR: 3306 已被其它 MySQL 占用（非本仓库 tools\mysql）。请先关闭 XAMPP / 系统 MySQL 等再运行本脚本。' -ForegroundColor Red
  } else {
    Write-Host 'ERROR: 3306 仍被占用。请稍候再试，或在任务管理器结束仍监听 3306 的 mysqld。' -ForegroundColor Red
  }
  exit 1
}

Write-Host '[2/6] 解锁数据目录...'
Svc-PortableMysqlUnlockDataDir (Svc-PortableMysqlDataDir)

Write-Host '[3/6] 启动 mysqld --skip-grant-tables...'
# skip-grant 在 Windows 上可能只开命名管道（日志 port:0），下面用 PIPE 探测就绪
$sg = Start-Process -FilePath $mysqld `
  -ArgumentList @([string]$def, [string]'--skip-grant-tables', [string]'--port=3306', [string]'--bind-address=127.0.0.1') `
  -WorkingDirectory $bin -PassThru -WindowStyle Hidden
if (-not $sg) { throw '无法启动 mysqld' }

Write-Host '[4/6] 等待 MySQL 就绪（TCP 3306 或命名管道）...'
Start-Sleep -Seconds 6
$deadline = (Get-Date).AddSeconds(90)
$ready = $false
while ((Get-Date) -lt $deadline) {
  if (Svc-TestTcp -Port 3306) { $ready = $true; break }
  $pipeProbe = Svc-WithMysqlPwd -Password '' -Block {
    # 与 lib 中 Svc-TestMysqlAuth 一致：--execute 与 SQL 分两参数；-u 与 root 也分开，避免 Windows 解析歧义
    Svc-MysqlRun $mysql @($def, '--protocol=PIPE', '-u', 'root', '--execute', 'SELECT 1')
  }
  if ($pipeProbe -eq 0) { $ready = $true; break }
  Start-Sleep -Milliseconds 450
}

if (-not $ready) {
  Write-Host 'ERROR: 无法在 TCP 或命名管道上联上 skip-grant 实例。mysql-server.err.log 末尾:'
  $elog = Join-Path $Root 'logs\mysql-server.err.log'
  if (Test-Path $elog) { Get-Content $elog -Tail 30 }
  Stop-Process -Id $sg.Id -Force -ErrorAction SilentlyContinue
  exit 1
}

$sqlBatches = @(
  'FLUSH PRIVILEGES;',
  "ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY 'root';",
  "CREATE USER IF NOT EXISTS 'root'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY 'root';",
  "GRANT ALL PRIVILEGES ON *.* TO 'root'@'127.0.0.1' WITH GRANT OPTION;",
  'FLUSH PRIVILEGES;'
)
$sqlOne = ($sqlBatches -join ' ').Trim()
$tryLists = @(
  @($def, '--protocol=PIPE', '-u', 'root', '--default-character-set=utf8mb4'),
  @($def, '--get-server-public-key', '--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', 'root', '--default-character-set=utf8mb4'),
  @('--get-server-public-key', '--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', 'root', '--default-character-set=utf8mb4'),
  @('--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', 'root', '--default-character-set=utf8mb4')
)

Write-Host '[5/6] 执行改密 SQL（密码设为 root，单次会话）...'
$exitBad = Svc-WithMysqlPwd -Password '' -Block {
  foreach ($tlt in $tryLists) {
    $c = Svc-MysqlRun $mysql (@($tlt) + @('--execute', $sqlOne))
    if ($c -eq 0) { return 0 }
  }
  return 1
}
if ($exitBad -ne 0) {
  Write-Host "改密失败 (exit $exitBad)。见 logs\mysql-cli-last-err.log"
  if (Test-Path (Join-Path $Root 'logs\mysql-cli-last-err.log')) {
    Get-Content (Join-Path $Root 'logs\mysql-cli-last-err.log')
  }
}

Write-Host '[6/6] 结束 skip-grant、释放 3306...'
Stop-Process -Id $sg.Id -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
Svc-StopPortableMysqldByPath $mysqld
$tRelease = (Get-Date).AddSeconds(40)
while ((Get-Date) -lt $tRelease -and (Svc-TestTcp -Port 3306)) {
  Start-Sleep -Milliseconds 500
}

if ($exitBad -ne 0) {
  Write-Host "结束: 有错误 (exit $exitBad)"
  exit $exitBad
}
Write-Host '完成: root 密码已设为 root。请确认 config\mysql.local.env 中 MYSQL_PASSWORD=root，再运行 start-all.bat'

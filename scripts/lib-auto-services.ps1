$ErrorActionPreference = 'Stop'
# 自动发现/启动 MySQL、EMQX；静默初始化库。前提: $global:VendingProjectRoot 已由 start-all 设置。

if (-not $global:VendingProjectRoot) { throw '内部错误: 未设置 VendingProjectRoot' }
$Root = $global:VendingProjectRoot
$CfgDir = Join-Path $Root 'config'
$CfgEnv = Join-Path $CfgDir 'mysql.local.env'
$SqlFile = Join-Path $Root 'backend\src\main\resources\db\schema.sql'
$YmlFile = Join-Path $Root 'backend\src\main\resources\application.yml'
$LogDir = Join-Path $Root 'logs'

function Svc-Step($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" -ForegroundColor Cyan }
function Svc-Ok($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" -ForegroundColor Green }
function Svc-Err($m) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $m" -ForegroundColor Red }

function Svc-TestTcp {
  param([int] $Port, [string] $TcpHost = '127.0.0.1')
  try {
    $c = New-Object System.Net.Sockets.TcpClient
    $iar = $c.BeginConnect($TcpHost, $Port, $null, $null)
    if (-not $iar.AsyncWaitHandle.WaitOne(2500, $false)) { $c.Close(); return $false }
    $c.EndConnect($iar)
    $c.Close()
    return $true
  } catch { return $false }
}

function Svc-WaitPort {
  param(
    [int] $Port,
    [string] $Label,
    [int] $Sec = 120,
    [string] $TailFromLog = $null
  )
  Svc-Step "等待 $Label 端口 $Port (最长 ${Sec}s)..."
  $t0 = (Get-Date).AddSeconds($Sec)
  while ((Get-Date) -lt $t0) {
    if (Svc-TestTcp -Port $Port) {
      Svc-Ok "$Label 已监听 $Port."
      return
    }
    Start-Sleep 1
  }
  $hint = "超时: $Label 端口 $Port 未就绪. 详见: $LogDir"
  if ($TailFromLog -and (Test-Path $TailFromLog)) {
    $tail = @(Get-Content -LiteralPath $TailFromLog -Tail 22 -ErrorAction SilentlyContinue)
    if ($tail.Count -gt 0) { $hint += "`n--- 日志末尾 ---`n" + ($tail -join "`n") }
  }
  throw $hint
}

# InnoDB 报 ibdata1 must be writable：常见原因是 *只读属性*（attrib 用 *.* 会漏掉无扩展名的 ibdata1）或 ACL。
function Svc-PortableMysqlUnlockDataDir([string] $dataDir) {
  if (-not $dataDir) { return }
  $dd = $dataDir.TrimEnd('\')
  if (-not (Test-Path $dd)) {
    New-Item -ItemType Directory -Force -Path $dd | Out-Null
  }
  Get-ChildItem -LiteralPath $dd -Filter '*.pid' -File -ErrorAction SilentlyContinue | ForEach-Object {
    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
  }
  try {
    Get-ChildItem -LiteralPath $dd -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
      try {
        if ($_.Attributes -band [IO.FileAttributes]::ReadOnly) {
          $_.Attributes = $_.Attributes -band -bnot [IO.FileAttributes]::ReadOnly
        }
      } catch { }
    }
    $rootItem = Get-Item -LiteralPath $dd -Force -ErrorAction SilentlyContinue
    if ($rootItem -and ($rootItem.Attributes -band [IO.FileAttributes]::ReadOnly)) {
      $rootItem.Attributes = $rootItem.Attributes -band -bnot [IO.FileAttributes]::ReadOnly
    }
  } catch { }
  try {
    # 不用 *.*（会漏 ibdata1）；对整个数据目录树去只读
    Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', 'attrib -R "' + $dd + '" /S /D') `
      -Wait -NoNewWindow -WindowStyle Hidden | Out-Null
  } catch { }
  try {
    if (Test-Path $dd) {
      $u = [Security.Principal.WindowsIdentity]::GetCurrent().Name
      Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', "icacls `"$dd`" /grant `"${u}:(OI)(CI)F`" /T /C /Q") `
        -Wait -NoNewWindow -WindowStyle Hidden | Out-Null
    }
  } catch { }
}

function Svc-EnsureLogDir { New-Item -ItemType Directory -Force -Path $LogDir | Out-Null }

function Svc-PortableMysqlDataDir {
  # 数据独立于 tools\mysql，避免 tools 子目录被标记只读/权限异常导致 ibdata1 must be writable
  return [IO.Path]::GetFullPath((Join-Path $Root 'mysql-data'))
}

function Svc-ReadMysqlEnv {
  # 默认 localhost: 与 initialize-insecure 创建的 'root'@'localhost' 一致 (不要用 127.0.0.1 作 CLI 主机, 否则会匹配 'root'@'127.0.0.1' 导致 1045)
  $h = @{ HOST = 'localhost'; USER = 'root'; PASS = 'root'; MANUAL = $false }
  if (-not (Test-Path $CfgEnv)) { return $h }
  Get-Content -LiteralPath $CfgEnv -Encoding UTF8 | ForEach-Object {
    $line = $_.Trim()
    if ($line -match '^\s*#' -or -not $line) { return }
    if ($line -match '^\s*MYSQL_HOST\s*=\s*(.+)$') { $h.HOST = $matches[1].Trim() }
    if ($line -match '^\s*MYSQL_USER\s*=\s*(.+)$') { $h.USER = $matches[1].Trim() }
    if ($line -match '^\s*MYSQL_PASSWORD\s*=\s*(.*)$') { $h.PASS = $matches[1].Trim() }
    if ($line -match '^\s*MYSQL_MANUAL_SETUP\s*=\s*(.+)$') {
      $v = $matches[1].Trim().ToLowerInvariant()
      $h.MANUAL = ($v -eq '1' -or $v -eq 'true' -or $v -eq 'yes')
    }
  }
  return $h
}

function Svc-MysqlCliHost([string] $mysqlHost) {
  if ([string]::IsNullOrWhiteSpace($mysqlHost)) { return 'localhost' }
  if ($mysqlHost -eq '127.0.0.1' -or $mysqlHost -eq '::1') { return 'localhost' }
  return $mysqlHost
}

# mysql 向 stderr 写 ERROR 时，在 $ErrorActionPreference=Stop 下用 & 调用可能被当成终止错误。改为 Start-Process 重定向。
function Svc-EscapeCmdMysqlArg([string] $Arg) {
  if ($null -eq $Arg) { return '' }
  $x = [string]$Arg
  if ($x.Length -eq 0) { return '""' }
  if ($x -match '[\s"&|<>^]') { return '"' + ($x -replace '"', '""') + '"' }
  return $x
}

function Svc-MysqlRun {
  param(
    [Parameter(Mandatory)] [string] $MysqlExe,
    [string[]] $ArgumentList = @()
  )
  if (-not (Test-Path $MysqlExe)) { return 99 }
  Svc-EnsureLogDir
  $so = Join-Path $LogDir 'mysql-cli-last-out.log'
  $se = Join-Path $LogDir 'mysql-cli-last-err.log'
  Remove-Item $so, $se -ErrorAction SilentlyContinue
  $bin = Split-Path $MysqlExe
  $mx = [IO.Path]::GetFullPath($MysqlExe)
  $parts = @($ArgumentList | ForEach-Object { Svc-EscapeCmdMysqlArg $_ })
  $joined = $parts -join ' '
  # Start-Process 对 mysql 多参数不稳定；& 直调时 2> 仍会在 PS5 混入 ErrorRecord。用 cmd 重定向最稳
  $cmd = "cd /d `"$bin`" && `"$mx`" $joined 1>`"$so`" 2>`"$se`""
  cmd /c $cmd | Out-Null
  $c = $LASTEXITCODE
  if ($null -eq $c) { $c = 0 }
  return [int]$c
}

function Svc-MysqlRunCapture {
  param(
    [Parameter(Mandatory)] [string] $MysqlExe,
    [string[]] $ArgumentList = @()
  )
  if (-not (Test-Path $MysqlExe)) { return @{ Exit = 99; Out = '' } }
  Svc-EnsureLogDir
  $so = Join-Path $LogDir 'mysql-cli-capture-out.log'
  $se = Join-Path $LogDir 'mysql-cli-capture-err.log'
  Remove-Item $so, $se -ErrorAction SilentlyContinue
  $bin = Split-Path $MysqlExe
  $mx = [IO.Path]::GetFullPath($MysqlExe)
  $parts = @($ArgumentList | ForEach-Object { Svc-EscapeCmdMysqlArg $_ })
  $joined = $parts -join ' '
  $cmd = "cd /d `"$bin`" && `"$mx`" $joined 1>`"$so`" 2>`"$se`""
  cmd /c $cmd | Out-Null
  $c = $LASTEXITCODE
  if ($null -eq $c) { $c = 0 }
  $text = ''
  if (Test-Path $so) {
    $raw = Get-Content -LiteralPath $so -Raw -ErrorAction SilentlyContinue
    if ($raw) { $text = $raw.Trim() }
  }
  return @{ Exit = [int]$c; Out = $text }
}

# root 引导等短 SQL：每条单独 `--execute`，避免 Windows 下单个参数含多行/分号被错误处理。
function Svc-MysqlExecStatements {
  param(
    [Parameter(Mandatory)] [string] $MysqlExe,
    [string[]] $ArgumentList = @(),
    [Parameter(Mandatory)] [string[]] $Statements
  )
  foreach ($t in $Statements) {
    if ($null -eq $t) { continue }
    $line = $t.Trim()
    if ([string]::IsNullOrEmpty($line)) { continue }
    $code = Svc-MysqlRun $MysqlExe (@($ArgumentList) + @('--execute', $line))
    if ($code -ne 0) { return $code }
  }
  return 0
}

# 大文件 .sql：用 Start-Process 的 RedirectStandardInput（系统从文件读 stdin），等价于 mysql < file。
function Svc-MysqlRunStdin {
  param(
    [Parameter(Mandatory)] [string] $MysqlExe,
    [string[]] $ArgumentList = @(),
    [Parameter(Mandatory)] [string] $SqlPath
  )
  if (-not (Test-Path $MysqlExe) -or -not (Test-Path $SqlPath)) { return 99 }
  Svc-EnsureLogDir
  $so = Join-Path $LogDir 'mysql-cli-last-out.log'
  $se = Join-Path $LogDir 'mysql-cli-last-err.log'
  Remove-Item $so, $se -ErrorAction SilentlyContinue
  $bin = Split-Path $MysqlExe
  $sqlFull = [IO.Path]::GetFullPath($SqlPath)
  $sp = @{
    FilePath               = $MysqlExe
    WorkingDirectory       = $bin
    Wait                   = $true
    PassThru               = $true
    NoNewWindow            = $true
    RedirectStandardInput  = $sqlFull
    RedirectStandardOutput = $so
    RedirectStandardError  = $se
  }
  if ($ArgumentList -and @($ArgumentList).Count -gt 0) { $sp['ArgumentList'] = $ArgumentList }
  $p = Start-Process @sp
  return [int]$p.ExitCode
}

function Svc-GetProcessImagePath([int] $ProcessId) {
  if ($ProcessId -le 0) { return $null }
  try {
    $w = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    if ($w -and $w.ExecutablePath) { return [IO.Path]::GetFullPath($w.ExecutablePath) }
  } catch { }
  try {
    $gp = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if ($gp -and $gp.Path) { return [IO.Path]::GetFullPath($gp.Path) }
  } catch { }
  return $null
}

function Svc-PortableMysqlLoginArgLists([string] $mysqlExe, [string] $user, [string] $hostAlias) {
  # caching_sha2 无 SSL 时易 2061；优先配合服务端改为 native_password，TCP 仍加 --get-server-public-key 兜底
  $pub = '--get-server-public-key'
  $tries = New-Object System.Collections.ArrayList
  if ((Svc-IsPortableMysqlClient $mysqlExe)) {
    $ini = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\my.ini'))
    if (Test-Path $ini) {
      $def = '--defaults-file=' + $ini
      [void]$tries.Add(@($def, $pub, '--protocol=PIPE', "-u$user"))
      [void]$tries.Add(@($def, $pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user"))
    }
  }
  [void]$tries.Add(@($pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user"))
  [void]$tries.Add(@($pub, "-h$hostAlias", "-u$user"))
  return $tries.ToArray()
}

function Svc-TestMysqlAuth([hashtable] $Db) {
  $mysql = Svc-FindMysqlClient
  if (-not $mysql) { return $false }
  $user = if ([string]::IsNullOrWhiteSpace($Db.USER)) { 'root' } else { $Db.USER }
  $hAlias = Svc-MysqlCliHost $Db.HOST
  foreach ($pre in (Svc-PortableMysqlLoginArgLists $mysql $user $hAlias)) {
    # 勿用 --execute=SELECT 1 单参数: Windows 上易被拆成库名 positional '1' (1049).
    $cmdLine = @($pre) + @('--execute', 'SELECT 1')
    $code = Svc-WithMysqlPwd -Password $Db.PASS -Block { Svc-MysqlRun $mysql $cmdLine }
    if ($code -eq 0) { return $true }
  }
  return $false
}

function Svc-PortableMysqlOwnsPort3306 {
  $portableExe = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysqld.exe'))
  if (-not (Test-Path $portableExe)) { return $false }
  if (-not (Svc-TestTcp -Port 3306)) { return $false }
  # 优先：本仓库 mysqld 的 PID 是否正监听 3306（比“猜 3306 的 OwningProcess”更可靠）
  try {
    foreach ($gp in @(Get-Process -Name 'mysqld' -ErrorAction SilentlyContinue)) {
      $pth = Svc-GetProcessImagePath $gp.Id
      if (-not $pth -or -not $pth.Equals($portableExe, [StringComparison]::OrdinalIgnoreCase)) { continue }
      $listen = @(Get-NetTCPConnection -OwningProcess $gp.Id -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue)
      if ($listen.Count -gt 0) { return $true }
    }
  } catch { }
  # Path 常为空时：用命令行是否为本仓库 mysqld.exe + 是否 Listen 3306
  try {
    $exePat = '(?i)' + [regex]::Escape($portableExe).Replace('\\', '[\\/]')
    foreach ($w in @(Get-CimInstance Win32_Process -Filter "Name = 'mysqld.exe'" -ErrorAction SilentlyContinue)) {
      if (-not $w.CommandLine -or $w.CommandLine -notmatch $exePat) { continue }
      $pidN = [int]$w.ProcessId
      $listen = @(Get-NetTCPConnection -OwningProcess $pidN -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue)
      if ($listen.Count -gt 0) { return $true }
    }
  } catch { }
  $conns = @(Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue)
  foreach ($c in $conns) {
    $opid = $c.OwningProcess
    if (-not $opid -or $opid -le 0) { continue }
    $exe = Svc-GetProcessImagePath $opid
    if ($exe -and $exe.Equals($portableExe, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    try {
      $w = Get-CimInstance Win32_Process -Filter "ProcessId=$opid" -ErrorAction SilentlyContinue
      if ($w -and $w.Name -match '(?i)mysqld' -and $w.CommandLine -match '(?i)[\\/]tools[\\/]mysql[\\/]bin[\\/]mysqld\.exe') {
        return $true
      }
    } catch { }
  }
  return $false
}

function Svc-IsForeignMysqlOn3306 {
  $portableExe = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysqld.exe'))
  if (-not (Svc-TestTcp -Port 3306)) { return $false }
  if (Svc-PortableMysqlOwnsPort3306) { return $false }
  $conns = @(Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue)
  foreach ($c in $conns) {
    $opid = $c.OwningProcess
    if (-not $opid -or $opid -le 0) { continue }
    $exe = Svc-GetProcessImagePath $opid
    if (-not $exe) { return $false }
    if (-not $exe.Equals($portableExe, [StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  return $false
}

function Svc-StopPortableMysqldByPath([string] $mysqldPath) {
  $mysqld = [IO.Path]::GetFullPath($mysqldPath)
  $stoppedAny = $false
  foreach ($c in @(Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue)) {
    $opid = $c.OwningProcess
    if (-not $opid -or $opid -le 0) { continue }
    $exe = Svc-GetProcessImagePath $opid
    if ($exe -and $exe.Equals($mysqld, [StringComparison]::OrdinalIgnoreCase)) {
      Stop-Process -Id $opid -Force -ErrorAction SilentlyContinue
      $stoppedAny = $true
    }
  }
  # 必做：按镜像路径结束所有便携 mysqld。仅按端口杀会漏掉「port:0 / 未 Listen」的残留进程，易导致二次启动占不到 3306、skip-grant 连错实例
  foreach ($gp in @(Get-Process -Name 'mysqld' -ErrorAction SilentlyContinue)) {
    $pth = Svc-GetProcessImagePath $gp.Id
    if ($pth -and $pth.Equals($mysqld, [StringComparison]::OrdinalIgnoreCase)) {
      Stop-Process -Id $gp.Id -Force -ErrorAction SilentlyContinue
      $stoppedAny = $true
    }
  }
  $binDir = Split-Path $mysqld
  $ourIni = [IO.Path]::GetFullPath((Join-Path (Split-Path $binDir) 'my.ini'))
  foreach ($w in @(Get-CimInstance Win32_Process -Filter "Name = 'mysqld.exe'" -ErrorAction SilentlyContinue)) {
    if (-not $w.CommandLine) { continue }
    $m = [regex]::Match($w.CommandLine, '(?i)--defaults-file\s*=\s*("([^"]+)"|(\S+))')
    if (-not $m.Success) { continue }
    $dfRaw = $m.Groups[2].Value
    if ([string]::IsNullOrWhiteSpace($dfRaw)) { $dfRaw = $m.Groups[3].Value }
    try {
      $df = [IO.Path]::GetFullPath($dfRaw.Trim('"'))
      if ($df.Equals($ourIni, [StringComparison]::OrdinalIgnoreCase)) {
        Stop-Process -Id $w.ProcessId -Force -ErrorAction SilentlyContinue
        $stoppedAny = $true
      }
    } catch { }
  }
  if ($stoppedAny) { Start-Sleep -Seconds 4 }
}

function Svc-PortableMysqlSkipGrantBootstrap([string] $mysqldPath, [string] $mysqlExe, [string] $iniPath, [string] $ue, [string] $pe) {
  $mysqld = [IO.Path]::GetFullPath($mysqldPath)
  $bin = Split-Path $mysqld
  Svc-EnsureLogDir
  $bootPath = Join-Path $LogDir 'mysql-skip-grant-bootstrap.sql'
  $sql = @"
FLUSH PRIVILEGES;
ALTER USER '$ue'@'localhost' IDENTIFIED WITH mysql_native_password BY '$pe';
CREATE USER IF NOT EXISTS '$ue'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY '$pe';
GRANT ALL PRIVILEGES ON *.* TO '$ue'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
"@
  [IO.File]::WriteAllText($bootPath, $sql.Trim(), [Text.UTF8Encoding]::new($false))
  Svc-StopPortableMysqldByPath $mysqld
  if (Svc-TestTcp -Port 3306) { return 1 }
  $dataDirSg = Svc-PortableMysqlDataDir
  Svc-PortableMysqlUnlockDataDir $dataDirSg
  $defArg = '--defaults-file=' + $iniPath
  $sg = Start-Process -FilePath $mysqld -ArgumentList @($defArg, '--skip-grant-tables') -WorkingDirectory $bin -PassThru -WindowStyle Hidden
  Start-Sleep -Seconds 6
  $deadline = (Get-Date).AddSeconds(90)
  $ready = $false
  while ((Get-Date) -lt $deadline) {
    if (Svc-TestTcp -Port 3306) { $ready = $true; break }
    $probe = Svc-WithMysqlPwd -Password '' -Block {
      Svc-MysqlRun $mysqlExe @('--defaults-file=' + $iniPath, '--protocol=PIPE', '-u', $ue, '--execute', 'SELECT 1')
    }
    if ($probe -eq 0) { $ready = $true; break }
    Start-Sleep -Milliseconds 450
  }
  if (-not $ready) {
    Stop-Process -Id $sg.Id -Force -ErrorAction SilentlyContinue
    return 1
  }
  # 分多次 mysql --execute 时，首条 FLUSH 会结束 skip-grant，后续 ALTER 会 1045；必须同一会话一次跑完
  $sqlOne = ([IO.File]::ReadAllText($bootPath) -replace "`r`n|`r|`n", ' ').Trim()
  $tryLists = @(
    @('--defaults-file=' + $iniPath, '--protocol=PIPE', '-u', $ue, '--default-character-set=utf8mb4'),
    @('--defaults-file=' + $iniPath, '--get-server-public-key', '--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', $ue, '--default-character-set=utf8mb4'),
    @('--get-server-public-key', '--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', $ue, '--default-character-set=utf8mb4'),
    @('--protocol=TCP', '-h127.0.0.1', '-P3306', '-u', $ue, '--default-character-set=utf8mb4')
  )
  $ok = Svc-WithMysqlPwd -Password '' -Block {
    foreach ($tlt in $tryLists) {
      $c = Svc-MysqlRun $mysqlExe (@($tlt) + @('--execute', $sqlOne))
      if ($c -eq 0) { return 0 }
    }
    return 1
  }
  Stop-Process -Id $sg.Id -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  # 若不再次杀干净，上一实例仍占 3306 会导致下一次 mysqld 只能启动成 port:0，客户端/归属判断全乱
  Svc-StopPortableMysqldByPath $mysqld
  $tRelease = (Get-Date).AddSeconds(40)
  while ((Get-Date) -lt $tRelease -and (Svc-TestTcp -Port 3306)) {
    Start-Sleep -Milliseconds 500
  }
  if (Svc-TestTcp -Port 3306) {
    Svc-Step 'skip-grant 结束后面向 3306 的连接仍成功，说明端口未完全释放或非便携实例占用。请结束占用进程后重试。'
    return 1
  }
  Svc-PortableMysqlUnlockDataDir $dataDirSg
  Start-Process -FilePath $mysqld -ArgumentList @($defArg) -WorkingDirectory $bin -WindowStyle Hidden | Out-Null
  $errLogSg = Join-Path $LogDir 'mysql-server.err.log'
  Svc-WaitPort -Port 3306 -Label 'MySQL' -Sec 150 -TailFromLog $errLogSg
  return $ok
}

function Svc-RestartPortableMysqld([string] $mysqldPath) {
  $mysqld = [IO.Path]::GetFullPath($mysqldPath)
  if (-not (Test-Path $mysqld)) { throw '未找到 tools\mysql\bin\mysqld.exe.' }
  $bin = Split-Path $mysqld
  $ini = Join-Path (Split-Path $bin) 'my.ini'
  Svc-StopPortableMysqldByPath $mysqld
  if (Svc-TestTcp -Port 3306) {
    throw '重启便携 MySQL 后 3306 仍被占用, 请关闭其它 MySQL 后重试.'
  }
  $defArg = '--defaults-file=' + $ini
  Svc-PortableMysqlUnlockDataDir (Svc-PortableMysqlDataDir)
  Start-Process -FilePath $mysqld -ArgumentList @($defArg) -WorkingDirectory $bin -WindowStyle Hidden | Out-Null
  $errLog = Join-Path $LogDir 'mysql-server.err.log'
  Svc-WaitPort -Port 3306 -Label 'MySQL' -Sec 150 -TailFromLog $errLog
}

function Svc-ResetPortableMysqlDataAndRestart([hashtable] $Db) {
  $mysqld = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysqld.exe'))
  if (-not (Test-Path $mysqld)) { throw '未找到 tools\mysql\bin\mysqld.exe.' }
  $bin = Split-Path $mysqld
  $dataDir = Svc-PortableMysqlDataDir
  Svc-EnsureLogDir
  Svc-StopPortableMysqldByPath $mysqld
  if (Svc-TestTcp -Port 3306) {
    throw '无法释放 3306. 请结束其它占用该端口的 MySQL/XAMPP 或任务管理器结束 mysqld 后再双击 start-all.bat.'
  }
  if (Test-Path $dataDir) {
    Remove-Item -LiteralPath $dataDir -Recurse -Force -ErrorAction Stop
  }
  $ini = Svc-EnsurePortableMysqlLayout $mysqld
  $defArg = '--defaults-file=' + $ini
  Svc-PortableMysqlUnlockDataDir $dataDir
  Start-Process -FilePath $mysqld -ArgumentList @($defArg) -WorkingDirectory $bin -WindowStyle Hidden | Out-Null
  $errLog = Join-Path $LogDir 'mysql-server.err.log'
  Svc-WaitPort -Port 3306 -Label 'MySQL' -Sec 150 -TailFromLog $errLog
  if (-not (Svc-NormalizePortableRootPassword $mysqld $Db)) {
    throw '重置数据目录后仍无法设置 root 密码. 请查看 logs\mysql-server.err.log.'
  }
}

function Svc-WithMysqlPwd {
  param(
    [string] $Password,
    [scriptblock] $Block
  )
  $prevExists = Test-Path Env:\MYSQL_PWD
  $prevVal = $env:MYSQL_PWD
  try {
    if ([string]::IsNullOrEmpty($Password)) {
      Remove-Item Env:\MYSQL_PWD -ErrorAction SilentlyContinue
    } else {
      $env:MYSQL_PWD = $Password
    }
    $fromBlock = & $Block
    if ($null -ne $fromBlock -and $fromBlock -is [int]) { return $fromBlock }
    if ($null -ne $fromBlock -and $fromBlock -is [double]) { return [int]$fromBlock }
    return [int]$LASTEXITCODE
  } finally {
    if ($prevExists) { $env:MYSQL_PWD = $prevVal }
    else { Remove-Item Env:\MYSQL_PWD -ErrorAction SilentlyContinue }
  }
}

function Svc-EnsureMysqlConfigFile {
  New-Item -ItemType Directory -Force -Path $CfgDir | Out-Null
  if (-not (Test-Path $CfgEnv)) {
    $ex = Join-Path $CfgDir 'mysql.local.env.example'
    if (Test-Path $ex) { Copy-Item -LiteralPath $ex -Destination $CfgEnv }
    else {
      @'
MYSQL_HOST=localhost
MYSQL_USER=root
MYSQL_PASSWORD=root
'@ | Set-Content -LiteralPath $CfgEnv -Encoding utf8
    }
    Svc-Step "已生成 $CfgEnv (默认 root/root)."
  }
}

function Svc-FindMysqld {
  $found = @()
  $tryRoots = @(
    (Join-Path $Root 'tools'),
    (Join-Path $Root 'mysql'),
    ${env:ProgramFiles},
    ${env:ProgramFiles(x86)},
    'C:\mysql',
    'D:\mysql'
  )
  foreach ($tr in $tryRoots) {
    if (-not $tr -or -not (Test-Path $tr)) { continue }
    Get-ChildItem -LiteralPath $tr -Filter 'mysqld.exe' -Recurse -Depth 8 -ErrorAction SilentlyContinue | ForEach-Object { $found += $_.FullName }
  }
  foreach ($ver in @('MySQL Server 8.0', 'MySQL Server 8.4', 'MySQL Server 5.7')) {
    $p = Join-Path ${env:ProgramFiles} "MySQL\$ver\bin\mysqld.exe"
    if (Test-Path $p) { $found += $p }
    $p2 = Join-Path ${env:ProgramFiles(x86)} "MySQL\$ver\bin\mysqld.exe"
    if (Test-Path $p2) { $found += $p2 }
  }
  $w = Get-Command mysqld.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
  if ($w) { $found += $w }
  return $found | Select-Object -Unique | Select-Object -First 1
}

function Svc-FindMysqlClient {
  # 必须与服务器主版本一致: 若本机装了 5.7 客户端连 8.0 便携服会 1045/认证插件错误，故优先项目 tools\mysql\bin\mysql.exe
  $portableMysql = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysql.exe'))
  if (Test-Path $portableMysql) { return $portableMysql }
  foreach ($ver in @('MySQL Server 8.0', 'MySQL Server 8.4', 'MySQL Server 5.7')) {
    $p = Join-Path ${env:ProgramFiles} "MySQL\$ver\bin\mysql.exe"
    if (Test-Path $p) { return $p }
    $p2 = Join-Path ${env:ProgramFiles(x86)} "MySQL\$ver\bin\mysql.exe"
    if (Test-Path $p2) { return $p2 }
  }
  foreach ($tr in @((Join-Path $Root 'tools'), (Join-Path $Root 'mysql'), ${env:ProgramFiles})) {
    if (-not $tr -or -not (Test-Path $tr)) { continue }
    $h = Get-ChildItem -LiteralPath $tr -Filter 'mysql.exe' -Recurse -Depth 8 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($h) { return $h.FullName }
  }
  $c = Get-Command mysql.exe -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  return $null
}

function Svc-GuessMyIni([string] $mysqldPath) {
  $bin = Split-Path $mysqldPath
  foreach ($c in @(
      (Join-Path $bin 'my.ini'),
      (Join-Path (Split-Path $bin) 'my.ini'),
      "$env:ProgramData\MySQL\MySQL Server 8.0\my.ini",
      "$env:ProgramData\MySQL\MySQL Server 8.4\my.ini"
    )) {
    if ($c -and (Test-Path $c)) { return $c }
  }
  return $null
}

function Svc-IsPortableMysqlInProject([string] $mysqldPath) {
  if (-not $mysqldPath) { return $false }
  $full = [IO.Path]::GetFullPath($mysqldPath)
  $base = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysqld.exe'))
  return $full.Equals($base, [StringComparison]::OrdinalIgnoreCase)
}

function Svc-IsPortableMysqlClient([string] $mysqlExePath) {
  if (-not $mysqlExePath) { return $false }
  $want = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysql.exe'))
  return [IO.Path]::GetFullPath($mysqlExePath).Equals($want, [StringComparison]::OrdinalIgnoreCase)
}

function Svc-PortableMysqlIniFromMysqld([string] $mysqldPath) {
  # 勿用 $home：PowerShell 里与只读变量 $HOME 不区分大小写，赋值会报错
  $mysqlInstDir = Split-Path (Split-Path $mysqldPath)
  return [IO.Path]::GetFullPath((Join-Path $mysqlInstDir 'my.ini'))
}

function Svc-EnsurePortableMysqlLayout([string] $mysqldPath) {
  $bin = Split-Path $mysqldPath
  $mysqlHome = Split-Path $bin
  $dataDir = Svc-PortableMysqlDataDir
  $iniPath = Join-Path $mysqlHome 'my.ini'
  Svc-EnsureLogDir

  $basedirFs = $mysqlHome.Replace('\', '/')
  $datadirFs = $dataDir.Replace('\', '/')
  $logErrFs = (Join-Path $LogDir 'mysql-server.err.log').Replace('\', '/')
  # Windows 上无 named pipe 时，mysql -h localhost 仍走 TCP->127.0.0.1，仅存在 root@localhost -> 1045。启用 pipe 后可用 --protocol=PIPE 以 root@localhost 登录。
  $iniText = @"
[mysqld]
basedir=$basedirFs
datadir=$datadirFs
port=3306
bind-address=127.0.0.1
enable-named-pipe=1
default_authentication_plugin=mysql_native_password
character-set-server=utf8mb4
collation-server=utf8mb4_unicode_ci
default-storage-engine=INNODB
log-error=$logErrFs
"@
  [IO.File]::WriteAllText($iniPath, $iniText.Trim(), [Text.UTF8Encoding]::new($false))
  New-Item -ItemType Directory -Force -Path $dataDir | Out-Null

  $sysDb = Join-Path $dataDir 'mysql'
  if (-not (Test-Path $sysDb)) {
    Svc-Step '首次初始化 MySQL 数据目录 (约 30~90 秒, 请稍候)...'
    $initMerged = Join-Path $LogDir 'mysql-initialize.log'
    $initOut = Join-Path $LogDir 'mysql-initialize-stdout.log'
    $initErr = Join-Path $LogDir 'mysql-initialize-stderr.log'
    $defArg = '--defaults-file=' + $iniPath
    $p = Start-Process -FilePath $mysqldPath -ArgumentList @($defArg, '--initialize-insecure') `
      -WorkingDirectory $bin -Wait -PassThru -NoNewWindow `
      -RedirectStandardOutput $initOut -RedirectStandardError $initErr
    $merged = ''
    if (Test-Path $initOut) { $merged += (Get-Content -LiteralPath $initOut -Raw -ErrorAction SilentlyContinue) }
    if (Test-Path $initErr) { $merged += "`n" + (Get-Content -LiteralPath $initErr -Raw -ErrorAction SilentlyContinue) }
    [IO.File]::WriteAllText($initMerged, $merged, [Text.UTF8Encoding]::new($false))
    if ($p.ExitCode -ne 0) {
      $tail = if ($merged.Length -gt 1200) { $merged.Substring($merged.Length - 1200) } else { $merged }
      throw "MySQL 数据目录初始化失败 (exit $($p.ExitCode)). 汇总日志: $initMerged`n---`n$tail"
    }
  }
  return $iniPath
}

function Svc-NormalizePortableRootPassword([string] $mysqldPath, [hashtable] $Db) {
  if (-not (Svc-IsPortableMysqlInProject $mysqldPath)) { return $false }
  $mysqlExe = Join-Path (Split-Path $mysqldPath) 'mysql.exe'
  if (-not (Test-Path $mysqlExe)) { return $false }
  $want = $Db.PASS
  if ([string]::IsNullOrEmpty($want)) { $want = 'root' }
  $user = $Db.USER
  if ([string]::IsNullOrEmpty($user)) { $user = 'root' }
  $ue = $user -replace '''', ''''''
  $pe = $want -replace '''', ''''''
  $hAlias = Svc-MysqlCliHost $Db.HOST
  $iniPath = Svc-PortableMysqlIniFromMysqld $mysqldPath
  $defOpts = @()
  if (Test-Path $iniPath) { $defOpts = @('--defaults-file=' + $iniPath) }

  Svc-EnsureLogDir
  $bootPath = Join-Path $LogDir 'portable-mysql-set-root.sql'
  $sqlBody = @"
ALTER USER '$ue'@'localhost' IDENTIFIED WITH mysql_native_password BY '$pe';
CREATE USER IF NOT EXISTS '$ue'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY '$pe';
GRANT ALL PRIVILEGES ON *.* TO '$ue'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
"@
  [IO.File]::WriteAllText($bootPath, $sqlBody.Trim(), [Text.UTF8Encoding]::new($false))

  function Svc-TryPortableMysqlProbe([string] $pass) {
    $pub = '--get-server-public-key'
    $execSel = @('--execute', 'SELECT 1')
    $variants = New-Object System.Collections.ArrayList
    if ($defOpts.Count -gt 0) {
      [void]$variants.Add($defOpts + @($pub, '--protocol=PIPE', "-u$user") + $execSel)
      [void]$variants.Add($defOpts + @($pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user") + $execSel)
    }
    [void]$variants.Add(@($pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user") + $execSel)
    [void]$variants.Add(@($pub, "-h$hAlias", "-u$user") + $execSel)
    [void]$variants.Add(@($pub, "-u$user") + $execSel)
    foreach ($argSeq in $variants) {
      $line = @($argSeq)
      $code = Svc-WithMysqlPwd -Password $pass -Block { Svc-MysqlRun $mysqlExe $line }
      if ($code -eq 0) { return 0 }
    }
    return 1
  }

  function Svc-TryPortableMysqlBootstrapStdin([string] $pass) {
    $bootStmts = @(
      "ALTER USER '$ue'@'localhost' IDENTIFIED WITH mysql_native_password BY '$pe'",
      "CREATE USER IF NOT EXISTS '$ue'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY '$pe'",
      "GRANT ALL PRIVILEGES ON *.* TO '$ue'@'127.0.0.1' WITH GRANT OPTION",
      'FLUSH PRIVILEGES'
    )
    $pub = '--get-server-public-key'
    $variants = New-Object System.Collections.ArrayList
    if ($defOpts.Count -gt 0) {
      [void]$variants.Add($defOpts + @($pub, '--protocol=PIPE', "-u$user", '--default-character-set=utf8mb4'))
      [void]$variants.Add($defOpts + @($pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user", '--default-character-set=utf8mb4'))
    }
    [void]$variants.Add(@($pub, '--protocol=TCP', '-h127.0.0.1', '-P3306', "-u$user", '--default-character-set=utf8mb4'))
    [void]$variants.Add(@($pub, "-h$hAlias", "-u$user", '--default-character-set=utf8mb4'))
    [void]$variants.Add(@($pub, "-u$user", '--default-character-set=utf8mb4'))
    foreach ($argSeq in $variants) {
      $code = Svc-WithMysqlPwd -Password $pass -Block {
        Svc-MysqlExecStatements -MysqlExe $mysqlExe -ArgumentList @($argSeq) -Statements $bootStmts
      }
      if ($code -eq 0) { return 0 }
    }
    return 1
  }

  $c1 = Svc-TryPortableMysqlProbe -pass $want
  if ($c1 -eq 0) { return $true }

  $c2 = Svc-TryPortableMysqlBootstrapStdin -pass ''
  if ($c2 -ne 0) {
    Svc-Step '常规方式无法执行 root 引导脚本, 尝试 mysqld --skip-grant-tables (仅此一次)...'
    $c3 = Svc-PortableMysqlSkipGrantBootstrap $mysqldPath $mysqlExe $iniPath $ue $pe
    if ($c3 -ne 0) {
      Svc-Step '无法自动对齐 root 密码. 请核对 config\mysql.local.env 或查看 logs\mysql-cli-last-err.log.'
      return $false
    }
  }
  Svc-Ok "已将 root 密码对齐为 $CfgEnv 中的配置 (含 127.0.0.1 与 localhost)."
  return $true
}

function Svc-StartMysqlAuto {
  if (Svc-TestTcp -Port 3306) {
    Svc-Ok 'MySQL 已在 3306 监听, 跳过启动.'
    return
  }
  Svc-Step '尝试启动 Windows MySQL 服务...'
  Get-Service -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -match '(?i)mysql' -or $_.DisplayName -match '(?i)mysql'
  } | ForEach-Object {
    if ($_.Status -ne 'Running') {
      try { Start-Service $_.Name -ErrorAction SilentlyContinue } catch { }
    }
  }
  Start-Sleep -Seconds 4
  if (Svc-TestTcp -Port 3306) {
    Svc-Ok '通过 Windows 服务启动 MySQL 成功.'
    return
  }

  $mysqld = Svc-FindMysqld
  if (-not $mysqld) {
    throw @"
未找到 mysqld.exe. 请安装 MySQL 或将便携版解压到 项目\tools\mysql 下 (需含 bin\mysqld.exe).
"@
  }
  Svc-Step "后台启动 MySQL: $mysqld"
  Svc-EnsureLogDir
  $wd = Split-Path $mysqld
  $ini = $null
  if (Svc-IsPortableMysqlInProject $mysqld) {
    $ini = Svc-EnsurePortableMysqlLayout $mysqld
    Svc-Step "便携版: 数据目录 $(Svc-PortableMysqlDataDir); 程序目录 $(Split-Path -Parent (Split-Path $mysqld))"
    # 释放可能占用 ibdata1 的残留 mysqld，再清除只读/ACL（避免 ibdata1 must be writable）
    Svc-StopPortableMysqldByPath $mysqld
    Svc-PortableMysqlUnlockDataDir (Svc-PortableMysqlDataDir)
  }
  if (-not $ini) { $ini = Svc-GuessMyIni $mysqld }
  if ($ini) {
    Svc-Step "使用配置: $ini (错误另见 log-error 或 logs\mysql-server.err.log)"
    $defArg = '--defaults-file=' + $ini
    Start-Process -FilePath $mysqld -ArgumentList @($defArg) -WorkingDirectory $wd -WindowStyle Hidden | Out-Null
  } else {
    Svc-Step '未发现 my.ini, 尝试由 mysqld 默认方式启动...'
    Start-Process -FilePath $mysqld -WorkingDirectory $wd -WindowStyle Hidden | Out-Null
  }
  $errLog = Join-Path $LogDir 'mysql-server.err.log'
  Svc-WaitPort -Port 3306 -Label 'MySQL' -Sec 150 -TailFromLog $errLog
}

function Svc-FindEmqxBin {
  $bins = @()
  foreach ($base in @(
      (Join-Path $Root 'tools'),
      'C:\Program Files',
      'C:\Program Files (x86)',
      'D:\Program Files'
    )) {
    if (-not (Test-Path $base)) { continue }
    Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Where-Object {
      $_.Name -match '(?i)emqx'
    } | ForEach-Object {
      $b = Join-Path $_.FullName 'bin'
      if (Test-Path $b) { $bins += $b }
    }
  }
  foreach ($bd in $bins) {
    foreach ($n in @('emqx.cmd', 'emqx.bat')) {
      $f = Join-Path $bd $n
      if (Test-Path $f) { return @{ Dir = $bd; Script = $n } }
    }
  }
  return $null
}

function Svc-StartEmqxAuto {
  if (Svc-TestTcp -Port 1883) {
    Svc-Ok 'EMQX 已在 1883 监听, 跳过启动.'
    return
  }
  Svc-Step '尝试启动 Windows EMQX 服务...'
  Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)emqx' } | ForEach-Object {
    if ($_.Status -ne 'Running') {
      try { Start-Service $_.Name -ErrorAction SilentlyContinue } catch { }
    }
  }
  Start-Sleep -Seconds 3
  if (Svc-TestTcp -Port 1883) {
    Svc-Ok '通过 Windows 服务启动 EMQX 成功.'
    return
  }

  $ex = Svc-FindEmqxBin
  if (-not $ex) {
    Write-Host '[提示] 未找到 EMQX: HTTP 接口仍可用; 需要 MQTT/8083 请将 EMQX 解压到 tools\emqx 或安装后重跑.' -ForegroundColor Yellow
    return
  }
  Svc-EnsureLogDir
  $elog = Join-Path $LogDir 'emqx-autostart.log'
  Svc-Step "后台启动 EMQX: $($ex.Dir)\$($ex.Script)"
  $inner = "cd /d `"$($ex.Dir)`" && $($ex.Script) start >> `"$elog`" 2>&1"
  Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $inner) -WindowStyle Hidden | Out-Null
  Svc-WaitPort -Port 1883 -Label 'EMQX MQTT' -Sec 120
  if (-not (Svc-TestTcp -Port 8083)) {
    Svc-Step '提示: 端口 8083 (WebSocket) 暂未监听, 前端 MQTT 可能稍晚可用; 若持续失败请检查 EMQX Dashboard.'
  }
}

function Svc-EscapeYamlPass([string] $s) {
  if ($null -eq $s) { return '""' }
  '"' + (($s -replace '\\', '\\') -replace '"', '\"') + '"'
}

function Svc-SyncApplicationYml([hashtable] $dbCfg) {
  if (-not (Test-Path $YmlFile)) { return }
  $jdbc = "jdbc:mysql://$($dbCfg.HOST):3306/vending_db?useUnicode=true&characterEncoding=utf-8&serverTimezone=Asia/Shanghai&useSSL=false"
  $t = [IO.File]::ReadAllText($YmlFile, [Text.UTF8Encoding]::new($false))
  $t = [regex]::Replace($t, '(?m)^(\s*url:\s*).*$', {
      param($m)
      $m.Groups[1].Value + $jdbc
    })
  $t = [regex]::Replace($t, '(?m)^(\s*username:\s*).*$', {
      param($m)
      $m.Groups[1].Value + $dbCfg.USER
    })
  $pw = Svc-EscapeYamlPass $dbCfg.PASS
  $t = [regex]::Replace($t, '(?m)^(\s*password:\s*).*$', {
      param($m)
      $m.Groups[1].Value + $pw
    })
  if ($t -notmatch 'broker-url:\s*tcp://127.0.0.1:1883') {
    $t = [regex]::Replace($t, '(?m)^(\s*broker-url:\s*).*$', {
        param($m)
        $m.Groups[1].Value + 'tcp://127.0.0.1:1883'
      })
  }
  [IO.File]::WriteAllText($YmlFile, $t, [Text.UTF8Encoding]::new($false))
}

function Svc-InitDatabaseSilent {
  param([hashtable] $Db)
  if (-not (Test-Path $SqlFile)) {
    throw "找不到 schema.sql: $SqlFile"
  }
  $mysql = Svc-FindMysqlClient
  if (-not $mysql) {
    throw '找不到 mysql.exe, 无法导入 SQL. 请安装 MySQL 客户端或使用完整安装包.'
  }
  $user = if ([string]::IsNullOrWhiteSpace($Db.USER)) { 'root' } else { $Db.USER }
  $hcfg = Svc-MysqlCliHost $Db.HOST
  $probe = 'SELECT COUNT(*) FROM vending_db.product;'
  $tailProbe = @('--default-character-set=utf8mb4', '-N', '-B', '--execute', $probe)

  $prevExists = Test-Path Env:\MYSQL_PWD
  $prevPwd = $env:MYSQL_PWD
  try {
    if ([string]::IsNullOrEmpty($Db.PASS)) {
      Remove-Item Env:\MYSQL_PWD -ErrorAction SilentlyContinue
    } else {
      $env:MYSQL_PWD = $Db.PASS
    }

    $cap1 = @{ Exit = 1; Out = '' }
    foreach ($pre in (Svc-PortableMysqlLoginArgLists $mysql $user $hcfg)) {
      $capTry = Svc-MysqlRunCapture $mysql (@($pre) + $tailProbe)
      if ($capTry.Exit -eq 0) { $cap1 = $capTry; break }
    }
    $exist = $cap1.Out
    if ($cap1.Exit -eq 0) {
      try {
        if ([int]$exist -ge 1) {
          Svc-SyncApplicationYml $Db
          Svc-Ok "检测到已有 vending_db 数据 (商品 $exist 条), 跳过 schema 导入以免删表."
          return
        }
      } catch { }
    }

    Svc-Step "首次/空库: 导入 schema.sql ($mysql) ..."
    $impExit = 1
    foreach ($pre in (Svc-PortableMysqlLoginArgLists $mysql $user $hcfg)) {
      $impArgs = @($pre) + @('--default-character-set=utf8mb4')
      $impExit = Svc-MysqlRunStdin -MysqlExe $mysql -ArgumentList $impArgs -SqlPath $SqlFile
      if ($impExit -eq 0) { break }
    }
    if ($impExit -ne 0) {
      throw "导入 schema 失败 (exit $impExit). 请确认 $CfgEnv 与 MySQL 账号一致 (默认 root/root)。详情见 logs\mysql-cli-last-err.log。"
    }

    $cap2 = @{ Exit = 1; Out = '' }
    foreach ($pre in (Svc-PortableMysqlLoginArgLists $mysql $user $hcfg)) {
      $capTry2 = Svc-MysqlRunCapture $mysql (@($pre) + $tailProbe)
      if ($capTry2.Exit -eq 0) { $cap2 = $capTry2; break }
    }
    $cnt = $cap2.Out
    if ($cap2.Exit -ne 0) { throw '导入后校验查询失败.' }
    try { $n = [int]$cnt } catch { $n = 0 }
    if ($n -lt 1) { throw '导入后 vending_db.product 仍为空.' }
    Svc-SyncApplicationYml $Db
    Svc-Ok "数据库初始化完成 (商品 $n 行), application.yml 已同步."
  } finally {
    if ($prevExists) { $env:MYSQL_PWD = $prevPwd }
    else { Remove-Item Env:\MYSQL_PWD -ErrorAction SilentlyContinue }
  }
}

function Invoke-VendingBootstrapInfra {
  Svc-EnsureMysqlConfigFile
  $dbc = Svc-ReadMysqlEnv
  Svc-StartMysqlAuto
  $portableExe = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysqld.exe'))
  if ((Test-Path $portableExe) -and (Svc-IsForeignMysqlOn3306)) {
    throw @"
3306 已被占用, 且已识别为「非本仓库」MySQL (可执行文件不是):
  $portableExe
请先关闭本机其它 MySQL / XAMPP / WAMP, 或将其改到非 3306 端口后再运行 start-all。
"@
  }
  # 刚拉起 mysqld 后账号系统可能尚未完全就绪，短暂等待再测登录
  if ((Test-Path $portableExe) -and (Svc-PortableMysqlOwnsPort3306)) {
    Start-Sleep -Seconds 3
  }

  $portableDataMark = Join-Path (Svc-PortableMysqlDataDir) 'mysql'
  if ((Test-Path $portableExe) -and (Test-Path $portableDataMark)) {
    # 若曾用旧模板启动过 mysqld，磁盘上的 my.ini 可能没有 enable-named-pipe；重写后需重启实例才生效.
    [void] (Svc-EnsurePortableMysqlLayout $portableExe)
    if ($dbc.MANUAL) {
      if (-not (Svc-TestMysqlAuth $dbc)) {
        Svc-Step 'MYSQL_MANUAL_SETUP=1: 已跳过自动改密 / skip-grant / 清空 mysql-data。请按下面报错中的步骤手工设密码。'
      }
    } else {
      if (-not (Svc-TestMysqlAuth $dbc)) {
        if (Svc-PortableMysqlOwnsPort3306) {
          Svc-Step '重载 my.ini: 重启便携 mysqld (启用 named pipe)...'
          Svc-RestartPortableMysqld $portableExe
          Start-Sleep -Seconds 2
        }
      }
      if (-not (Svc-TestMysqlAuth $dbc)) {
        Svc-Step '便携 MySQL: 尝试用 named pipe / TCP 对齐 root 与 config\mysql.local.env ...'
        if (-not (Svc-NormalizePortableRootPassword $portableExe $dbc)) {
          if (Svc-IsForeignMysqlOn3306) {
            throw @"
无法连接 MySQL (1045), 且 3306 上为已识别的非本仓库 MySQL.
请关闭其它 MySQL / 改端口, 或把 config\mysql.local.env 中密码改成与那台实例的 root 一致。
"@
          }
          Svc-Step '仍无法自动对齐 root: 将清空 mysql-data 并重新初始化 (仅影响本仓库便携库).'
          Svc-ResetPortableMysqlDataAndRestart $dbc
        }
      }
    }
  }

  if (-not (Svc-TestMysqlAuth $dbc)) {
    if ($dbc.MANUAL) {
      $mx = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\bin\mysql.exe'))
      $iniF = [IO.Path]::GetFullPath((Join-Path $Root 'tools\mysql\my.ini'))
      $mu = $dbc.USER
      throw @"

仍无法连接 MySQL。config 中 MYSQL_MANUAL_SETUP=1，脚本不会自动改 root / 清空数据。

请另开 PowerShell，整段复制（把 你的密码 换成真实密码；若密码含单引号请改用不含单引号的密码试通）:

& "$mx" --defaults-file="$iniF" -u $mu --protocol=TCP --host=127.0.0.1 --port=3306 --execute "ALTER USER '$($mu)'@'localhost' IDENTIFIED WITH mysql_native_password BY '你的密码'; CREATE USER IF NOT EXISTS '$($mu)'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY '你的密码'; GRANT ALL PRIVILEGES ON *.* TO '$($mu)'@'127.0.0.1' WITH GRANT OPTION; FLUSH PRIVILEGES;"

再编辑 $CfgEnv ，写入 MYSQL_PASSWORD=你的密码 ，保存后重新运行 start-all。
可删除 MYSQL_MANUAL_SETUP 一行以恢复自动对齐（可选）。

"@
    }
    throw "仍无法连接 MySQL. 请检查 config\mysql.local.env (建议 MYSQL_HOST=localhost, 密码与 root 一致)。若要完全手工管 root，请在配置中加入: MYSQL_MANUAL_SETUP=1"
  }

  Svc-InitDatabaseSilent -Db $dbc
  Svc-StartEmqxAuto
}
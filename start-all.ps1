# 全自动: MySQL -> 建库 -> EMQX -> mvnw 后端 -> Vite -> 浏览器 (需 PS 5.1+)
# 约定: config\mysql.local.env 默认 root/root
param(
  [switch] $SkipFinalWait
)

[Console]::InputEncoding = [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
try { chcp 65001 | Out-Null } catch { }

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$BackendDir = Join-Path $Root 'backend'
$global:VendingProjectRoot = $Root

function Write-Step($msg) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $msg" -ForegroundColor Cyan }
function Write-Ok($msg) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $msg" -ForegroundColor Green }
function Write-Err($msg) { Write-Host "[$(Get-Date -Format 'HH:mm:ss')] $msg" -ForegroundColor Red }

function Test-TcpOpen {
  param([int] $Port, [string[]] $TcpHosts = @('127.0.0.1', '::1'))
  foreach ($TcpHost in $TcpHosts) {
    try {
      $c = New-Object System.Net.Sockets.TcpClient
      $iar = $c.BeginConnect($TcpHost, $Port, $null, $null)
      if (-not $iar.AsyncWaitHandle.WaitOne(2500, $false)) { $c.Close(); continue }
      $c.EndConnect($iar)
      $c.Close()
      return $true
    } catch { }
  }
  return $false
}

function Wait-PortReady {
  param(
    [int] $Port,
    [string] $Label,
    [int] $TimeoutSec = 120,
    [System.Diagnostics.Process] $WatchProcess = $null
  )
  Write-Step "等待 $Label (端口 $Port, 最长 ${TimeoutSec}s)..."
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    if ($WatchProcess -and $WatchProcess.HasExited) {
      throw "$Label 进程已退出, 请查看本窗口 Maven/Java 日志."
    }
    if (Test-TcpOpen -Port $Port) {
      Write-Ok "$Label 端口已监听."
      return
    }
    Start-Sleep -Seconds 1
  }
  throw "超时: $Label 端口 $Port (已等待 ${TimeoutSec}s)."
}

function Wait-BackendHttp {
  param([int] $TimeoutSec = 120)
  $uri = 'http://127.0.0.1:8080/api/product/list'
  Write-Step "等待后端接口就绪 ($uri)..."
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  while ((Get-Date) -lt $deadline) {
    try {
      $r = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 8 -Method Get
      if ($r.StatusCode -eq 200) {
        Write-Ok '后端已可访问 (等同控制台出现 Started VendingApplication + 已连库).'
        return
      }
    } catch { }
    Start-Sleep -Seconds 2
  }
  throw '后端 HTTP 失败: 请检查 vending_db 与 application.yml 账号, 及本窗口上方日志.'
}

function Repair-FrontendBaseUrl {
  $path = Join-Path $Root 'src\utils\request.ts'
  if (-not (Test-Path $path)) { Write-Err '缺少 src/utils/request.ts'; return }
  $text = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false))
  $want = "baseURL: 'http://localhost:8080'"
  if ($text -notmatch [regex]::Escape($want)) {
    $text = [regex]::Replace($text, 'baseURL:\s*[^\r\n,]+', $want)
    [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))
    Write-Host '已修正 request.ts baseURL.' -ForegroundColor Yellow
  } else { Write-Ok 'request.ts baseURL 正确.' }
}

function Repair-EnvDevelopment {
  $path = Join-Path $Root '.env.development'
  $lines = @()
  if (Test-Path $path) {
    $lines = [IO.File]::ReadAllLines($path, [Text.UTF8Encoding]::new($false))
  }
  $hasApi = $false
  $hasMqtt = $false
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($line in $lines) {
    if ($line -match '^\s*VITE_API_BASE_URL\s*=') {
      $out.Add('VITE_API_BASE_URL=http://localhost:8080')
      $hasApi = $true
    } elseif ($line -match '^\s*VITE_MQTT_WS_URL\s*=') {
      $out.Add('VITE_MQTT_WS_URL=ws://127.0.0.1:8083/mqtt')
      $hasMqtt = $true
    } elseif (-not [string]::IsNullOrWhiteSpace($line)) {
      $out.Add($line)
    }
  }
  if (-not $hasApi) { $out.Insert(0, 'VITE_API_BASE_URL=http://localhost:8080') }
  if (-not $hasMqtt) { $out.Add('VITE_MQTT_WS_URL=ws://127.0.0.1:8083/mqtt') }
  [IO.File]::WriteAllLines($path, $out.ToArray(), [Text.UTF8Encoding]::new($false))
  Write-Ok '.env.development 已对齐 API 与 MQTT WebSocket.'
}

function Test-CorsConfig {
  $path = Join-Path $BackendDir 'src\main\java\com\vending\config\CorsConfig.java'
  if (-not (Test-Path $path)) { return }
  $t = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false))
  if ($t -notmatch 'addMapping\("/\*\*"\)' -or $t -notmatch 'allowedOriginPatterns') {
    Write-Err 'CorsConfig.java 请确认含 /** 与 allowedOriginPatterns.'
  } else { Write-Ok 'CorsConfig 全局跨域 OK.' }
}

if (-not (Test-Path (Join-Path $BackendDir 'mvnw.cmd'))) {
  Write-Err '缺少 backend\mvnw.cmd'
  exit 1
}

if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
  Write-Err '未检测到 java 命令, 请安装 JDK 11+ 并加入 PATH.'
  exit 1
}
if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
  Write-Err '未检测到 npm, 请安装 Node.js LTS.'
  exit 1
}

. "$Root\scripts\lib-auto-services.ps1"

Write-Host ''
Write-Host '========== 售货机 全自动一键启动 ==========' -ForegroundColor Cyan

Write-Step '阶段 0: 前端/跨域/.env 自动修正...'
Repair-FrontendBaseUrl
Repair-EnvDevelopment
Test-CorsConfig
Write-Ok '阶段 0 完成.'

try {
  Write-Step '阶段 1-3: MySQL 静默启动、导入数据库、EMQX 静默启动...'
  Invoke-VendingBootstrapInfra
  Write-Ok '阶段 1-3 完成.'
} catch {
  Write-Err $_.Exception.Message
  exit 1
}

Write-Step '阶段 4: Spring Boot (mvnw.cmd, 日志输出在本窗口)...'
if (-not (Test-Path (Join-Path $Root 'node_modules'))) {
  Write-Step 'npm install (首次)...'
  Push-Location $Root
  try { npm install } finally { Pop-Location }
}

$pBackend = Start-Process -FilePath 'cmd.exe' `
  -ArgumentList @('/c', 'mvnw.cmd spring-boot:run') `
  -WorkingDirectory $BackendDir `
  -NoNewWindow `
  -PassThru

try {
  Wait-PortReady -Port 8080 -Label 'Spring Boot' -TimeoutSec 300 -WatchProcess $pBackend
  Wait-BackendHttp -TimeoutSec 120
} catch {
  Write-Err $_.Exception.Message
  exit 1
}
Write-Ok '阶段 4 完成.'

Write-Host '阶段 5 前等待 5 秒再启动前端, 降低 network error.' -ForegroundColor DarkYellow
Start-Sleep -Seconds 5

Write-Step '阶段 5: Vite 前端...'
$pFront = Start-Process -FilePath 'cmd.exe' `
  -ArgumentList @('/c', 'npm run dev') `
  -WorkingDirectory $Root `
  -NoNewWindow `
  -PassThru

try {
  Wait-PortReady -Port 5173 -Label 'Vite' -TimeoutSec 180 -WatchProcess $pFront
} catch {
  Write-Err $_.Exception.Message
  exit 1
}

Write-Step '阶段 6: 打开浏览器...'
Start-Process 'http://localhost:5173/'

Write-Host ''
Write-Ok '全部完成: 保持本窗口勿关; 结束请双击 stop-all.bat'
Write-Host ''

if ($SkipFinalWait -or $env:VENDING_SKIP_FINAL_WAIT -eq '1') {
  Write-Ok 'SkipFinalWait: 已启动后端/前端, 本脚本退出 (自动化/助手用). 结束服务请 stop-all.bat。'
  exit 0
}

try { Wait-Process -Id @($pBackend.Id, $pFront.Id) } catch { }

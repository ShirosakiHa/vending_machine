# 启动 EMQX 服务（不闪退）
$svcs = Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'emqx' -or $_.DisplayName -match 'EMQX' }
if ($svcs) {
  foreach ($s in $svcs) {
    if ($s.Status -ne 'Running') {
      Write-Host "启动 $($s.Name)..." -ForegroundColor Yellow
      Start-Service $s.Name
    } else {
      Write-Host "$($s.Name) 已在运行" -ForegroundColor Green
    }
  }
} else {
  Write-Host '未发现 EMQX Windows 服务。若使用 ZIP 安装，请手动运行 emqx/bin/emqx start' -ForegroundColor Yellow
}
Read-Host '按 Enter 关闭'

# 启动本机 MySQL Windows 服务（不闪退）
$svcs = Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'mysql' -or $_.DisplayName -match 'MySQL' }
foreach ($s in $svcs) {
  if ($s.Status -ne 'Running') {
    Write-Host "启动 $($s.Name)..." -ForegroundColor Yellow
    Start-Service $s.Name
  } else {
    Write-Host "$($s.Name) 已在运行" -ForegroundColor Green
  }
}
Read-Host '按 Enter 关闭'

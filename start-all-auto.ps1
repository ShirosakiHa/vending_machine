# 与 start-all.ps1 相同, 但在启动后端+前端成功后立即退出 (exit 0), 不永久阻塞。
# 用于自动化/助手验证。日常手工仍建议双击 start-all.bat。停止服务请用 stop-all.bat。
& (Join-Path $PSScriptRoot 'start-all.ps1') -SkipFinalWait
exit $LASTEXITCODE

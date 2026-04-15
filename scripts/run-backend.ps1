#Requires -Version 5.1
[Console]::InputEncoding = [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
try { chcp 65001 | Out-Null } catch { }

$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root 'backend'
Set-Location $Backend
Write-Host '启动 Spring Boot (8080)，使用项目 mvnw.cmd...' -ForegroundColor Cyan
& (Join-Path $Backend 'mvnw.cmd') @('spring-boot:run')

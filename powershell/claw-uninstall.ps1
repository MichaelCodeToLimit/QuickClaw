# QuickClaw uninstall tool: remove agents.
param([string]$Lang = '')
$ErrorActionPreference = 'Stop'
$env:CLAW_ROOT = $PSScriptRoot
foreach ($f in 'Ui', 'OpenClaw', 'Models', 'Preflight', 'Simple', 'Advanced', 'Uninstall') { . (Join-Path (Join-Path $PSScriptRoot 'lib') "$f.ps1") }
if ($Lang) { $env:CLAW_LANG = $Lang }
Assert-Terminal
Show-Banner 'REMOVE AGENTS'
$code = @(Invoke-UninstallFlow)[-1]
exit ([int]$code)
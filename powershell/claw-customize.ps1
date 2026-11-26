# QuickClaw customise tool: change an agent you made earlier.
param([string]$Lang = '')
$ErrorActionPreference = 'Stop'
$env:CLAW_ROOT = $PSScriptRoot
foreach ($f in 'Ui', 'OpenClaw', 'Models', 'Preflight', 'Simple', 'Advanced', 'Customize') { . (Join-Path (Join-Path $PSScriptRoot 'lib') "$f.ps1") }
if ($Lang) { $env:CLAW_LANG = $Lang }
Assert-Terminal
Show-Banner 'CUSTOMISE YOUR AGENT'
$code = @(Invoke-CustomizeFlow)[-1]
exit ([int]$code)
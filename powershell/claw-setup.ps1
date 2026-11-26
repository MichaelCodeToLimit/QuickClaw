# QuickClaw: set up an OpenClaw agent on your Claude subscription.
param([string]$Mode = '', [string]$Lang = '')
$ErrorActionPreference = 'Stop'
$env:CLAW_ROOT = $PSScriptRoot
foreach ($f in 'Ui', 'OpenClaw', 'Models', 'Preflight', 'Simple', 'Advanced') { . (Join-Path (Join-Path $PSScriptRoot 'lib') "$f.ps1") }
if ($Lang) { $env:CLAW_LANG = $Lang }
Assert-Terminal
Show-Banner
if (-not $Mode) {
  $c = Read-Menu (Get-Text 'How do you want to set up?') @((Get-Text 'Simple (recommended)'), (Get-Text 'Advanced'))
  if ($c -eq 2) { $Mode = 'advanced' } else { $Mode = 'simple' }
}
if ($Mode -eq 'advanced') { $code = @(Invoke-AdvancedFlow)[-1] } else { $code = @(Invoke-SimpleFlow)[-1] }
exit ([int]$code)
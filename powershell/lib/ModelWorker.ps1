# Background worker: runs the model tests while the wizard keeps asking questions.
# Usage: <powershell> -NoProfile -File ModelWorker.ps1 -Mode first|all -OutFile <path>
param([string]$Mode, [string]$OutFile)
$ErrorActionPreference = 'Stop'
foreach ($f in 'Ui', 'OpenClaw', 'Models') { . (Join-Path $PSScriptRoot "$f.ps1") }
try {
  if ($Mode -eq 'first') {
    $m = Get-FirstOkModel
    $result = [pscustomobject]@{ Model = $m; Rows = @($script:LastModelResults) }
  } else {
    $result = [pscustomobject]@{ Model = $null; Rows = @(Test-AllModels) }
  }
  $json = $result | ConvertTo-Json -Depth 5
  [IO.File]::WriteAllText("$OutFile.tmp", $json, (New-Object System.Text.UTF8Encoding($false)))
  Move-Item -LiteralPath "$OutFile.tmp" -Destination $OutFile -Force
} catch { exit 1 }

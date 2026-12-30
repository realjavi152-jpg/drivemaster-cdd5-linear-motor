# Set one Edit control value by approx X/Y and print readback. ASCII-only.
param([double]$X = 0, [double]$Y = 0, [string]$Value = '')
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$editCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)
$hit = $null
foreach ($e in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)) {
  try { $c = $e.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -lt 30) { continue }
  if ([math]::Abs($r.X - $X) -le 8 -and [math]::Abs($r.Y - $Y) -le 8) { $hit = $e }
}
if ($null -eq $hit) { "STOP: Edit at ($X,$Y) not found"; exit 3 }
Show-UiaState $hit 'TARGET EDIT'
$vp = $hit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
$before = $vp.Current.Value
$vp.SetValue($Value)
Start-Sleep -Milliseconds 400
$after = $vp.Current.Value
"BEFORE=[$before] -> SET=[$Value] -> READBACK=[$after] " + $(if ($after -eq $Value) { 'OK' } else { 'MISMATCH' })

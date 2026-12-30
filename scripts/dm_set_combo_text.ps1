# Set text of an editable ComboBox (by its screen X/Y) via ValuePattern; print readback. ASCII-only.
param([int]$X = 0, [int]$Y = 0, [string]$Text = '')
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$cbCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ComboBox)
$hit = $null
foreach ($cb in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cbCond)) {
  try { $c = $cb.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0) { continue }
  if ([math]::Abs($r.X - $X) -le 8 -and [math]::Abs($r.Y - $Y) -le 8) { $hit = $cb }
}
if ($null -eq $hit) { "STOP: ComboBox at ($X,$Y) not found"; exit 3 }
Show-UiaState $hit 'COMBO'
try {
  $vp = $hit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
  "before: [" + $vp.Current.Value + "]"
  if ($Text -ne '') { $vp.SetValue($Text); Start-Sleep -Milliseconds 300; "set -> [" + $Text + "] ; readback: [" + $vp.Current.Value + "]" }
} catch { "ValuePattern error: " + $_.Exception.Message }

$editCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)
$eds = $hit.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)
foreach ($e in $eds) {
  try { $ev = $e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); " inner edit Aid=[$($e.Current.AutomationId)] value=[" + $ev.Current.Value + "]" } catch {}
}

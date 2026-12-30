# List visible TreeItems of DriveMaster left nav (x, y, expand state, texts). Read-only. ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }
Show-UiaState $main 'MAIN'

$treeCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::TreeItem)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$items = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $treeCond)
"TreeItems: $($items.Count)"
foreach ($ti in $items) {
  try { $c = $ti.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($r.X -lt 0 -or $r.X -gt 280) { continue }
  $names = @()
  foreach ($t in $ti.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) { if ($t.Current.Name -ne '') { $names += $t.Current.Name } }
  $state = ''
  try { $state = [string]$ti.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Current.ExpandCollapseState } catch {}
  "x={0,4:N0} y={1,4:N0} w={2,3:N0} h={3,3:N0} state={4,-10} [{5}]" -f $r.X, $r.Y, $r.Width, $r.Height, $state, ($names -join ' | ')
}

# Inspect / set a ComboBox on the current DriveMaster page. Read or select item by exact Name. ASCII-only.
param(
  [double]$Y = 0,
  [string]$Set = ''
)
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$cbCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ComboBox)
$cbs = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cbCond)
$target = $null
foreach ($cb in $cbs) {
  try { $c = $cb.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0 -or $r.X -le 285 -or $r.Y -le 140) { continue }
  if ($Y -le 0 -or [math]::Abs($r.Y - $Y) -le 25) {
    "ComboBox at ({0:N0},{1:N0}) {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height
    $sel = @()
    try { foreach ($s in $cb.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()) { $sel += $s.Current.Name } } catch { $sel = @('ERR:' + $_.Exception.Message) }
    "  current selection: [" + ($sel -join ' | ') + "]"
    if ($Y -gt 0) { $target = $cb }
  }
}
if ($Y -le 0 -or $null -eq $target) { exit 0 }

$ecp = $target.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
if ([string]$ecp.Current.ExpandCollapseState -ne 'Expanded') { $ecp.Expand(); Start-Sleep -Milliseconds 500 }
"  expanded: " + $ecp.Current.ExpandCollapseState

$itemCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)
$root = [System.Windows.Automation.AutomationElement]::RootElement
$items = @()
foreach ($it in $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $itemCond)) {
  try { $c = $it.Current } catch { continue }
  if ([int]$c.ProcessId -ne $targetPid) { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0 -or $c.Name -eq '') { continue }
  $items += $it
}
"  visible items: $($items.Count)"
foreach ($it in $items) {
  $c = $it.Current; $r = $c.BoundingRectangle
  "    item Name=[$($c.Name)] Rect=$("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height)"
}

if ($Set -ne '') {
  $chosen = $null
  foreach ($it in $items) { if ($it.Current.Name -eq $Set) { $chosen = $it } }
  if ($null -eq $chosen) { "STOP: item [$Set] not found; collapsing"; try { $ecp.Collapse() } catch {}; exit 5 }
  $sip = $chosen.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
  $sip.Select()
  Start-Sleep -Milliseconds 400
  try { if ([string]$ecp.Current.ExpandCollapseState -eq 'Expanded') { $ecp.Collapse() } } catch {}
  Start-Sleep -Milliseconds 300
  $sel2 = @()
  try { foreach ($s in $target.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()) { $sel2 += $s.Current.Name } } catch {}
  "  selection after set: [" + ($sel2 -join ' | ') + "]"
} else {
  try { if ([string]$ecp.Current.ExpandCollapseState -eq 'Expanded') { $ecp.Collapse() } } catch {}
}

# Set the 4th combo on wizard step 12 (power-output phase swap) from disable to enable. ASCII-only source (Chinese via \u escapes).
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$enableName = [regex]::Unescape('\u4f7f\u80fd')   # "enable"

$cbCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ComboBox)
$target = $null
foreach ($cb in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cbCond)) {
  try { $c = $cb.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0 -or $r.X -le 285 -or $r.Y -le 140) { continue }
  "combo at ({0:N0},{1:N0})" -f $r.X, $r.Y
  if ([math]::Abs($r.X - 773) -le 10 -and [math]::Abs($r.Y - 365) -le 10) { $target = $cb }
}
if ($null -eq $target) { "STOP: combo at (773,365) not found"; exit 3 }

function Get-CurrentSelection($cb) {
  $sel = @()
  try { foreach ($s in $cb.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()) { $sel += $s.Current.Name } } catch {}
  return ($sel -join ' | ')
}
Show-UiaState $target 'COMBO BEFORE'
"BEFORE selection: [" + (Get-CurrentSelection $target) + "]"

$ecp = $target.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
if ([string]$ecp.Current.ExpandCollapseState -ne 'Expanded') { $ecp.Expand(); Start-Sleep -Milliseconds 500 }
"expanded: " + $ecp.Current.ExpandCollapseState

$itemCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)
$root = [System.Windows.Automation.AutomationElement]::RootElement
$chosen = $null
foreach ($it in $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $itemCond)) {
  try { $c = $it.Current } catch { continue }
  if ([int]$c.ProcessId -ne $targetPid) { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0 -or $c.Name -eq '') { continue }
  if ($c.Name -match $enableName) { $chosen = $it }
  "  item Name=[$($c.Name)]"
}
if ($null -eq $chosen) { "STOP: item [$enableName] not found; collapsing"; try { $ecp.Collapse() } catch {}; exit 5 }
$sip = $chosen.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
$sip.Select()
Start-Sleep -Milliseconds 400
try { if ([string]$ecp.Current.ExpandCollapseState -eq 'Expanded') { $ecp.Collapse() } } catch {}
Start-Sleep -Milliseconds 300
Show-UiaState $target 'COMBO AFTER'
"AFTER selection: [" + (Get-CurrentSelection $target) + "]"

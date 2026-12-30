# DriveMaster factory restore (servo params): expand ?? menu -> invoke ????? -> watch status/log. ASCII-only source (Chinese via \u escapes).
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
if ($procs.Count -eq 0) { "STOP: DriveMaster2 not running"; exit 1 }
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$restoreParent = [regex]::Unescape('\u6062\u590d')
$restoreAll = [regex]::Unescape('\u6062\u590d\u6240\u6709\u503c')

$root = [System.Windows.Automation.AutomationElement]::RootElement
$miCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::MenuItem)

function Get-ProcMenuItems {
  $res = @()
  foreach ($mi in $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $miCond)) {
    try { $c = $mi.Current } catch { continue }
    if ([int]$c.ProcessId -eq $targetPid) { $res += $mi }
  }
  return $res
}
function Get-StateBar {
  $sb = Find-UiaByAutomationId -Root $main -AutomationId 'stateButton'
  if ($sb) { try { return $sb.Current.Name } catch { return '(gone)' } } else { return '(none)' }
}

"stateBar before: " + (Get-StateBar)

# locate parent restore menu on the servo-parameter page toolbar (y 170..250, x 300..700)
$parent = $null
foreach ($mi in (Get-ProcMenuItems)) {
  try { $c = $mi.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -eq $restoreParent -and $r.Y -gt 165 -and $r.Y -lt 260 -and $r.X -gt 250 -and $r.X -lt 800) { $parent = $mi }
}
if ($null -eq $parent) { "STOP: parent menu [$restoreParent] not found on current page"; exit 3 }
$ecp = $parent.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
if ([string]$ecp.Current.ExpandCollapseState -ne 'Expanded') { $ecp.Expand(); Start-Sleep -Milliseconds 500 }
"parent menu state: " + $ecp.Current.ExpandCollapseState

$item = $null
foreach ($mi in (Get-ProcMenuItems)) {
  try { $c = $mi.Current } catch { continue }
  if ($c.Name -eq $restoreAll) { $item = $mi }
}
if ($null -eq $item) { "STOP: submenu item [$restoreAll] not found"; exit 4 }
Show-UiaState $item 'TARGET restore-all'
"--- invoking ---"
$item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$prev = ''
while ($sw.Elapsed.TotalSeconds -lt 16) {
  Start-Sleep -Milliseconds 500
  $sb = ''
  try { $sb = Get-StateBar } catch { $sb = '(err)' }
  if ($sb -ne $prev) { "[{0,4:N1}s] stateBar=[{1}]" -f $sw.Elapsed.TotalSeconds, $sb; $prev = $sb }
}
"stateBar after: " + (Get-StateBar)

"--- log tail ---"
$desk = [Environment]::GetFolderPath('Desktop')
$d05 = Get-ChildItem -LiteralPath $desk -Directory | Where-Object { $_.Name -like '05_*' } | Select-Object -First 1
$exe = Get-ChildItem -LiteralPath $d05.FullName -Recurse -Filter 'DriveMaster2.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
$log = Get-ChildItem -LiteralPath (Join-Path (Split-Path $exe.FullName) 'logs') -Filter 'log20261230.txt' | Select-Object -First 1
Get-Content -LiteralPath $log.FullName -Encoding UTF8 -Tail 8

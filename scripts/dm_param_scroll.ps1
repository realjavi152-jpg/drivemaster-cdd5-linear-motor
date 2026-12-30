# Collect parameter rows in a category via ListBox selection + grid scrolling (read-only). ASCII-only source.
param([string]$Cat = 'motor')
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$tabCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
$tabs = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
$tabTextCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$wantTab = [regex]::Unescape('\u4f3a\u670d\u53c2\u6570')  # "servo parameters"
$chosenTab = $null
foreach ($tb in $tabs) {
  $tn = @()
  foreach ($t in $tb.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabTextCond)) { try { if ($t.Current.Name -ne '') { $tn += $t.Current.Name } } catch {} }
  if (($tn -join ' ') -match $wantTab) { $chosenTab = $tb }
}
if ($null -eq $chosenTab) { $chosenTab = $tabs.Item($tabs.Count - 1) }
$chosenTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
Start-Sleep -Milliseconds 1000

$catMap = @{
  'motor'    = [regex]::Unescape('\u7535\u673a')           # motor
  'encoder'  = [regex]::Unescape('\u7f16\u7801\u5668')     # encoder
  'driver'   = [regex]::Unescape('\u9a71\u52a8\u5668')     # driver
  'all'      = [regex]::Unescape('\u6240\u6709')           # all
  'position' = [regex]::Unescape('\u4f4d\u7f6e\u63a7\u5236')  # position control
}
$want = $catMap[$Cat]

$listMenu = Find-UiaByAutomationId -Root $main -AutomationId 'listMenu'
if ($null -eq $listMenu) { "STOP: listMenu not found"; exit 3 }
$lstCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$names = @()
foreach ($li in $listMenu.FindAll([System.Windows.Automation.TreeScope]::Descendants, $lstCond)) {
  $nm = ''
  foreach ($t in $li.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) { if ($t.Current.Name -ne '') { $nm = $t.Current.Name } }
  $names += $nm
  if ($nm -eq $want) {
    try { $li.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); "selected category [$want]" } catch { "select failed: " + $_.Exception.Message }
  }
}
"categories: " + ($names -join ' / ')
Start-Sleep -Milliseconds 1000

$grid = Find-UiaByAutomationId -Root $main -AutomationId 'listSvrModel'
$rowCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
$sp = $grid.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)

function Get-Rows {
  $res = @()
  foreach ($row in $grid.FindAll([System.Windows.Automation.TreeScope]::Descendants, $rowCond)) {
    $vals = @()
    foreach ($t in $row.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) { try { $nm2 = $t.Current.Name; if ($nm2 -ne '') { $vals += $nm2 } } catch {} }
    if ($vals.Count -ge 6) { $res += ($vals -join ' | ') }
  }
  return $res
}

try { $sp.SetScrollPercent(-1, 0); Start-Sleep -Milliseconds 400 } catch { "scroll top error" }
$seen = @{}
$all = @()
for ($p = 0; $p -lt 25; $p++) {
  $got = Get-Rows
  $new = 0
  foreach ($r in $got) { if (-not $seen.ContainsKey($r)) { $seen[$r] = 1; $all += $r; $new++ } }
  if ($p -gt 0 -and $new -eq 0) { break }
  if ($sp.Current.VerticallyScrollable) { $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount, [System.Windows.Automation.ScrollAmount]::LargeIncrement); Start-Sleep -Milliseconds 450 } else { break }
}
"category [$want] rows collected: $($all.Count)"
foreach ($r in $all) { "  " + $r }

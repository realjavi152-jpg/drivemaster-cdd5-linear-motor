# Verify parameters after wizard finish: search keywords in ???? grid, scroll to top, page down and collect rows. ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$tabCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
$tabs = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
if ($tabs.Count -ge 1) { $tabs.Item($tabs.Count - 1).GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1000 }

$grid = Find-UiaByAutomationId -Root $main -AutomationId 'listSvrModel'
$search = Find-UiaByAutomationId -Root $main -AutomationId 'txtSearch'
if ($null -eq $grid -or $null -eq $search) { "STOP: grid or search not found"; exit 3 }
$svp = $search.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
$rowCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$sp = $null
try { $sp = $grid.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern) } catch { "no ScrollPattern on grid: " + $_.Exception.Message }

function Get-VisibleRows {
  $res = @()
  $rows = $grid.FindAll([System.Windows.Automation.TreeScope]::Descendants, $rowCond)
  foreach ($row in $rows) {
    $vals = @()
    foreach ($t in $row.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) { try { $nm = $t.Current.Name; if ($nm -ne '') { $vals += $nm } } catch {} }
    if ($vals.Count -ge 6) { $res += ($vals -join ' | ') }
  }
  return $res
}

$kws = @('\u989d\u5b9a', '\u7535\u963b', '\u7535\u611f', '\u53cd\u7535', '\u63a8\u529b', '\u8d28\u91cf', '\u5206\u8fa8\u7387', '\u6362\u76f8', '\u7f16\u7801\u5668', '\u6781\u8ddd', '\u78c1\u6781\u95f4\u8ddd', '\u8fc7\u8f7d')
foreach ($kwHex in $kws) {
  $word = [regex]::Unescape($kwHex)
  $svp.SetValue($word)
  Start-Sleep -Milliseconds 900
  if ($sp) { try { $sp.SetScrollPercent(-1, 0); Start-Sleep -Milliseconds 400 } catch {} }
  $seen = @{}
  $all = @()
  for ($page = 0; $page -lt 4; $page++) {
    foreach ($r in (Get-VisibleRows)) { if (-not $seen.ContainsKey($r)) { $seen[$r] = 1; $all += $r } }
    if (-not $sp) { break }
    $before = $all.Count
    try { if ($sp.Current.VerticallyScrollable) { $sp.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount, [System.Windows.Automation.ScrollAmount]::LargeIncrement); Start-Sleep -Milliseconds 500 } else { break } } catch { break }
    $after = (Get-VisibleRows).Count
    if ($page -ge 1 -and $all.Count -eq $before) { break }
  }
  "===== [$word] rows: $($all.Count) ====="
  foreach ($r in ($all | Select-Object -First 16)) { "  " + $r }
}
$svp.SetValue('')
Start-Sleep -Milliseconds 400
"search cleared"

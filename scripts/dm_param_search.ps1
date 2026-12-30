# Verify parameters in ???? tab using the search box filter; read rows (current values). ASCII-only source (Chinese via \u escapes).
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

# select tab index 2 (servo parameters)
$tabCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
$tabs = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCond)
"tabs: $($tabs.Count)"
if ($tabs.Count -ge 3) { $tabs.Item(2).GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 1200 }

$grid = Find-UiaByAutomationId -Root $main -AutomationId 'listSvrModel'
if ($null -eq $grid) { "STOP: grid listSvrModel not found"; exit 3 }
$search = Find-UiaByAutomationId -Root $main -AutomationId 'txtSearch'
if ($null -eq $search) { "STOP: search box txtSearch not found"; exit 4 }
$svp = $search.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)

$keywords = @(
  @{ k = 'current';        p = '\u7535\u6d41' },
  @{ k = 'resistance';     p = '\u7535\u963b' },
  @{ k = 'inductance';     p = '\u7535\u611f' },
  @{ k = 'back-emf';       p = '\u53cd\u7535\u52bf' },
  @{ k = 'pole';           p = '\u78c1\u6781' },
  @{ k = 'thrust';         p = '\u63a8\u529b' },
  @{ k = 'mass';           p = '\u8d28\u91cf' },
  @{ k = 'resolution';     p = '\u5206\u8fa8\u7387' },
  @{ k = 'commutation';    p = '\u6362\u76f8' },
  @{ k = 'phase-angle';    p = '\u76f8\u4f4d\u89d2' }
)

$rowCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)

foreach ($kw in $keywords) {
  $word = [regex]::Unescape($kw.p)
  $svp.SetValue($word)
  Start-Sleep -Milliseconds 800
  "===== search [$($kw.k)] ====="
  $rows = $grid.FindAll([System.Windows.Automation.TreeScope]::Descendants, $rowCond)
  $shown = 0
  foreach ($row in $rows) {
    $vals = @()
    foreach ($t in $row.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) { try { $nm = $t.Current.Name; if ($nm -ne '') { $vals += $nm } } catch {} }
    if ($vals.Count -eq 0) { continue }
    # only rows whose name field contains keyword (skip pure header artifacts)
    $joined = $vals -join ' | '
    if ($joined -notmatch [regex]::Escape($word)) { continue }
    $shown++
    if ($shown -le 14) { "  " + $joined }
  }
  "  (matched rows shown: $shown)"
}
$svp.SetValue('')
Start-Sleep -Milliseconds 400
"search cleared."

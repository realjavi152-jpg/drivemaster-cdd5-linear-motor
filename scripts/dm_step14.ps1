# Step 14 trial-run: click "servo enable", then "forward" and monitor status; ASCII-only source, Chinese via \u escapes.
param([ValidateSet('enable', 'off', 'forward', 'reverse', 'finish')][string]$Do = 'enable')
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$nameMap = @{
  'enable'  = [regex]::Unescape('\u4f3a\u670d\u4f7f\u80fd')  # servo enable
  'off'     = [regex]::Unescape('\u4f3a\u670d\u7981\u6b62')  # servo disable/off
  'forward' = [regex]::Unescape('\u6b63\u5411')              # forward
  'reverse' = [regex]::Unescape('\u53cd\u5411')              # reverse
  'finish'  = [regex]::Unescape('\u5b8c\u6210')              # finish
}
$targetName = $nameMap[$Do]

$btnCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$winCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)

function Get-StateBar { $sb = Find-UiaByAutomationId -Root $main -AutomationId 'stateButton'; if ($sb) { return $sb.Current.Name } else { return '' } }
function Get-Bottom {
  $arr = @()
  foreach ($t in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
    try { $c = $t.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.Name -ne '' -and -not $c.IsOffscreen -and $r.Y -gt 960 -and $r.Width -gt 0 -and $r.X -gt 0) { $arr += $c.Name }
  }
  return ($arr -join ' ')
}
function Get-PageTexts {
  $arr = @()
  foreach ($t in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
    try { $c = $t.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.Name -ne '' -and -not $c.IsOffscreen -and $r.Width -gt 0 -and $r.X -gt 430 -and $r.Y -gt 140 -and $r.Y -lt 900) { $arr += $c.Name }
  }
  return ($arr -join ' | ')
}
function Dump-Buttons {
  foreach ($b in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
    try { $c = $b.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.IsOffscreen -or $r.X -lt 430 -or $r.Y -lt 160 -or $r.Y -gt 960) { continue }
    if ($c.Name -ne '' -or $c.AutomationId -eq 'stateButton') { "    Button Name=[$($c.Name)] Enabled=$($c.IsEnabled) Rect=$("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height)" }
  }
}

"=== BEFORE ($Do) ==="
"stateBar: " + (Get-StateBar)
"bottom: " + (Get-Bottom)
"page: " + (Get-PageTexts)
Dump-Buttons

$hit = $null
foreach ($b in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
  try { $c = $b.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -eq $targetName -and -not $c.IsOffscreen -and $r.X -gt 430 -and $r.Y -gt 160 -and $r.Y -lt 960) { $hit = $b }
}
if ($null -eq $hit) { "STOP: button [$targetName] not found"; exit 3 }
Show-UiaState $hit "TARGET $Do"
if (-not $hit.Current.IsEnabled) { "STOP: button [$targetName] is DISABLED"; exit 4 }

"--- invoking ---"
$inv = $hit.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
$inv.Invoke()

$prev = ''
$maxSec = 20
for ($i = 0; $i -lt $maxSec; $i++) {
  Start-Sleep -Milliseconds 1000
  try { $sb = Get-StateBar } catch { $sb = '(err)' }
  try { $bt = Get-Bottom } catch { $bt = '(err)' }
  $dlgs = @()
  try { foreach ($w in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $winCond)) { $dlgs += $w } } catch {}
  $line = "[{0,2}s] stateBar=[{1}] | {2}" -f ($i + 1), $sb, $bt
  if ($line -ne $prev -or $dlgs.Count -gt 0) { $line; $prev = $line }
  if ($dlgs.Count -gt 0) {
    "!! DIALOG:"
    foreach ($d in $dlgs) {
      Show-UiaState $d 'CHILDWIN'
      foreach ($el in $d.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
        try { $c = $el.Current } catch { continue }
        $tn = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
        if ($tn -in @('Text', 'Button', 'RadioButton', 'CheckBox', 'Edit')) { "     {0,-10} Name=[{1}] Aid=[{2}] Enabled={3}" -f $tn, $c.Name, $c.AutomationId, $c.IsEnabled }
      }
    }
    break
  }
  if ($Do -eq 'finish' -and $i -ge 3) { break }
  if ($Do -ne 'finish' -and $i -ge 2 -and $bt -match '0\.00' -and $bt -match '0\.000 Arms') { break }
}
"=== AFTER ($Do) ==="
"stateBar: " + (Get-StateBar)
"bottom: " + (Get-Bottom)
"page: " + (Get-PageTexts)
Dump-Buttons

# Press a named button on current page via UIA InvokePattern and report resulting state (optional dialog dump). ASCII-only.
param([string]$NameHex = '', [int]$WaitMs = 1500)
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }
$targetName = [regex]::Unescape($NameHex)

$btnCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$winCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)

$hit = $null
foreach ($b in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
  try { $c = $b.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -eq $targetName -and -not $c.IsOffscreen -and $r.X -gt 285 -and $r.Y -gt 140 -and $r.Y -lt 960 -and $r.Width -gt 0) { $hit = $b }
}
if ($null -eq $hit) { "STOP: button [$targetName] not found"; exit 3 }
Show-UiaState $hit ("TARGET " + $targetName)
if (-not $hit.Current.IsEnabled) { "STOP: button disabled"; exit 4 }

$sb = Find-UiaByAutomationId -Root $main -AutomationId 'stateButton'
"stateBar before: " + $(if ($sb) { $sb.Current.Name } else { '(none)' })
$hit.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
Start-Sleep -Milliseconds $WaitMs
$sb2 = Find-UiaByAutomationId -Root $main -AutomationId 'stateButton'
"stateBar after : " + $(if ($sb2) { $sb2.Current.Name } else { '(none)' })

"--- child windows after ---"
$wins = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $winCond)
"count: $($wins.Count)"
foreach ($w in $wins) {
  Show-UiaState $w 'CHILDWIN'
  foreach ($el in $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {
    try { $c = $el.Current } catch { continue }
    $tn = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
    if ($tn -in @('Text', 'Button', 'RadioButton', 'CheckBox', 'Edit')) { "   {0,-10} Name=[{1}] Aid=[{2}] Enabled={3}" -f $tn, $c.Name, $c.AutomationId, $c.IsEnabled }
  }
}
"--- bottom bar texts ---"
$arr = @()
foreach ($t in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
  try { $c = $t.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -ne '' -and -not $c.IsOffscreen -and $r.Y -gt 960 -and $r.Width -gt 0 -and $r.X -gt 0) { $arr += $c.Name }
}
($arr -join ' ')

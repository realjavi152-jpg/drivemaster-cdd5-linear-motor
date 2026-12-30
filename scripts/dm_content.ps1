# Compact dump of current wizard page: inputs (Edit/ComboBox/RadioButton/CheckBox + values) and content labels (x>430). ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$types = @('Edit', 'ComboBox', 'RadioButton', 'CheckBox')
$conds = @()
foreach ($t in $types) {
  $fld = [System.Windows.Automation.ControlType].GetField($t, [System.Reflection.BindingFlags]::Public -bor [System.Reflection.BindingFlags]::Static)
  if ($fld) { $conds += (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $fld.GetValue($null))) }
}
$cond = [System.Windows.Automation.OrCondition]::new([System.Windows.Automation.Condition[]]$conds)
"--- inputs ---"
foreach ($el in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)) {
  try { $c = $el.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.Width -le 0 -or $r.X -le 285 -or $r.Y -le 140) { continue }
  $tn = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
  if ($tn -eq 'Edit' -and $r.Width -lt 30) { continue }  # inner combo edit
  $extra = ''
  try { $vp = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); if ($vp -ne $null) { $extra = " VALUE=[" + $vp.Current.Value + "]" } } catch {}
  try { $sp = $el.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern); if ($sp -ne $null) { $sel = @(); foreach ($s in $sp.Current.GetSelection()) { $sel += $s.Current.Name }; if ($sel.Count -gt 0) { $extra += " SEL=[" + ($sel -join '|') + "]" } } } catch {}
  try { $sip = $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); if ($sip -ne $null) { $extra += " SEL=" + $sip.Current.IsSelected } } catch {}
  "  {0,-10} ({1,4:N0},{2,4:N0}) Name=[{3}]{4}" -f $tn, $r.X, $r.Y, $c.Name, $extra
}
"--- labels (x>430) ---"
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$line = @()
foreach ($t in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
  try { $c = $t.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $c.Name -eq '' -or $r.Width -le 0 -or $r.X -le 430 -or $r.Y -le 140 -or $r.Y -gt 960) { continue }
  $line += ("y={0,3:N0}:{1}" -f $r.Y, $c.Name)
}
$line -join ' | '

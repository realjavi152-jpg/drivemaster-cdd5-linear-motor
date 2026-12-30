# Dump visible interactive controls + texts of the current DriveMaster content area. Read-only. ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$types = @('Button', 'MenuItem', 'Edit', 'ComboBox', 'RadioButton', 'CheckBox', 'TabItem', 'ListItem', 'DataItem', 'Hyperlink', 'Window')
$conds = @()
foreach ($t in $types) {
  $fld = [System.Windows.Automation.ControlType].GetField($t, [System.Reflection.BindingFlags]::Public -bor [System.Reflection.BindingFlags]::Static)
  if ($fld) { $conds += (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $fld.GetValue($null))) }
}
$cond = [System.Windows.Automation.OrCondition]::new([System.Windows.Automation.Condition[]]$conds)
"=== interactive controls (visible, x>285, y>140) ==="
$els = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
foreach ($el in $els) {
  try { $c = $el.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.X -le 285 -or $r.Y -le 140 -or $r.Width -le 0) { continue }
  if ($c.ControlType -eq [System.Windows.Automation.ControlType]::DataItem) { continue }
  $tn = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
  $extra = ''
  try { $vp = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); if ($vp -ne $null) { $extra = "  VALUE=[" + $vp.Current.Value + "]" } } catch {}
  try { if ($tn -eq 'RadioButton' -or $tn -eq 'CheckBox') { $extra += "  Sel=" + $(try { $el.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } catch { 'n/a' }) } } catch {}
  "  {0,-11} Aid=[{1}] Name=[{2}] Enabled={3} Rect={4}{5}" -f $tn, $c.AutomationId, $c.Name, $c.IsEnabled, ("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height), $extra
}

"`n=== visible texts (x>285, y>140, first 120) ==="
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$texts = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)
$n = 0
foreach ($t in $texts) {
  try { $c = $t.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -eq '' -or $c.IsOffscreen -or $r.Width -le 0 -or $r.X -le 285 -or $r.Y -le 140) { continue }
  $n++
  if ($n -gt 120) { "... truncated"; break }
  "  y={0,4:N0} x={1,4:N0} [{2}]" -f $r.Y, $r.X, $c.Name
}
"visible texts counted: $n"

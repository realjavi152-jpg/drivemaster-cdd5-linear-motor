# Click the wizard "next step" button via UIA InvokePattern. ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$nextName = [regex]::Unescape('\u4e0b\u4e00\u6b65')  # "next step"
$btnCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$btns = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)
$target = $null
foreach ($b in $btns) {
  try { $c = $b.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.Name -eq $nextName -and $r.Y -gt 800 -and $c.IsEnabled -and -not $c.IsOffscreen) { $target = $b }
}
if ($null -eq $target) { "STOP: button [$nextName] not found / disabled"; exit 3 }
Show-UiaState $target 'NEXT BUTTON'
$inv = $target.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
$inv.Invoke()
Start-Sleep -Milliseconds 1000
"invoked next; done"

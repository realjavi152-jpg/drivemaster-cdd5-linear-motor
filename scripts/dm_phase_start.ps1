# Click "start phase-finding" button on wizard step 13 and poll UI state until done/dialog/timeout.
# ASCII-only source. Invokes a real motor-related action (user confirmed).
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$btnCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$winCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)

function Get-ButtonByRect {
  param($mainEl, [double]$x, [double]$y, [double]$w, [double]$h)
  $hit = $null
  foreach ($b in $mainEl.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
    try { $c = $b.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.IsOffscreen) { continue }
    if ([math]::Abs($r.X - $x) -le 12 -and [math]::Abs($r.Y - $y) -le 12 -and [math]::Abs($r.Width - $w) -le 15 -and [math]::Abs($r.Height - $h) -le 12) { $hit = $b }
  }
  return $hit
}

function Get-VisibleTexts {
  param($mainEl)
  $arr = @()
  foreach ($t in $mainEl.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
    try { $c = $t.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.IsOffscreen -or $c.Name -eq '' -or $r.Width -le 0 -or $r.X -le 430 -or $r.Y -le 140 -or $r.Y -gt 960) { continue }
    $arr += $c.Name
  }
  return $arr
}

function Get-StateBar {
  param($mainEl)
  $sb = Find-UiaByAutomationId -Root $mainEl -AutomationId 'stateButton'
  if ($sb) { return $sb.Current.Name } else { return '(stateButton not found)' }
}

"=== step 13 buttons before start ==="
foreach ($b in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
  try { $c = $b.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.X -lt 600 -or $r.Y -lt 160 -or $r.Y -gt 960) { continue }
  "  Button Name=[$($c.Name)] Aid=[$($c.AutomationId)] Enabled=$($c.IsEnabled) Rect=$("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height)"
}
"state bar before: " + (Get-StateBar $main)

$startBtn = Get-ButtonByRect $main 1079 248 162 38
if ($null -eq $startBtn) { "STOP: start button (approx 1079,248 162x38) not found"; exit 3 }
Show-UiaState $startBtn 'START BUTTON'

$patterns = $startBtn.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName }
"supported patterns: " + ($patterns -join ', ')

"--- invoking start ---"
$inv = $startBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
$inv.Invoke()
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$prevTexts = ''
$prevState = ''
$dlgFound = $false
for ($i = 0; $i -lt 70; $i++) {
  Start-Sleep -Milliseconds 1000
  $t = [int]$sw.Elapsed.TotalSeconds
  $state = '(err)'
  try { $state = Get-StateBar $main } catch { $state = '(err2)' }
  $nextBtn = Get-ButtonByRect $main 1725 906 131 38
  $nextEn = if ($nextBtn) { $nextBtn.Current.IsEnabled } else { 'n/a' }
  $startNow = Get-ButtonByRect $main 1079 248 162 38
  $startInfo = if ($startNow) { $s = Get-UiaState $startNow; "exists Enabled=$($s.Enabled)" } else { 'gone' }
  $dlgs = @()
  try { foreach ($w in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $winCond)) { $dlgs += $w } } catch {}
  $txt = (Get-VisibleTexts $main) -join ' | '
  if ($i -eq 0 -or $state -ne $prevState -or $dlgs.Count -gt 0) {
    "[{0,3}s] stateBar=[{1}] nextEnabled={2} startBtn={3} childWindows={4}" -f $t, $state, $nextEn, $startInfo, $dlgs.Count
    $prevState = $state
  }
  if ($dlgs.Count -gt 0) {
    "!! DIALOG DETECTED at ${t}s"
    foreach ($d in $dlgs) {
      Show-UiaState $d 'CHILD WIN'
      $all = $d.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
      foreach ($el in $all) {
        try { $c = $el.Current } catch { continue }
        $r = $c.BoundingRectangle
        $tn = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
        if ($tn -in @('Text', 'Button', 'RadioButton', 'CheckBox', 'Edit')) { "     {0,-10} Name=[{1}] Aid=[{2}] Enabled={3}" -f $tn, $c.Name, $c.AutomationId, $c.IsEnabled }
      }
    }
    $dlgFound = $true
  }
  if ($txt -ne $prevTexts) {
    "    [texts changed @${t}s]"
    $prevTexts = $txt
  }
  if ($dlgFound) { break }
  if ($nextEn -eq $true) { "== next button became ENABLED at ${t}s =="; break }
}
"=== final snapshot ==="
"stateBar: " + (Get-StateBar $main)
$nextFinal = Get-ButtonByRect $main 1725 906 131 38
if ($nextFinal) { "next button Enabled=" + $nextFinal.Current.IsEnabled }
"visible texts now:"
(Get-VisibleTexts $main) | ForEach-Object { "  $_" }

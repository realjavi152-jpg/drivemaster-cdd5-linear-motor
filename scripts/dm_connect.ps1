# DriveMaster connect sequence via UI Automation (ASCII-only).
# Stages: before | open | inspect | confirm -ButtonAid <x> | after
# 'open' invokes connectClick (opens the connection dialog only; does NOT confirm).
# 'confirm' invokes the chosen button inside the dialog (opens COM6 serial port).
param(
  [ValidateSet('before', 'open', 'inspect', 'confirm', 'after')]
  [string]$Stage = 'before',
  [string]$ButtonAid = ''
)

. (Join-Path $PSScriptRoot 'uia_lib.ps1')

$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
if ($procs.Count -eq 0) { "STOP: DriveMaster2 not found"; exit 1 }
$targetPid = [int]$procs[0].Id
$wins = @(Get-UiaWindows -ProcessId $targetPid)
$main = $wins | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }
"DriveMaster2 PID=$targetPid Responding=$($procs[0].Responding)"

function Get-Dialogs {
  param($mainEl, [int]$procId)
  $list = @()
  $top = @(Get-UiaWindows -ProcessId $procId)
  foreach ($w in $top) { try { if ($w.Current.Name -notmatch 'DriveMaster for Rexel') { $list += $w } } catch {} }
  try {
    $winCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)
    $sub = $mainEl.FindAll([System.Windows.Automation.TreeScope]::Descendants, $winCond)
    foreach ($sw in $sub) { $list += $sw }
  } catch {}
  return $list
}

function Dump-Dialog {
  param($dlg)
  Show-UiaState $dlg 'DIALOG'
  $all = $dlg.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  "  descendants: $($all.Count)"
  $i = 0
  foreach ($el in $all) {
    $i++
    if ($i -gt 90) { "  ... truncated at 90"; break }
    try { $ec = $el.Current } catch { continue }
    $tn = $ec.ControlType.ProgrammaticName.Replace('ControlType.', '')
    $r = $ec.BoundingRectangle
    $val = ''
    try {
      $vp = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
      if ($vp -ne $null) { $val = "  VALUE=[" + $vp.Current.Value + "]" }
    } catch {}
    "  {0,3}. {1,-12} Aid=[{2}] Name=[{3}] Enabled={4} Offscreen={5} Rect={6}{7}" -f $i, $tn, $ec.AutomationId, $ec.Name, $ec.IsEnabled, $ec.IsOffscreen, ("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height), $val
  }
}

function Show-ButtonStates {
  $ids = @('connectClick', 'EmergeStopClick', 'ControlRightClick', 'EncoderClick', 'SoftResetClick', 'FaultClearClick', 'AxisModeClick', 'HomeClick', 'MonitorClick', 'paraExportClick', 'AboutClick', 'stateButton')
  foreach ($id in $ids) {
    $b = Find-UiaByAutomationId -Root $main -AutomationId $id
    if ($null -eq $b) { "  {0,-18} : (not found)" -f $id }
    else {
      $s = Get-UiaState $b
      "  {0,-18} : Enabled={1} Offscreen={2} Rect={3}" -f $id, $s.Enabled, $s.Offscreen, $s.Rect
    }
  }
}

switch ($Stage) {
  'before' {
    "=== BEFORE: main window ==="
    Show-UiaState $main 'MAIN'
    "=== BEFORE: buttons ==="
    Show-ButtonStates
  }

  'open' {
    $btn = Find-UiaByAutomationId -Root $main -AutomationId 'connectClick'
    if ($null -eq $btn) { "STOP: connectClick not found"; exit 3 }
    $st = Get-UiaState $btn
    if (-not $st.Enabled) { "STOP: connectClick disabled"; exit 4 }
    "--- invoking connectClick (opens dialog only) ---"
    Invoke-UiaButton $btn
    Start-Sleep -Milliseconds 1500
    "=== after open: dialogs ==="
    $dlgs = @(Get-Dialogs $main $targetPid)
    "dialog candidates: $($dlgs.Count)"
    foreach ($d in $dlgs) { Dump-Dialog $d }
  }

  'inspect' {
    $dlgs = @(Get-Dialogs $main $targetPid)
    "dialog candidates: $($dlgs.Count)"
    foreach ($d in $dlgs) { Dump-Dialog $d }
  }

  'confirm' {
    if ($ButtonAid -eq '') { "STOP: -ButtonAid required"; exit 5 }
    $dlgs = @(Get-Dialogs $main $targetPid)
    "dialog candidates: $($dlgs.Count)"
    $target = $null
    foreach ($d in $dlgs) {
      $b = Find-UiaByAutomationId -Root $d -AutomationId $ButtonAid
      if ($null -ne $b) { $target = $b; break }
    }
    if ($null -eq $target) { "STOP: button [$ButtonAid] not found inside any dialog"; exit 6 }
    Show-UiaState $target "BUTTON $ButtonAid"
    "--- invoking $ButtonAid ---"
    Invoke-UiaButton $target
    Start-Sleep -Milliseconds 2500
    "=== after confirm: dialogs ==="
    $dlgs2 = @(Get-Dialogs $main $targetPid)
    "dialog candidates: $($dlgs2.Count)"
    foreach ($d in $dlgs2) { Show-UiaState $d 'DIALOG STILL' }
    "=== after confirm: main window ==="
    Show-UiaState $main 'MAIN'
    "=== after confirm: buttons ==="
    Show-ButtonStates
  }

  'after' {
    "=== main window ==="
    Show-UiaState $main 'MAIN'
    "=== buttons ==="
    Show-ButtonStates
    "=== dialogs ==="
    $dlgs = @(Get-Dialogs $main $targetPid)
    "dialog candidates: $($dlgs.Count)"
    foreach ($d in $dlgs) { Show-UiaState $d 'DIALOG' }
    "=== key texts in main window ==="
    $textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
    $texts = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)
    foreach ($t in $texts) {
      try { $tc = $t.Current } catch { continue }
      if ($tc.AutomationId -ne '' -or $tc.BoundingRectangle.Y -gt 955) {
        "  Text Aid=[$($tc.AutomationId)] Name=[$($tc.Name)] Rect=$("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $tc.BoundingRectangle.X, $tc.BoundingRectangle.Y, $tc.BoundingRectangle.Width, $tc.BoundingRectangle.Height)"
      }
    }
  }
}

# Press-and-hold jog on the wizard trial-run buttons (forward/reverse) with position guard. ASCII-only source.
# Uses user32 mouse down/up at the UIA-located button; verifies point pid before pressing. Releases mouse in finally.
param(
  [ValidateSet('forward', 'reverse')][string]$Dir = 'forward',
  [int]$HoldMs = 1500,
  [double]$GuardMm = 8.0
)
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class JogNative {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[void][JogNative]::SetProcessDPIAware()
. (Join-Path $PSScriptRoot 'uia_lib.ps1')

$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
if ($procs.Count -eq 0) { "STOP: process not found"; exit 1 }
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$fwdName = [regex]::Unescape('\u6b63\u5411')
$revName = [regex]::Unescape('\u53cd\u5411')
$offName = [regex]::Unescape('\u4f3a\u670d\u7981\u6b62')
$wantName = if ($Dir -eq 'reverse') { $revName } else { $fwdName }

$btnCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
$textCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)

function Get-Btn([string]$nm) {
  foreach ($b in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $btnCond)) {
    try { $c = $b.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.Name -eq $nm -and -not $c.IsOffscreen -and $r.X -gt 430 -and $r.Y -gt 160 -and $r.Y -lt 960) { return $b }
  }
  return $null
}

$patSpeed = [regex]::Unescape('\u901f\u5ea6:') + '\s*([-0-9\.]+)'
$patPos = [regex]::Unescape('\u4f4d\u7f6e\uff1a') + '\s*([-0-9\.]+)'
$patCur = [regex]::Unescape('\u7535\u6d41\uff1a') + '\s*([-0-9\.]+)'

function Read-Status {
  $sb = ''
  try { $x = Find-UiaByAutomationId -Root $main -AutomationId 'stateButton'; if ($x) { $sb = $x.Current.Name } } catch {}
  $arr = @()
  foreach ($t in $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCond)) {
    try { $c = $t.Current } catch { continue }
    $r = $c.BoundingRectangle
    if ($c.Name -ne '' -and -not $c.IsOffscreen -and $r.Y -gt 960 -and $r.Width -gt 0) { $arr += $c.Name }
  }
  $joined = ($arr -join ' ')
  $sp = ''; $ps = ''; $cu = ''
  $m = [regex]::Match($joined, $patSpeed); if ($m.Success) { $sp = $m.Groups[1].Value }
  $m = [regex]::Match($joined, $patPos); if ($m.Success) { $ps = $m.Groups[1].Value }
  $m = [regex]::Match($joined, $patCur); if ($m.Success) { $cu = $m.Groups[1].Value }
  return [pscustomobject]@{ StateBar = $sb; Speed = $sp; Pos = [double]$ps; PosStr = $ps; Cur = $cu }
}

$btn = Get-Btn $wantName
if ($null -eq $btn) { "STOP: button [$wantName] not found"; exit 3 }
if (-not $btn.Current.IsEnabled) { "STOP: button [$wantName] is disabled"; exit 4 }
$r = $btn.Current.BoundingRectangle
$cx = [int]($r.X + $r.Width / 2); $cy = [int]($r.Y + $r.Height / 2)
"button [$wantName] rect=$("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height) center=($cx,$cy)"

$hwnd = $procs[0].MainWindowHandle
[void][JogNative]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 300
$pt = New-Object JogNative+POINT; $pt.X = $cx; $pt.Y = $cy
$hAt = [JogNative]::WindowFromPoint($pt); $pidAt = [uint32]0
[void][JogNative]::GetWindowThreadProcessId($hAt, [ref]$pidAt)
"point pid=$pidAt target pid=$targetPid"
if ([int]$pidAt -ne $targetPid) { "STOP: point not over target window"; exit 5 }

$s0 = Read-Status
"BEFORE: sb=[$($s0.StateBar)] speed=$($s0.Speed) pos=$($s0.PosStr) cur=$($s0.Cur)"

[void][JogNative]::SetCursorPos($cx, $cy)
Start-Sleep -Milliseconds 120
$sentDown = $false
try {
  [JogNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
  $sentDown = $true
  "mouse DOWN at ($cx,$cy); holding up to $HoldMs ms (guard $GuardMm mm)"
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt $HoldMs) {
    Start-Sleep -Milliseconds 150
    $s = Read-Status
    $d = $s.Pos - $s0.Pos
    "[{0,5:N0}ms] sb=[{1}] speed={2} pos={3} d={4:N3} cur={5}" -f $sw.ElapsedMilliseconds, $s.StateBar, $s.Speed, $s.PosStr, $d, $s.Cur
    if ([math]::Abs($d) -gt $GuardMm) { "GUARD: displacement $([math]::Round($d,3)) mm > $GuardMm mm"; break }
    if ($s.StateBar -match [regex]::Unescape('\u6545\u969c')) { "FAULT during jog: [$($s.StateBar)]"; break }
  }
} finally {
  if ($sentDown) { [JogNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero); "mouse UP" }
}
Start-Sleep -Milliseconds 500
$s1 = Read-Status
"AFTER RELEASE: sb=[$($s1.StateBar)] speed=$($s1.Speed) pos=$($s1.PosStr) cur=$($s1.Cur)  totalDisp=$([math]::Round($s1.Pos - $s0.Pos,3)) mm"

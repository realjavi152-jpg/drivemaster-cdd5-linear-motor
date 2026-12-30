# Minimal local mouse-click helper via Windows user32 (no admin). Used ONLY when UIA exposes no InvokePattern
# (e.g. WPF TreeViewItem / DataGrid context menu). Verifies that the target point is over the intended process first.
# ASCII-only source. Usage: dm_click.ps1 -X 192 -Y 706 -Button left|right|leftdouble
param(
  [int]$X = 0,
  [int]$Y = 0,
  [ValidateSet('left', 'right', 'leftdouble')]
  [string]$Button = 'left',
  [string]$ProcName = 'DriveMaster2'
)

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DmNative {
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
"@

# Make this process DPI-aware so our coordinates match UIA physical screen coordinates (BoundingRectangle).
$aware = [DmNative]::SetProcessDPIAware()
"SetProcessDPIAware=$aware"

$procs = @(Get-Process -Name $ProcName -ErrorAction SilentlyContinue)
if ($procs.Count -eq 0) { "STOP: process $ProcName not found"; exit 1 }
$p = $procs[0]
$hwnd = $p.MainWindowHandle
"target process: $ProcName PID=$($p.Id) mainHwnd=$hwnd"

[void][DmNative]::ShowWindow($hwnd, 5)
$okFg = [DmNative]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 500
$fg = [DmNative]::GetForegroundWindow()
if ($fg -ne $hwnd) {
  # foreground lock may block SetForegroundWindow; minimize+restore usually brings it to front
  "SetForegroundWindow not effective (fg=$fg); trying minimize+maximize..."
  [void][DmNative]::ShowWindow($hwnd, 6)   # SW_MINIMIZE
  Start-Sleep -Milliseconds 250
  [void][DmNative]::ShowWindow($hwnd, 3)   # SW_MAXIMIZE
  Start-Sleep -Milliseconds 500
  $fg = [DmNative]::GetForegroundWindow()
  "after restore: foregroundHwnd=$fg"
}
"SetForegroundWindow=$okFg  foregroundHwnd=$fg  foregroundIsTarget=" + ($fg -eq $hwnd)

$pt = New-Object DmNative+POINT
$pt.X = $X; $pt.Y = $Y
$hAt = [DmNative]::WindowFromPoint($pt)
$pidAt = [uint32]0
[void][DmNative]::GetWindowThreadProcessId($hAt, [ref]$pidAt)
"point ($X,$Y) -> hwnd=$hAt pid=$pidAt   (target pid=$($p.Id))"
if ([int]$pidAt -ne [int]$p.Id) { "STOP: point ($X,$Y) is NOT over $ProcName (window belongs to pid $pidAt). No click sent."; exit 5 }

[void][DmNative]::SetCursorPos($X, $Y)
Start-Sleep -Milliseconds 150
$cp = New-Object DmNative+POINT
[void][DmNative]::GetCursorPos([ref]$cp)
"cursor now at ($($cp.X),$($cp.Y))  (expected $X,$Y)"
$hAt2 = [DmNative]::WindowFromPoint($pt)
$pidAt2 = [uint32]0
[void][DmNative]::GetWindowThreadProcessId($hAt2, [ref]$pidAt2)
if ([int]$pidAt2 -ne [int]$p.Id) { "STOP: after move, point is over pid $pidAt2. No click sent."; exit 6 }

if ($Button -eq 'left') {
  [DmNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40
  [DmNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
  "sent LEFT click at ($X,$Y)"
} elseif ($Button -eq 'right') {
  [DmNative]::mouse_event(0x0008, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40
  [DmNative]::mouse_event(0x0010, 0, 0, 0, [UIntPtr]::Zero)
  "sent RIGHT click at ($X,$Y)"
} else {
  [DmNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40
  [DmNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 90
  [DmNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40
  [DmNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
  "sent LEFT double-click at ($X,$Y)"
}
Start-Sleep -Milliseconds 300
"done"

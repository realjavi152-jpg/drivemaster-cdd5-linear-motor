# Set motor parameters in the currently displayed wizard page by matching Edit controls with their screen X/Y. ASCII-only.
. (Join-Path $PSScriptRoot 'uia_lib.ps1')
$procs = @(Get-Process -Name 'DriveMaster2' -ErrorAction SilentlyContinue)
$targetPid = [int]$procs[0].Id
$main = @(Get-UiaWindows -ProcessId $targetPid) | Where-Object { $_.Current.Name -match 'DriveMaster for Rexel' } | Select-Object -First 1
if ($null -eq $main) { "STOP: main window not found"; exit 2 }

$changes = @(
  @{ name = 'line_resistance_ohm'; x = 627;  y = 395; v = '9.6' },
  @{ name = 'line_inductance_mH'; x = 1152; y = 395; v = '36' },
  @{ name = 'back_emf_V_per_mps'; x = 627;  y = 440; v = '41' },
  @{ name = 'rated_force_N';      x = 1152; y = 485; v = '105' },
  @{ name = 'max_force_N';        x = 627;  y = 530; v = '270' },
  @{ name = 'mover_mass_kg';      x = 1152; y = 530; v = '0.7' }
)

$editCond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Edit)
$edits = $main.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)
$pool = @()
foreach ($e in $edits) {
  try { $c = $e.Current } catch { continue }
  $r = $c.BoundingRectangle
  if ($c.IsOffscreen -or $r.X -lt 285 -or $r.Y -lt 140 -or $r.Width -lt 30) { continue }
  $pool += $e
}
"visible edit controls: $($pool.Count)"

foreach ($ch in $changes) {
  $hit = $null
  foreach ($e in $pool) {
    $r = $e.Current.BoundingRectangle
    if ([math]::Abs($r.X - $ch.x) -le 8 -and [math]::Abs($r.Y - $ch.y) -le 8) { $hit = $e }
  }
  if ($null -eq $hit) { "  [{0}] EDIT NOT FOUND at ({1},{2})" -f $ch.name, $ch.x, $ch.y; continue }
  try {
    $vp = $hit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $before = $vp.Current.Value
    $vp.SetValue($ch.v)
    Start-Sleep -Milliseconds 350
    $after = $vp.Current.Value
    "  {0,-22} BEFORE=[{1}] -> SET [{2}] -> READBACK=[{3}] {4}" -f $ch.name, $before, $ch.v, $after, $(if ($after -eq $ch.v) { 'OK' } else { 'MISMATCH' })
  } catch {
    "  [{0}] SetValue FAILED: {1}" -f $ch.name, $_.Exception.Message
  }
}

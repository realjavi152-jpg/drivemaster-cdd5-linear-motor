<#
uia_lib.ps1 - Small helper library around Windows UI Automation (read state + act on one control).
Dot-source it, then call functions. ASCII-only source (Windows PowerShell 5.1 safe).
Nothing runs on dot-source; every action function prints BEFORE / AFTER state via Show-UiaState.

Usage:
  . "<skill>\scripts\uia_lib.ps1"
  $w  = Get-UiaWindows -Process 'DriveMaster'
  $b  = Find-UiaByAutomationId -Root $w[0] -AutomationId 'paraExportClick'
  Show-UiaState $b 'target'
  Invoke-UiaButton $b

IMPORTANT: functions named Invoke-*/Set-*/Select-*/Toggle-*/Expand-*/Collapse-* perform real UI actions.
Hardware-related actions (connect, write parameter, factory reset, enable, motion) require explicit user confirmation first.

API
  Get-UiaTopWindows                                    -> all top-level windows
  Get-UiaWindows [-Process regex] [-Title regex] [-ProcessId n]
  Find-UiaByAutomationId -Root $el -AutomationId 'x'   -> first descendant with exact AutomationId (or $null)
  Find-UiaFirst -Root $el [-ControlType 'Button'] [-Name regex] [-AutomationId regex]
  Get-UiaState -Element $el                            -> PSCustomObject snapshot
  Show-UiaState -Element $el [-Tag 'label']            -> prints one line (use Get-UiaState for an object)
  Invoke-UiaButton -Element $el                        -> InvokePattern (button click)
  Set-UiaValue    -Element $el -Value 'text'           -> ValuePattern.SetValue (edit box)
  Select-UiaItem  -Element $el                         -> SelectionItemPattern.Select (tab/list/radio)
  Toggle-Uia      -Element $el                         -> TogglePattern.Toggle (checkbox)
  Expand-Uia      -Element $el                         -> ExpandCollapsePattern.Expand (menu/tree/combo)
  Collapse-Uia    -Element $el                         -> ExpandCollapsePattern.Collapse
#>

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

function Get-UiaTopWindows {
  $root = [System.Windows.Automation.AutomationElement]::RootElement
  $all = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
  $out = @()
  foreach ($w in $all) { $out += $w }
  return $out
}

function Get-UiaWindows {
  param(
    [string]$Process = '',
    [string]$Title = '',
    [int]$ProcessId = 0
  )
  $root = [System.Windows.Automation.AutomationElement]::RootElement
  $all = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
  $out = @()
  foreach ($w in $all) {
    try { $c = $w.Current } catch { continue }
    $pn = '?'
    try { $pn = (Get-Process -Id ([int]$c.ProcessId) -ErrorAction Stop).ProcessName } catch { $pn = '?' }
    if ($ProcessId -gt 0 -and [int]$c.ProcessId -ne $ProcessId) { continue }
    if ($Process -ne '' -and ($pn -notmatch $Process)) { continue }
    if ($Title -ne '' -and ($c.Name -notmatch $Title)) { continue }
    $out += $w
  }
  return $out
}

function Find-UiaByAutomationId {
  param($Root, [string]$AutomationId)
  if ($null -eq $Root -or $AutomationId -eq '') { return $null }
  $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $AutomationId)
  return $Root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
}

function Find-UiaFirst {
  param(
    $Root,
    [string]$ControlType = '',
    [string]$Name = '',
    [string]$AutomationId = ''
  )
  if ($null -eq $Root) { return $null }
  $conds = @()
  if ($ControlType -ne '') {
    # ControlType.Button etc. are public static FIELDS (not properties) of System.Windows.Automation.ControlType.
    $fld = [System.Windows.Automation.ControlType].GetField($ControlType, [System.Reflection.BindingFlags]::Public -bor [System.Reflection.BindingFlags]::Static)
    if ($null -ne $fld) {
      $ct = $fld.GetValue($null)
      $conds += (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, $ct))
    }
  }
  if ($Name -ne '') {
    $conds += (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $Name))
  }
  if ($AutomationId -ne '') {
    $conds += (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $AutomationId))
  }
  if ($conds.Count -eq 0) { return $null }
  if ($conds.Count -eq 1) { $cond = $conds[0] } else { $cond = [System.Windows.Automation.AndCondition]::new([System.Windows.Automation.Condition[]]$conds) }
  return $Root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
}

function Get-UiaState {
  param($Element)
  $c = $Element.Current
  $r = $c.BoundingRectangle
  return [pscustomobject]@{
    Name         = $c.Name
    AutomationId = $c.AutomationId
    ControlType  = $c.ControlType.ProgrammaticName.Replace('ControlType.', '')
    ClassName    = $c.ClassName
    Enabled      = $c.IsEnabled
    Offscreen    = $c.IsOffscreen
    Focus        = $c.HasKeyboardFocus
    Rect         = ("{0:N0},{1:N0} {2:N0}x{3:N0}" -f $r.X, $r.Y, $r.Width, $r.Height)
  }
}

function Show-UiaState {
  param($Element, [string]$Tag = '')
  if ($null -eq $Element) { Write-Output ("{0} | (element is null)" -f $Tag); return }
  try {
    $s = Get-UiaState $Element
    Write-Output ("{0} | {1} | Aid=[{2}] | Name=[{3}] | Enabled={4} Offscreen={5} Focus={6} | Rect={7}" -f $Tag, $s.ControlType, $s.AutomationId, $s.Name, $s.Enabled, $s.Offscreen, $s.Focus, $s.Rect)
  } catch {
    Write-Output ("{0} | state read error: {1}" -f $Tag, $_.Exception.Message)
  }
}

function Invoke-UiaButton {
  param($Element)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
    $p.Invoke()
    Start-Sleep -Milliseconds 350
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Invoke-UiaButton FAILED: " + $_.Exception.Message)
  }
}

function Set-UiaValue {
  param($Element, [string]$Value)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $p.SetValue($Value)
    Start-Sleep -Milliseconds 300
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Set-UiaValue FAILED: " + $_.Exception.Message)
  }
}

function Select-UiaItem {
  param($Element)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    $p.Select()
    Start-Sleep -Milliseconds 300
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Select-UiaItem FAILED: " + $_.Exception.Message)
  }
}

function Toggle-Uia {
  param($Element)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
    $p.Toggle()
    Start-Sleep -Milliseconds 300
    Write-Output ("AFTER  | ToggleState=" + $p.Current.ToggleState)
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Toggle-Uia FAILED: " + $_.Exception.Message)
  }
}

function Expand-Uia {
  param($Element)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    $p.Expand()
    Start-Sleep -Milliseconds 300
    Write-Output ("AFTER  | ExpandCollapseState=" + $p.Current.ExpandCollapseState)
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Expand-Uia FAILED: " + $_.Exception.Message)
  }
}

function Collapse-Uia {
  param($Element)
  Show-UiaState $Element 'BEFORE'
  try {
    $p = $Element.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    $p.Collapse()
    Start-Sleep -Milliseconds 300
    Write-Output ("AFTER  | ExpandCollapseState=" + $p.Current.ExpandCollapseState)
    Show-UiaState $Element 'AFTER '
  } catch {
    Write-Output ("Collapse-Uia FAILED: " + $_.Exception.Message)
  }
}

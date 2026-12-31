param([switch]$Tray)

# Own taskbar identity, so Windows shows the app icon instead of PowerShell's
Add-Type -Name Shell -Namespace Win -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
[void][Win.Shell]::SetCurrentProcessExplicitAppUserModelID("MyssaTech.NightFilter")

# Allow only one running copy
Add-Type -AssemblyName System.Windows.Forms
$isNew = $false
$mutex = New-Object Threading.Mutex($true, "MyssaNightFilter", [ref]$isNew)
if (-not $isNew) {
    [void][Windows.Forms.MessageBox]::Show("Myssa Night Filter is already running. Check the system tray.")
    exit
}

Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class Gamma {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]  public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplayDevices(string device, uint num, ref DISPLAY_DEVICE dd, uint flags);

    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr CreateDC(string driver, string device, string output, IntPtr mode);

    [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern bool SetDeviceGammaRamp(IntPtr hdc, ushort[] ramp);

    public static bool Apply(string display, double r, double g, double b) {
        double[] f = { r, g, b };
        ushort[] ramp = new ushort[768];
        for (int c = 0; c < 3; c++)
            for (int i = 0; i < 256; i++)
                ramp[c * 256 + i] = (ushort)(i * 257 * f[c]);
        IntPtr hdc = CreateDC(null, display, null, IntPtr.Zero);
        if (hdc == IntPtr.Zero) return false;
        bool ok = SetDeviceGammaRamp(hdc, ramp);
        DeleteDC(hdc);
        return ok;
    }
}
"@

# Collect the active displays
$list = @()
for ($n = 0; ; $n++) {
    $a = New-Object Gamma+DISPLAY_DEVICE
    $a.cb = [Runtime.InteropServices.Marshal]::SizeOf($a)
    if (-not [Gamma]::EnumDisplayDevices([NullString]::Value, $n, [ref]$a, 0)) { break }
    if ($a.StateFlags -band 1) { $list += $a.DeviceName }
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$form = New-Object Windows.Forms.Form
$form.Text = "Myssa Night Filter"
$metaFile = Join-Path $PSScriptRoot "app.json"
$appName = "Myssa Night Filter"
if (Test-Path $metaFile) {
    $meta = Get-Content $metaFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $appName = $meta.name
    $form.Text = "$appName v$($meta.version)"
}
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false

$panel = New-Object Windows.Forms.TableLayoutPanel
$panel.AutoSize = $true
$panel.ColumnCount = 2
$panel.Location = New-Object Drawing.Point(24, 20)
$form.Controls.Add($panel)

$rows = @{}
function Add-Row($text, $control) {
    $label = New-Object Windows.Forms.Label
    $label.Text = $text
    $label.AutoSize = $true
    $label.Anchor = "Left"
    $label.MinimumSize = New-Object Drawing.Size(76, 0)
    $panel.Controls.Add($label)
    $control.Width = 330
    $control.Margin = New-Object Windows.Forms.Padding(0, 4, 0, 4)
    $panel.Controls.Add($control)
    $rows[$control] = $label
}

$screens = New-Object Windows.Forms.FlowLayoutPanel
$screens.AutoSize = $true
$screens.WrapContents = $false
$script:selected = 0
$screenButtons = @()
for ($i = 0; $i -lt $list.Count; $i++) {
    $btn = New-Object Windows.Forms.Button
    $btn.Text = $list[$i].Replace('\\.\', '')
    $btn.Tag = $i
    $btn.Width = 104
    $btn.Height = 32
    $btn.Add_Click({ $script:selected = $this.Tag; Show-Values })
    $screens.Controls.Add($btn)
    $screenButtons += $btn
}
Add-Row "Display" $screens

# Show each display's name on that screen for 3 seconds
$script:overlays = @()
$hideTimer = New-Object Windows.Forms.Timer
$hideTimer.Interval = 3000
$hideTimer.Add_Tick({
    $hideTimer.Stop()
    foreach ($o in $script:overlays) { $o.Close(); $o.Dispose() }
    $script:overlays = @()
})
$identify = New-Object Windows.Forms.Button
$identify.Text = "Identify displays"
$identify.Height = 30
$identify.Add_Click({
    if ($script:overlays) { return }
    foreach ($screen in [Windows.Forms.Screen]::AllScreens) {
        $o = New-Object Windows.Forms.Form
        $o.FormBorderStyle = "None"
        $o.ShowInTaskbar = $false
        $o.TopMost = $true
        $o.StartPosition = "Manual"
        $o.Size = New-Object Drawing.Size(360, 170)
        $o.Location = New-Object Drawing.Point(($screen.Bounds.Left + 40), ($screen.Bounds.Bottom - 250))
        $o.BackColor = [Drawing.Color]::FromArgb(0, 95, 170)
        $text = New-Object Windows.Forms.Label
        $text.Dock = "Fill"
        $text.TextAlign = "MiddleCenter"
        $text.ForeColor = [Drawing.Color]::White
        $text.Font = New-Object Drawing.Font("Segoe UI", 36, [Drawing.FontStyle]::Bold)
        $text.Text = $screen.DeviceName.Replace('\\.\', '')
        $o.Controls.Add($text)
        $o.Show()
        $script:overlays += $o
    }
    $hideTimer.Start()
})
Add-Row "" $identify

Add-Type -Name Caps -Namespace Win -MemberDefinition '[DllImport("gdi32.dll")] public static extern int GetDeviceCaps(IntPtr hdc, int index);'

function Get-Details($device) {
    $a = New-Object Gamma+DISPLAY_DEVICE
    $a.cb = [Runtime.InteropServices.Marshal]::SizeOf($a)
    for ($n = 0; [Gamma]::EnumDisplayDevices([NullString]::Value, $n, [ref]$a, 0); $n++) {
        if ($a.DeviceName -eq $device) { break }
    }
    $m = New-Object Gamma+DISPLAY_DEVICE
    $m.cb = $a.cb
    [void][Gamma]::EnumDisplayDevices($device, 0, [ref]$m, 1)

    $hdc = [Gamma]::CreateDC($null, $device, $null, [IntPtr]::Zero)
    $w = [Win.Caps]::GetDeviceCaps($hdc, 118)
    $h = [Win.Caps]::GetDeviceCaps($hdc, 117)
    $hz = [Win.Caps]::GetDeviceCaps($hdc, 116)
    [void][Gamma]::DeleteDC($hdc)

    $name = "Unknown"; $port = "Unknown"; $size = "Unknown"; $year = "Unknown"
    foreach ($id in Get-CimInstance -Namespace root\wmi WmiMonitorID) {
        $key = ($id.InstanceName -replace '_\d+$', '').Replace('\', '#')
        if ($m.DeviceID -notlike "*$key*") { continue }
        $text = -join ($id.UserFriendlyName | Where-Object { $_ } | ForEach-Object { [char]$_ })
        if ($text) { $name = $text }
        $year = $id.YearOfManufacture
        $filter = { $_.InstanceName -eq $id.InstanceName }
        $c = Get-CimInstance -Namespace root\wmi WmiMonitorConnectionParams | Where-Object $filter
        if ($c) {
            $port = switch ([int64]$c.VideoOutputTechnology) {
                0 { "VGA" } 4 { "DVI" } 5 { "HDMI" } 10 { "DisplayPort" }
                11 { "Built-in" } 2147483648 { "Built-in" } default { "Other" }
            }
        }
        $b = Get-CimInstance -Namespace root\wmi WmiMonitorBasicDisplayParams | Where-Object $filter
        if ($b.MaxHorizontalImageSize) {
            $inch = [Math]::Sqrt([Math]::Pow($b.MaxHorizontalImageSize, 2) + [Math]::Pow($b.MaxVerticalImageSize, 2)) / 2.54
            $size = "{0:N0} inch (reported)" -f $inch
        }
    }
    $main = if ($a.StateFlags -band 4) { "Yes" } else { "No" }
    @("Name: $name", "Resolution: $w x $h at $hz Hz", "Connection: $port",
      "Size: $size", "Year made: $year", "Graphics: $($a.DeviceString)", "Main screen: $main") -join "`r`n"
}

$details = @{}
foreach ($d in $list) {
    try { $details[$d] = Get-Details $d } catch { $details[$d] = "No details available" }
}
$info = New-Object Windows.Forms.Label
$info.Height = 130
Add-Row "Info" $info

# name = minimum, default
$spec = [ordered]@{ Intensity = 0, 100; Red = 50, 75; Green = 50, 64; Blue = 50, 52 }
$sliders = @{}
foreach ($key in $spec.Keys) {
    $t = New-Object Windows.Forms.TrackBar
    $t.AutoSize = $false
    $t.Height = 40
    $t.Minimum = $spec[$key][0]
    $t.Maximum = 100
    $t.TickFrequency = 10
    $t.Value = $spec[$key][1]
    $sliders[$key] = $t
    Add-Row $key $t
}

# Shifts Red, Green and Blue together; the middle means no change
$master = New-Object Windows.Forms.TrackBar
$master.AutoSize = $false
$master.Height = 40
$master.Minimum = -50
$master.Maximum = 50
$master.TickFrequency = 10
Add-Row "All RGB" $master
$base = @{}
function Reset-Master {
    foreach ($c in "Red", "Green", "Blue") { $base[$c] = $sliders[$c].Value }
    $master.Value = 0
}

$file = Join-Path $PSScriptRoot "night-filter.json"
$state = @{}
foreach ($d in $list) { $state[$d] = @{ On = $false; Intensity = 100; Red = 75; Green = 64; Blue = 52 } }
$auto = New-Object Windows.Forms.CheckBox
$auto.Text = "Only during these hours"

# Time pickers in 15-minute steps
function New-TimeBox($default) {
    $box = New-Object Windows.Forms.ComboBox
    $box.DropDownStyle = "DropDownList"
    $box.FlatStyle = "Flat"
    $box.BackColor = [Drawing.Color]::FromArgb(55, 55, 55)
    $box.ForeColor = [Drawing.Color]::White
    $box.Width = 80
    foreach ($h in 0..23) { foreach ($min in 0, 15, 30, 45) { [void]$box.Items.Add(("{0:00}:{1:00}" -f $h, $min)) } }
    $box.SelectedItem = $default
    return $box
}
$from = New-TimeBox "18:00"
$to = New-TimeBox "06:00"
$both = New-Object Windows.Forms.CheckBox
$both.Text = "Change all external screens"

if (Test-Path $file) {
    try {
        $saved = Get-Content $file -Raw | ConvertFrom-Json
        foreach ($d in $list) {
            if ($saved.screens.$d) {
                foreach ($p in $saved.screens.$d.PSObject.Properties) { $state[$d][$p.Name] = $p.Value }
            }
        }
        $auto.Checked = $saved.auto
        if ($saved.from) { $from.SelectedItem = $saved.from }
        if ($saved.to) { $to.SelectedItem = $saved.to }
        $both.Checked = $saved.all
    } catch { }
}

$presets = [ordered]@{}
if ($saved.presets) {
    foreach ($p in $saved.presets.PSObject.Properties) { $presets[$p.Name] = $p.Value }
}
$script:pauseUntil = [datetime]::MinValue
$script:themeMode = if ($saved.theme) { $saved.theme } else { "System" }
$hotkeyBox = New-Object Windows.Forms.CheckBox
$hotkeyBox.Text = "Enable hotkeys"
$hotkeyBox.AutoSize = $true
$hotkeyBox.Checked = $saved.hotkeys -ne $false
# Brighten, Dim, On/off (Windows key codes including Ctrl, Alt, Shift)
$defaultKeys = 0x60021, 0x60022, 0x6004E
$combos = @($defaultKeys)
if ($saved.keys.Count -eq 3) { $combos = @($saved.keys | ForEach-Object { [int]$_ }) }

function Save-State { @{ auto = $auto.Checked; from = $from.SelectedItem; to = $to.SelectedItem; all = $both.Checked; screens = $state; presets = $presets; hotkeys = $hotkeyBox.Checked; theme = $script:themeMode; keys = $combos } | ConvertTo-Json -Depth 4 | Set-Content $file }

function Set-Screen($d) {
    $s = $state[$d]
    $now = Get-Date -Format "HH:mm"
    $start = $from.SelectedItem
    $end = $to.SelectedItem
    # A range such as 18:00 to 06:00 runs past midnight; equal times mean all day
    $inRange = if ($start -lt $end) { $now -ge $start -and $now -lt $end } else { $now -ge $start -or $now -lt $end }
    $active = $s.On -and (-not $auto.Checked -or $inRange) -and (Get-Date) -ge $script:pauseUntil
    $k = if ($active) { $s.Intensity / 100 } else { 0 }
    $rgb = foreach ($c in "Red", "Green", "Blue") { 1 - (1 - $s[$c] / 100) * $k }
    [void][Gamma]::Apply($d, $rgb[0], $rgb[1], $rgb[2])
}

# External screens = every screen except the primary one
$primary = [Windows.Forms.Screen]::PrimaryScreen.DeviceName
function Get-Targets {
    if ($both.Checked) { $list | Where-Object { $_ -ne $primary } }
    else { $list[$script:selected] }
}

function Update-Filter([bool]$on) {
    $script:pauseUntil = [datetime]::MinValue    # a manual change ends a pause
    foreach ($d in Get-Targets) {
        $state[$d].On = $on
        foreach ($key in $sliders.Keys) { $state[$d][$key] = $sliders[$key].Value }
        Set-Screen $d
    }
    Save-State
}

function Show-Values {
    $s = $state[$list[$script:selected]]
    $info.Text = $details[$list[$script:selected]]
    foreach ($btn in $screenButtons) {
        $btn.BackColor = if ($btn.Tag -eq $script:selected) { $accent } else { $grey }
        $btn.ForeColor = if ($btn.Tag -eq $script:selected) { [Drawing.Color]::White } else { $form.ForeColor }
    }
    foreach ($key in $sliders.Keys) { $sliders[$key].Value = $s[$key] }
    Reset-Master
}

foreach ($t in $sliders.Values) { $t.Add_Scroll({ Reset-Master; Update-Filter $true }) }
$master.Add_Scroll({
    foreach ($c in "Red", "Green", "Blue") {
        $sliders[$c].Value = [Math]::Min(100, [Math]::Max(50, $base[$c] + $master.Value))
    }
    Update-Filter $true
})

$actions = New-Object Windows.Forms.TableLayoutPanel
$actions.AutoSize = $true
$actions.ColumnCount = 3
$actions.Margin = New-Object Windows.Forms.Padding(0, 12, 0, 12)
$panel.Controls.Add($actions)
$panel.SetColumnSpan($actions, 2)

function Add-Button($text, $action) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text
    $b.Width = 130
    $b.Height = 34
    $b.Add_Click($action)
    $actions.Controls.Add($b)
}

# Presets: Intensity is set to 100, then the colour
function Set-Preset($r, $g, $b) {
    $sliders.Intensity.Value = 100
    $sliders.Red.Value = $r; $sliders.Green.Value = $g; $sliders.Blue.Value = $b
    Reset-Master
    Update-Filter $true
}

Add-Button "Reading" { Set-Preset 90 82 68 }
Add-Button "Night" { Set-Preset 75 64 52 }
Add-Button "Dim only" { Set-Preset 65 65 65 }
Add-Button "Apply" { Update-Filter $true }
Add-Button "Off" { Update-Filter $false }
Add-Button "To tray" { $form.Hide() }
Add-Button "All off" {
    foreach ($d in $list) { $state[$d].On = $false; Set-Screen $d }
    Save-State
}
Add-Button "Exit" { $script:exiting = $true; $form.Close() }

foreach ($box in $both, $auto) { $box.AutoSize = $true; $panel.Controls.Add($box); $panel.SetColumnSpan($box, 2) }

$times = New-Object Windows.Forms.FlowLayoutPanel
$times.AutoSize = $true
$times.WrapContents = $false
foreach ($item in @("From", $from), @("To", $to)) {
    $label = New-Object Windows.Forms.Label
    $label.Text = $item[0]
    $label.AutoSize = $true
    $label.Margin = New-Object Windows.Forms.Padding(3, 7, 3, 0)
    $times.Controls.Add($label)
    $times.Controls.Add($item[1])
    $item[1].Add_SelectedIndexChanged({
        foreach ($d in $list) { if ($state[$d].On) { Set-Screen $d } }
        Save-State
    })
}
$panel.Controls.Add($times)
$panel.SetColumnSpan($times, 2)
$both.Add_CheckedChanged({ Save-State })

# Start with Windows: a per-user registry entry, no admin rights needed
$runKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$launcher = Join-Path $PSScriptRoot "$appName.exe"
$boot = New-Object Windows.Forms.CheckBox
$boot.Text = "Start with Windows (in the tray)"
$boot.AutoSize = $true
$boot.Checked = [bool](Get-ItemProperty $runKey -Name MyssaNightFilter -ErrorAction SilentlyContinue)
$panel.Controls.Add($boot)
$panel.SetColumnSpan($boot, 2)
# Refresh an older startup entry so it points to the .exe
if ($boot.Checked) { Set-ItemProperty $runKey -Name MyssaNightFilter -Value "`"$launcher`" tray" }
$boot.Add_CheckedChanged({
    if ($boot.Checked) {
        Set-ItemProperty $runKey -Name MyssaNightFilter -Value "`"$launcher`" tray"
    } else {
        Remove-ItemProperty $runKey -Name MyssaNightFilter -ErrorAction SilentlyContinue
    }
})

$auto.Add_CheckedChanged({ foreach ($d in $list) { Set-Screen $d }; Save-State })

# Minimise to the tray; click the icon to bring it back
$notify = New-Object Windows.Forms.NotifyIcon
$notify.Icon = [Drawing.SystemIcons]::Application
$notify.Text = "Myssa Night Filter"
$iconFile = Join-Path $PSScriptRoot "myssa.ico"
if (Test-Path $iconFile) {
    $form.Icon = New-Object Drawing.Icon($iconFile)
    $notify.Icon = $form.Icon
}
$notify.Visible = $true
$menu = New-Object Windows.Forms.ContextMenuStrip
[void]$menu.Items.Add("Open", $null, { $form.Show(); $form.WindowState = "Normal"; $form.Activate() })
[void]$menu.Items.Add("Pause for 1 hour", $null, {
    $script:pauseUntil = (Get-Date).AddHours(1)
    foreach ($d in $list) { Set-Screen $d }
})
[void]$menu.Items.Add("Resume", $null, {
    $script:pauseUntil = [datetime]::MinValue
    foreach ($d in $list) { Set-Screen $d }
})
[void]$menu.Items.Add("Exit", $null, { $script:exiting = $true; $form.Close() })
$notify.ContextMenuStrip = $menu

# The X button keeps the app in the tray; Exit really quits
$script:exiting = $false
$form.Add_FormClosing({
    param($source, $e)
    if ($e.CloseReason -eq "UserClosing" -and -not $script:exiting) {
        $e.Cancel = $true
        $form.Hide()
    }
})
$notify.Add_MouseClick({ if ($_.Button -ne "Left") { return }; $form.Show(); $form.WindowState = "Normal"; $form.Activate() })
$form.Add_Resize({ if ($form.WindowState -eq "Minimized") { $form.Hide() } })

# Re-apply every 30 s (schedule, and after Windows resets colours)
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 30000
$timer.Add_Tick({ foreach ($d in $list) { if ($state[$d].On) { Set-Screen $d } } })
$timer.Start()

$hotkeyRow = New-Object Windows.Forms.FlowLayoutPanel
$hotkeyRow.AutoSize = $true
$hotkeyRow.WrapContents = $false
$hotkeyBox.Margin = New-Object Windows.Forms.Padding(3, 7, 12, 3)
$change = New-Object Windows.Forms.Button
$change.Text = "Change..."
$change.Width = 80
$change.Height = 30
$change.Add_Click({ Show-HotkeyDialog })
$hotkeyRow.Controls.Add($hotkeyBox)
$hotkeyRow.Controls.Add($change)
$keyList = New-Object Windows.Forms.Label
$keyList.AutoSize = $true
$keyList.Margin = New-Object Windows.Forms.Padding(8, 0, 0, 0)
$hotkeyRow.Controls.Add($keyList)
$panel.Controls.Add($hotkeyRow)
$panel.SetColumnSpan($hotkeyRow, 2)

function Format-Key([int]$value) {
    $k = [Windows.Forms.Keys]$value
    $parts = @()
    if ($value -band 0x20000) { $parts += "Ctrl" }
    if ($value -band 0x40000) { $parts += "Alt" }
    if ($value -band 0x10000) { $parts += "Shift" }
    $name = switch ($value -band 0xFFFF) {
        0x21 { "Page Up" } 0x22 { "Page Down" }
        default { ([Windows.Forms.Keys]$_).ToString() }
    }
    return ($parts + $name) -join " + "
}

function Show-KeyList {
    $keyList.Text = "Brighten: $(Format-Key $combos[0])`r`nDim: $(Format-Key $combos[1])`r`nOn / off: $(Format-Key $combos[2])"
}
Show-KeyList

function Show-HotkeyDialog {
    foreach ($id in 1, 2, 3) { $keys.Remove($id) }    # so presses reach the boxes
    $dlg = New-Object Windows.Forms.Form
    $dlg.Text = "Hotkeys"
    $dlg.FormBorderStyle = "FixedDialog"
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.StartPosition = "CenterParent"
    $dlg.ClientSize = New-Object Drawing.Size(360, 200)
    $dlg.BackColor = $form.BackColor
    $dlg.ForeColor = $form.ForeColor
    $hint = New-Object Windows.Forms.Label
    $hint.Text = "Click a box, then press Ctrl, Alt or Shift plus a key."
    $hint.SetBounds(20, 15, 330, 20)
    $dlg.Controls.Add($hint)

    $boxes = @()
    $names = "Brighten", "Dim", "On / off"
    for ($i = 0; $i -lt 3; $i++) {
        $label = New-Object Windows.Forms.Label
        $label.Text = $names[$i]
        $label.SetBounds(20, (48 + $i * 34), 80, 20)
        $box = New-Object Windows.Forms.TextBox
        $box.ReadOnly = $true
        $box.Tag = $i
        $box.BackColor = $grey
        $box.ForeColor = $form.ForeColor
        $box.Text = Format-Key $combos[$i]
        $box.SetBounds(110, (45 + $i * 34), 230, 24)
        $box.Add_KeyDown({
            $_.SuppressKeyPress = $true
            $code = [int]$_.KeyCode
            # Ignore a modifier pressed alone, or a key without a modifier
            if ($code -in 16, 17, 18 -or [int]$_.Modifiers -eq 0) { return }
            $value = [int]$_.KeyData
            if ($combos -contains $value) { return }    # already in use
            $combos[$this.Tag] = $value
            $this.Text = Format-Key $value
            Save-State
        })
        $dlg.Controls.Add($label)
        $dlg.Controls.Add($box)
        $boxes += $box
    }

    $reset = New-Object Windows.Forms.Button
    $reset.Text = "Defaults"
    $reset.SetBounds(110, 155, 110, 30)
    $reset.Add_Click({
        for ($i = 0; $i -lt 3; $i++) { $combos[$i] = $defaultKeys[$i]; $boxes[$i].Text = Format-Key $combos[$i] }
        Save-State
    })
    $done = New-Object Windows.Forms.Button
    $done.Text = "Done"
    $done.SetBounds(230, 155, 110, 30)
    $done.Add_Click({ $dlg.Close() })
    $dlg.Controls.Add($reset)
    $dlg.Controls.Add($done)
    Set-Dark $dlg
    $dlg.ActiveControl = $done
    [void]$dlg.ShowDialog($form)
    $dlg.Dispose()
    Show-KeyList
    Set-Hotkeys
}

# Your own named presets
$mine = New-Object Windows.Forms.FlowLayoutPanel
$mine.AutoSize = $true
$mine.WrapContents = $false
$nameBox = New-Object Windows.Forms.ComboBox
$nameBox.Width = 170
$nameBox.FlatStyle = "Flat"
$nameBox.BackColor = [Drawing.Color]::FromArgb(55, 55, 55)
$nameBox.ForeColor = [Drawing.Color]::White
$nameBox.Margin = New-Object Windows.Forms.Padding(3, 7, 3, 3)
foreach ($n in $presets.Keys) { [void]$nameBox.Items.Add($n) }
$mine.Controls.Add($nameBox)

# Picking a saved preset applies it
$nameBox.Add_SelectionChangeCommitted({
    $p = $presets[[string]$nameBox.SelectedItem]
    foreach ($key in $sliders.Keys) { $sliders[$key].Value = $p.$key }
    Reset-Master
    Update-Filter $true
})

foreach ($text in "Save", "Delete") {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text
    $b.Width = 68
    $b.Height = 30
    $mine.Controls.Add($b)
    $b.Add_Click({
        $n = $nameBox.Text.Trim()
        if (-not $n) { return }
        if ($this.Text -eq "Save") {
            $presets[$n] = @{ Intensity = $sliders.Intensity.Value; Red = $sliders.Red.Value
                              Green = $sliders.Green.Value; Blue = $sliders.Blue.Value }
            if (-not $nameBox.Items.Contains($n)) { [void]$nameBox.Items.Add($n) }
        } else {
            $presets.Remove($n)
            $nameBox.Items.Remove($n)
            $nameBox.Text = ""
        }
        Save-State
    })
}
Add-Row "My presets" $mine

# The built-in tick marks are always dark, so hide them and draw white ones
foreach ($t in @($sliders.Values) + $master) {
    $t.TickStyle = "None"
    $t.Height = 28
    $t.Margin = New-Object Windows.Forms.Padding(0, 4, 0, 12)
}
$paintTicks = {
    param($source, $e)
    foreach ($t in @($sliders.Values) + $master) {
        $steps = ($t.Maximum - $t.Minimum) / $t.TickFrequency
        for ($i = 0; $i -le $steps; $i++) {
            $x = $t.Left + 13 + [int](($t.Width - 27) * $i / $steps)
            $e.Graphics.FillRectangle((New-Object Drawing.SolidBrush($form.ForeColor)), $x, $t.Bottom + 2, 1, 4)
        }
    }
}

# Theme choice (shown on the Settings page)
$themeRow = New-Object Windows.Forms.FlowLayoutPanel
$themeRow.AutoSize = $true
$themeRow.WrapContents = $false
foreach ($mode in "System", "Light", "Dark") {
    $b = New-Object Windows.Forms.Button
    $b.Text = $mode
    $b.Size = New-Object Drawing.Size(104, 32)
    $b.Add_Click({ $script:themeMode = $this.Text; Apply-Theme; Save-State })
    $themeRow.Controls.Add($b)
}
Add-Row "Theme" $themeRow

# Footer: version, company, website and license
function Add-Footer($text, $target) {
    $label = New-Object Windows.Forms.LinkLabel
    $label.Text = $text
    $label.AutoSize = $true
    $label.LinkColor = [Drawing.Color]::FromArgb(110, 180, 255)
    $label.ActiveLinkColor = [Drawing.Color]::White
    if ($target) {
        $label.Tag = $target
        $label.Add_LinkClicked({ Start-Process $this.Tag })
    } else {
        $label.LinkArea = New-Object Windows.Forms.LinkArea(0, 0)
    }
    $label.Anchor = "None"    # centre it across both columns
    $panel.Controls.Add($label)
    $panel.SetColumnSpan($label, 2)
}
# Space between the last checkbox and the footer
$gap = New-Object Windows.Forms.Panel
$gap.Size = New-Object Drawing.Size(1, 14)
$panel.Controls.Add($gap)
$panel.SetColumnSpan($gap, 2)
if ($meta) {
    Add-Footer "Version $($meta.version)  |  $([char]0x00A9) 2026 $($meta.company)" $null
    if ($meta.website) { Add-Footer ($meta.website -replace '^https?://', '') $meta.website }
}
$license = Join-Path $PSScriptRoot "LICENSE.txt"
if (Test-Path $license) { Add-Footer $(if ($meta.license) { "$($meta.license) License" } else { "License" }) $license }

# Dark theme
$accent = [Drawing.Color]::FromArgb(0, 95, 170)
$grey = [Drawing.Color]::FromArgb(55, 55, 55)
$form.BackColor = [Drawing.Color]::FromArgb(30, 30, 30)
$form.ForeColor = [Drawing.Color]::White
# Clip a control to a rounded rectangle; $r is the corner radius
function Set-Round($control, $r) {
    $d = $r * 2
    $right = $control.Width - $d
    $bottom = $control.Height - $d
    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $path.AddArc(0, 0, $d, $d, 180, 90)
    $path.AddArc($right, 0, $d, $d, 270, 90)
    $path.AddArc($right, $bottom, $d, $d, 0, 90)
    $path.AddArc(0, $bottom, $d, $d, 90, 90)
    $path.CloseFigure()
    $control.Region = New-Object Drawing.Region($path)
}

function Set-Dark($parent) {
    foreach ($c in $parent.Controls) {
        if ($c -is [Windows.Forms.Button]) {
            $c.FlatStyle = "Flat"
            $c.FlatAppearance.BorderSize = 0
            $c.BackColor = $grey
            Set-Round $c 8
        }
        Set-Dark $c
    }
}
Set-Dark $form

# Sidebar layout: display buttons on top, one page per menu item
function New-Grid {
    $g = New-Object Windows.Forms.TableLayoutPanel
    $g.ColumnCount = 2
    $g.AutoSize = $true
    $g.AutoSizeMode = "GrowAndShrink"    # without this a grid stays at least 100 px tall
    $g.MinimumSize = New-Object Drawing.Size(420, 0)
    $form.Controls.Add($g)
    return $g
}
function Move-To($page, $control) {
    if ($rows[$control]) {
        $page.Controls.Add($rows[$control])
        $page.Controls.Add($control)
    } else {
        $page.Controls.Add($control)
        $page.SetColumnSpan($control, 2)
    }
}

$header = New-Grid
Move-To $header $screens

$layout = [ordered]@{
    "Filter"   = @($sliders.Intensity, $sliders.Red, $sliders.Green, $sliders.Blue, $master, $actions, $both, $mine)
    "Displays" = @($identify, $info)
    "Schedule" = @($auto, $times)
    "Hotkeys"  = @($hotkeyRow)
    "Settings" = @($themeRow, $boot)
    "About"    = @($panel.Controls | Where-Object { $_ -is [Windows.Forms.LinkLabel] })
}
$pages = @{}
foreach ($name in $layout.Keys) {
    $pages[$name] = New-Grid
    foreach ($control in $layout[$name]) { Move-To $pages[$name] $control }
}
foreach ($link in $layout["About"]) { $link.Anchor = "Left" }
$pages["Filter"].Add_Paint($paintTicks)
$form.Controls.Remove($panel)

$nav = New-Object Windows.Forms.FlowLayoutPanel
$nav.FlowDirection = "TopDown"
$nav.Dock = "Left"
$nav.Width = 140
$nav.Padding = New-Object Windows.Forms.Padding(8, 16, 8, 8)
$nav.BackColor = [Drawing.Color]::FromArgb(22, 22, 22)
$form.Controls.Add($nav)

function Show-Page($name) {
    foreach ($key in $pages.Keys) { $pages[$key].Visible = ($key -eq $name) }
    $script:currentPage = $name
    foreach ($b in $nav.Controls) {
        $b.BackColor = if ($b.Text -eq $name) { $accent } else { $nav.BackColor }
        $b.ForeColor = if ($b.Text -eq $name) { [Drawing.Color]::White } else { $form.ForeColor }
    }
}
foreach ($name in $layout.Keys) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $name
    $b.Size = New-Object Drawing.Size(122, 36)
    $b.FlatStyle = "Flat"
    $b.FlatAppearance.BorderSize = 0
    $b.TextAlign = "MiddleLeft"
    $b.Padding = New-Object Windows.Forms.Padding(14, 0, 0, 0)    # space left of the text
    Set-Round $b 8
    $b.Add_Click({ Show-Page $this.Text })
    $nav.Controls.Add($b)
}

# Fit the window to the largest page (measured before any page is hidden)
$header.Location = New-Object Drawing.Point(164, 20)
$header.Size = $header.PreferredSize
$top = $header.Bottom + 12
$width = $header.PreferredSize.Width
$height = 280    # enough for the menu
foreach ($page in $pages.Values) {
    $page.Location = New-Object Drawing.Point(164, $top)
    $width = [Math]::Max($width, $page.PreferredSize.Width)
    $height = [Math]::Max($height, $top + $page.PreferredSize.Height + 20)
}
$form.ClientSize = New-Object Drawing.Size((164 + $width + 24), $height)
Show-Page "Filter"

# Dark title bar
Add-Type -Name Dwm -Namespace Win -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
$yes = 1
[void][Win.Dwm]::DwmSetWindowAttribute($form.Handle, 20, [ref]$yes, 4)

Show-Values

function Test-Dark {
    if ($script:themeMode -ne "System") { return $script:themeMode -eq "Dark" }
    $key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
    return (Get-ItemProperty $key -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0
}

function Set-Colors($parent) {
    foreach ($c in $parent.Controls) {
        if ($c -is [Windows.Forms.Button] -or $c -is [Windows.Forms.ComboBox]) {
            $c.BackColor = $script:grey
            $c.ForeColor = $form.ForeColor
        } elseif ($c -is [Windows.Forms.TrackBar]) {
            $c.BackColor = $form.BackColor
        } elseif ($c -is [Windows.Forms.LinkLabel]) {
            $c.LinkColor = $script:link
            $c.ActiveLinkColor = $form.ForeColor
        }
        Set-Colors $c
    }
}

function Apply-Theme {
    $script:isDark = Test-Dark
    # window, menu, button and link colours as grey levels or RGB
    if ($script:isDark) { $bg = 30; $side = 22; $btn = 55; $fg = 255; $script:link = [Drawing.Color]::FromArgb(110, 180, 255) }
    else { $bg = 248; $side = 232; $btn = 218; $fg = 25; $script:link = [Drawing.Color]::FromArgb(0, 85, 160) }
    $script:grey = [Drawing.Color]::FromArgb($btn, $btn, $btn)
    $form.BackColor = [Drawing.Color]::FromArgb($bg, $bg, $bg)
    $form.ForeColor = [Drawing.Color]::FromArgb($fg, $fg, $fg)
    $nav.BackColor = [Drawing.Color]::FromArgb($side, $side, $side)
    Set-Colors $form

    # highlight the selected theme, screen and page
    foreach ($b in @($themeRow.Controls) + $screenButtons) {
        $on = ($b.Text -eq $script:themeMode) -or ($b.Tag -is [int] -and $b.Tag -eq $script:selected)
        if ($on) { $b.BackColor = $accent; $b.ForeColor = [Drawing.Color]::White }
    }
    Show-Page $script:currentPage

    $title = [int]$script:isDark
    [void][Win.Dwm]::DwmSetWindowAttribute($form.Handle, 20, [ref]$title, 4)
    $form.Refresh()
}
Apply-Theme
# Follow Windows when it switches theme
foreach ($d in $list) { if ($state[$d].On) { Set-Screen $d } }

# Windows applies the launcher's "hidden" setting to the first ShowWindow call,
# so use that call up here and let the form appear normally
Add-Type -Name User32 -Namespace Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd, int cmd);'
[void][Win.User32]::ShowWindow($form.Handle, 0)

# Global hotkeys (Ctrl+Alt), applied to all external screens
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @"
using System;
using System.Windows.Forms;
using System.Runtime.InteropServices;

public class HotKeys : NativeWindow {
    public event Action<int> Pressed;
    public event Action ThemeChanged;
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hwnd, int id, uint mods, uint key);
    public HotKeys() { CreateHandle(new CreateParams()); }
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    public bool Add(int id, uint mods, uint key) { return RegisterHotKey(Handle, id, mods, key); }
    public void Remove(int id) { UnregisterHotKey(Handle, id); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x312 && Pressed != null) Pressed((int)m.WParam);
        // WM_SETTINGCHANGE with "ImmersiveColorSet" means the Windows theme changed
        if (m.Msg == 0x1A && ThemeChanged != null && Marshal.PtrToStringAuto(m.LParam) == "ImmersiveColorSet") ThemeChanged();
        base.WndProc(ref m);
    }
}
"@

$keys = New-Object HotKeys
# Follow Windows when it switches theme (no polling)
$keys.add_ThemeChanged({ if ((Test-Dark) -ne $script:isDark) { Apply-Theme } })
$keys.add_Pressed({
    param($id)
    $targets = @($list | Where-Object { $_ -ne $primary })
    $anyOn = @($targets | Where-Object { $state[$_].On }).Count -gt 0
    $script:pauseUntil = [datetime]::MinValue
    foreach ($d in $targets) {
        if ($id -eq 3) { $state[$d].On = -not $anyOn }
        else {
            $step = if ($id -eq 1) { 5 } else { -5 }
            foreach ($c in "Red", "Green", "Blue") {
                $state[$d][$c] = [Math]::Min(100, [Math]::Max(50, $state[$d][$c] + $step))
            }
            $state[$d].On = $true
        }
        Set-Screen $d
    }
    Show-Values
    Save-State
})
# 1 = brighten, 2 = dim, 3 = on/off
function Set-Hotkeys {
    foreach ($id in 1, 2, 3) { $keys.Remove($id) }
    if (-not $hotkeyBox.Checked) { return }
    $failed = @()
    for ($i = 0; $i -lt 3; $i++) {
        $v = $combos[$i]
        # Windows numbers the modifiers differently: Alt 1, Ctrl 2, Shift 4
        $mods = 0
        if ($v -band 0x40000) { $mods += 1 }
        if ($v -band 0x20000) { $mods += 2 }
        if ($v -band 0x10000) { $mods += 4 }
        if (-not $keys.Add($i + 1, $mods, $v -band 0xFFFF)) { $failed += Format-Key $v }
    }
    if ($failed) {
        $notify.ShowBalloonTip(5000, $appName, "Used by another app: $($failed -join ', ')", "Warning")
    }
}
$hotkeyBox.Add_CheckedChanged({ Set-Hotkeys; Save-State })
Set-Hotkeys

$context = New-Object Windows.Forms.ApplicationContext
$form.Add_FormClosed({ $context.ExitThread() })
if (-not $Tray) { $form.Show() }
[Windows.Forms.Application]::Run($context)

# Restore normal colours on exit
$timer.Stop()
$notify.Dispose()
foreach ($d in $list) { [void][Gamma]::Apply($d, 1, 1, 1) }

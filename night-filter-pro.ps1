param([switch]$Tray)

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
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false

$panel = New-Object Windows.Forms.TableLayoutPanel
$panel.AutoSize = $true
$panel.ColumnCount = 2
$panel.Location = New-Object Drawing.Point(24, 20)
$form.Controls.Add($panel)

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
$auto.Text = "Only from 18:00 to 06:00"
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
        $both.Checked = $saved.all
    } catch { }
}

function Save-State { @{ auto = $auto.Checked; all = $both.Checked; screens = $state } | ConvertTo-Json -Depth 4 | Set-Content $file }

function Set-Screen($d) {
    $s = $state[$d]
    $hour = (Get-Date).Hour
    $active = $s.On -and (-not $auto.Checked -or $hour -ge 18 -or $hour -lt 6)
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
$both.Add_CheckedChanged({ Save-State })

# Start with Windows: a per-user registry entry, no admin rights needed
$runKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$launcher = Join-Path $PSScriptRoot "Myssa Night Filter.exe"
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

# Size the window to its content, with equal margins (must run before $form.Handle)
$size = $panel.PreferredSize
$form.ClientSize = New-Object Drawing.Size(($size.Width + 48), ($size.Height + 40))

# Dark title bar
Add-Type -Name Dwm -Namespace Win -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
$yes = 1
[void][Win.Dwm]::DwmSetWindowAttribute($form.Handle, 20, [ref]$yes, 4)

Show-Values
foreach ($d in $list) { if ($state[$d].On) { Set-Screen $d } }

# Windows applies the launcher's "hidden" setting to the first ShowWindow call,
# so use that call up here and let the form appear normally
Add-Type -Name User32 -Namespace Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd, int cmd);'
[void][Win.User32]::ShowWindow($form.Handle, 0)

$context = New-Object Windows.Forms.ApplicationContext
$form.Add_FormClosed({ $context.ExitThread() })
if (-not $Tray) { $form.Show() }
[Windows.Forms.Application]::Run($context)

# Restore normal colours on exit
$timer.Stop()
$notify.Dispose()
foreach ($d in $list) { [void][Gamma]::Apply($d, 1, 1, 1) }
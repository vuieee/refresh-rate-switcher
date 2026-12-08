<#
  Refresh Rate Switcher
  ---------------------
  Switches your primary display between two refresh rates depending on power:
    Plugged in  -> highest supported rate (e.g. 165 Hz)
    On battery  -> 60 Hz (or lowest supported rate)
  and shows a notification each time it switches.

  Usage:
    .\RefreshRateSwitcher.ps1            Opens the settings window (or double-click Open Settings.bat)
    .\RefreshRateSwitcher.ps1 -Daemon    Runs silently in the tray (this is what startup uses)

  Keep these files together in a permanent folder (e.g. C:\Tools\RefreshRateSwitcher\):
    RefreshRateSwitcher.ps1
    Open Settings.bat                 one-click launcher for the settings window
    RefreshRateSwitcher-white.ico     tray / Start Menu icon on a dark Windows theme
    RefreshRateSwitcher-black.ico     tray / Start Menu icon on a light theme, and the window icon
    SymbolsNerdFont-Regular.ttf       icon font for the settings window (loaded privately, no install)
  The Start Menu and Startup shortcuts point to them. The tray icon switches between
  white and black automatically when you change Windows' light/dark mode. If an .ico is
  missing a default system icon is used; if the font is missing the window falls back
  to an installed Nerd Font, or to plain text labels.
#>
param([switch]$Daemon)

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# ---------------------------------------------------------------------------
# Native display helper (ChangeDisplaySettingsEx)
# ---------------------------------------------------------------------------
if (-not ('DisplayHelper' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class DisplayHelper
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);

    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    static extern int ChangeDisplaySettingsEx(string deviceName, ref DEVMODE devMode, IntPtr hwnd, int flags, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();

    [DllImport("shell32.dll")]
    public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string appId);
    
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, int Msg, IntPtr wParam, IntPtr lParam);


    static DEVMODE NewMode()
    {
        DEVMODE dm = new DEVMODE();
        dm.dmDeviceName = new string(' ', 32);
        dm.dmFormName = new string(' ', 32);
        dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        return dm;
    }

    public static int GetRefreshRate()
    {
        DEVMODE dm = NewMode();
        if (!EnumDisplaySettings(null, -1, ref dm)) return 0;
        return dm.dmDisplayFrequency;
    }

    public static int[] SupportedRates()
    {
        DEVMODE cur = NewMode();
        if (!EnumDisplaySettings(null, -1, ref cur)) return new int[0];
        List<int> rates = new List<int>();
        DEVMODE dm = NewMode();
        int i = 0;
        while (EnumDisplaySettings(null, i, ref dm))
        {
            if (dm.dmPelsWidth == cur.dmPelsWidth &&
                dm.dmPelsHeight == cur.dmPelsHeight &&
                dm.dmBitsPerPel == cur.dmBitsPerPel &&
                dm.dmDisplayFrequency > 1 &&
                !rates.Contains(dm.dmDisplayFrequency))
            {
                rates.Add(dm.dmDisplayFrequency);
            }
            i++;
        }
        rates.Sort();
        return rates.ToArray();
    }

    // 0 = success, anything else is a DISP_CHANGE_* error code
    public static int SetRefreshRate(int hz)
    {
        DEVMODE dm = NewMode();
        if (!EnumDisplaySettings(null, -1, ref dm)) return -100;
        if (dm.dmDisplayFrequency == hz) return 0;
        dm.dmDisplayFrequency = hz;
        dm.dmFields |= 0x400000; // DM_DISPLAYFREQUENCY
        int test = ChangeDisplaySettingsEx(null, ref dm, IntPtr.Zero, 2, IntPtr.Zero); // CDS_TEST
        if (test != 0) return test;
        return ChangeDisplaySettingsEx(null, ref dm, IntPtr.Zero, 1, IntPtr.Zero);     // CDS_UPDATEREGISTRY
    }
}
'@
}

# ---------------------------------------------------------------------------
# Paths / config
# ---------------------------------------------------------------------------
$AppName       = 'Refresh Rate Switcher'
$ScriptPath    = $PSCommandPath
$ConfigDir     = Join-Path $env:APPDATA 'RefreshRateSwitcher'
$ConfigPath    = Join-Path $ConfigDir 'config.json'
$StartupLink   = Join-Path ([Environment]::GetFolderPath('Startup')) 'Refresh Rate Switcher.lnk'
$StartMenuLink = Join-Path ([Environment]::GetFolderPath('Programs')) 'Refresh Rate Switcher.lnk'
$BaseArgs      = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`""
$PowerShellExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$MutexName     = 'Local\RefreshRateSwitcher.Daemon'
$ExitEventName = 'Local\RefreshRateSwitcher.Exit'
$IconWhite     = Join-Path (Split-Path $ScriptPath) 'RefreshRateSwitcher-white.ico'   # for dark taskbar / Start
$IconBlack     = Join-Path (Split-Path $ScriptPath) 'RefreshRateSwitcher-black.ico'   # for light taskbar / Start, title bar

function Get-DefaultRates {
    $rates = @([DisplayHelper]::SupportedRates())
    if ($rates.Count -gt 0) {
        $max = [int]($rates | Measure-Object -Maximum).Maximum
        $min = [int]($rates | Measure-Object -Minimum).Minimum
        $bat = if ($rates -contains 60) { 60 } else { $min }
        return @{ AcHz = $max; BatteryHz = $bat }
    }
    $cur = [DisplayHelper]::GetRefreshRate()
    $fallback = if ($cur -gt 1) { [int]$cur } else { 60 }
    return @{ AcHz = $fallback; BatteryHz = $fallback }
}

function Get-Config {
    $cfg = [ordered]@{ AcHz = $null; BatteryHz = $null; Notifications = $true }
    if (Test-Path $ConfigPath) {
        try {
            $j = Get-Content $ConfigPath -Raw | ConvertFrom-Json
            foreach ($k in @($cfg.Keys)) { if ($null -ne $j.$k) { $cfg[$k] = $j.$k } }
        } catch { }
    }
    if ($null -eq $cfg.AcHz -or $null -eq $cfg.BatteryHz) {
        $defaults = Get-DefaultRates
        if ($null -eq $cfg.AcHz)      { $cfg.AcHz      = $defaults.AcHz }
        if ($null -eq $cfg.BatteryHz) { $cfg.BatteryHz = $defaults.BatteryHz }
    }
    [pscustomobject]$cfg
}

function Save-Config($cfg) {
    New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
    $cfg | ConvertTo-Json | Set-Content -Path $ConfigPath -Encoding UTF8
}

function Test-OnBattery {
    [System.Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -eq 'Offline'
}

function Set-PowerProfile($cfg) {
    $battery = Test-OnBattery
    $hz      = if ($battery) { [int]$cfg.BatteryHz } else { [int]$cfg.AcHz }
    $before  = [DisplayHelper]::GetRefreshRate()
    $code    = [DisplayHelper]::SetRefreshRate($hz)
    if ($code -eq 0) {
        $msg = if ($battery) { "Battery Mode: ${hz}Hz Applied" } else { "Plugged-in: ${hz}Hz Restored" }
    } else {
        $msg = "Couldn't switch to ${hz}Hz (error $code)"
    }
    [pscustomobject]@{ Message = $msg; Changed = ($before -ne $hz); Ok = ($code -eq 0) }
}

function Set-Shortcut($link, $arguments, $description) {
    $w = New-Object -ComObject WScript.Shell
    $s = $w.CreateShortcut($link)
    $s.TargetPath       = $PowerShellExe
    $s.Arguments        = $arguments
    $s.WorkingDirectory = Split-Path $ScriptPath
    $s.WindowStyle      = 7
    $s.Description      = $description
    $ico = Get-IconFile 'auto'
    $s.IconLocation     = if ($ico) { "$ico,0" } else { "$env:SystemRoot\System32\DisplaySwitch.exe,0" }
    $s.Save()
}

# True when Windows (taskbar / Start) is using the light theme
function Test-LightTheme {
    try {
        (Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name SystemUsesLightTheme) -eq 1
    } catch { $false }
}

# Picks the icon file: 'white', 'black', or 'auto' (black on a light theme, white on a dark one). $null if missing.
function Get-IconFile([string]$variant = 'auto') {
    if ($variant -eq 'auto') { $variant = if (Test-LightTheme) { 'black' } else { 'white' } }
    $p = if ($variant -eq 'black') { $IconBlack } else { $IconWhite }
    if (Test-Path $p) { $p } else { $null }
}

# Loads an icon from the script's folder; falls back to a system icon if the file is missing
function Get-AppIcon($size = $null, [string]$variant = 'auto') {
    $p = Get-IconFile $variant
    if ($p) {
        try {
            if ($size) { return New-Object System.Drawing.Icon($p, $size) }
            return New-Object System.Drawing.Icon($p)
        } catch { }
    }
    [System.Drawing.SystemIcons]::Application
}

# Re-creates existing shortcuts so they pick up the current icon (e.g. after a theme change)
function Update-Shortcuts {
    try {
        if (Test-Path $StartMenuLink) { Set-Shortcut $StartMenuLink $BaseArgs 'Refresh Rate Switcher settings' }
        if (Test-Path $StartupLink)   { Set-Shortcut $StartupLink "$BaseArgs -Daemon" 'Auto-switch refresh rate on power change' }
    } catch { }
}

# ===========================================================================
# DAEMON MODE: tray icon, watches power state, switches refresh rate
# ===========================================================================
if ($Daemon) {
    $created = $false
    $mutex = New-Object System.Threading.Mutex($true, $MutexName, [ref]$created)
    if (-not $created) { exit }   # already running

    $exitEvt = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::ManualReset, $ExitEventName)
    [void]$exitEvt.Reset()

    $tray = New-Object System.Windows.Forms.NotifyIcon
    $tray.Icon    = Get-AppIcon ([System.Windows.Forms.SystemInformation]::SmallIconSize)
    $tray.Text    = $AppName
    $tray.Visible = $true

    $timer = New-Object System.Windows.Forms.Timer

    function Stop-Daemon {
        $timer.Stop()
        $tray.Visible = $false
        $tray.Dispose()
        [System.Windows.Forms.Application]::ExitThread()
    }

    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    [void]$menu.Items.Add('Open settings', $null, { Start-Process $PowerShellExe -ArgumentList $BaseArgs -WindowStyle Hidden })
    [void]$menu.Items.Add('Exit', $null, { Stop-Daemon })
    $tray.ContextMenuStrip = $menu

    $script:lastState = $null
    $script:lastLight = $null
    $timer.Interval = 4000   # short delay on first run so the display is ready after logon
    $timer.Add_Tick({
        try {
            if ($exitEvt.WaitOne(0)) { Stop-Daemon; return }

            # keep the tray icon (and shortcuts) matching the Windows light/dark theme
            $light = Test-LightTheme
            if ($light -ne $script:lastLight) {
                if ($null -ne $script:lastLight) { Update-Shortcuts }
                $script:lastLight = $light
                $tray.Icon = Get-AppIcon ([System.Windows.Forms.SystemInformation]::SmallIconSize)
            }

            $state = Test-OnBattery
            if ($script:lastState -ne $state) {
                $first = ($null -eq $script:lastState)
                $script:lastState = $state
                $cfg = Get-Config
                $r = Set-PowerProfile $cfg
                if ($cfg.Notifications -and ($r.Changed -or -not $first -or -not $r.Ok)) {
                    $tray.ShowBalloonTip(3000, $AppName, $r.Message, 'Info')
                }
            }
            $timer.Interval = 2000
        } catch { }
    })
    $timer.Start()

    [System.Windows.Forms.Application]::Run()

    try { $mutex.ReleaseMutex() } catch { }
    exit
}

# ===========================================================================
# GUI MODE: settings window
# ===========================================================================
function Test-DaemonRunning {
    $m = $null
    if ([System.Threading.Mutex]::TryOpenExisting($MutexName, [ref]$m)) { $m.Dispose(); return $true }
    return $false
}

function Stop-DaemonFromGui {
    $e = $null
    if ([System.Threading.EventWaitHandle]::TryOpenExisting($ExitEventName, [ref]$e)) {
        [void]$e.Set()
        $e.Dispose()
    }
}

[void][DisplayHelper]::SetProcessDPIAware()
[void][DisplayHelper]::SetCurrentProcessExplicitAppUserModelID('RefreshRateSwitcher.Settings')
[System.Windows.Forms.Application]::EnableVisualStyles()

# Refresh any existing shortcuts so they pick up the current icon
Update-Shortcuts

$cfg   = Get-Config
$rates = @([DisplayHelper]::SupportedRates())

# Icon font: uses SymbolsNerdFont-Regular.ttf next to the script (loaded privately, nothing to install).
# If that file is missing, any installed Nerd Font is used. If neither exists, the GUI is text-only.
$FontPath = Join-Path (Split-Path $ScriptPath) 'SymbolsNerdFont-Regular.ttf'
$script:PrivateFonts = $null
function Get-IconFont([single]$size) {
    if (Test-Path $FontPath) {
        try {
            if (-not $script:PrivateFonts) {
                $script:PrivateFonts = New-Object System.Drawing.Text.PrivateFontCollection
                $script:PrivateFonts.AddFontFile($FontPath)
            }
            return New-Object System.Drawing.Font($script:PrivateFonts.Families[0], $size, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point)
        } catch { }
    }
    try {
        $fam = (New-Object System.Drawing.Text.InstalledFontCollection).Families |
               Where-Object { $_.Name -match 'Nerd Font|\sNF[MP]?(\s|$)' } | Select-Object -First 1
        if ($fam) { return New-Object System.Drawing.Font($fam, $size, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Point) }
    } catch { }
    return $null
}

function New-Label($text, $x, $y, $w = 320, $h = 30) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = [System.Drawing.Point]::new($x, $y)
    $l.Size = [System.Drawing.Size]::new($w, $h)
    $l.TextAlign = 'MiddleLeft'      # centred vertically in a tall box, so nothing gets clipped
    $l.AutoEllipsis = $false
    $l
}

function New-RateCombo($x, $y, [int]$value) {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.DropDownStyle = 'DropDownList'
    $c.Location = [System.Drawing.Point]::new($x, $y)
    $c.Size = [System.Drawing.Size]::new(90, 26)
    $items = @($rates) + $value | Sort-Object -Unique
    foreach ($i in $items) { [void]$c.Items.Add([int]$i) }
    $c.SelectedItem = $value
    $c
}

function New-Check($text, $x, $y, $checked) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $text
    $c.Location = [System.Drawing.Point]::new($x, $y)
    $c.Size = [System.Drawing.Size]::new(340, 30)
    $c.Checked = $checked
    $c
}

$form = New-Object System.Windows.Forms.Form
$form.Text                = $AppName
$form.Font                = New-Object System.Drawing.Font('Segoe UI', 9.5)
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode       = 'Dpi'
$form.ClientSize          = [System.Drawing.Size]::new(400, 380)
$form.FormBorderStyle     = 'FixedDialog'
$form.MaximizeBox         = $false
$form.StartPosition       = 'CenterScreen'
$iconSmall = Get-AppIcon ([System.Drawing.Size]::new(16, 16)) 'black'
$iconBig   = Get-AppIcon ([System.Drawing.Size]::new(32, 32)) 'auto'

$form.Icon = $iconSmall
$form.Add_Shown({
    [void][DisplayHelper]::SendMessage($form.Handle, 0x0080, [IntPtr]0, $iconSmall.Handle) # ICON_SMALL (title bar)
    [void][DisplayHelper]::SendMessage($form.Handle, 0x0080, [IntPtr]1, $iconBig.Handle)   # ICON_BIG (taskbar)
})


# --- Nerd Font icons (battery / plug / refresh). Text-only layout if no icon font is available ---
$iconFont  = Get-IconFont 15
$hasIcons  = ($null -ne $iconFont)
$G_Plug    = [string][char]0xF1E6   # nf-fa-plug
$G_Batt    = [string][char]0xF240   # nf-fa-battery_full
$G_Refresh = [string][char]0xF021   # nf-fa-refresh
$tx = if ($hasIcons) { 54 } else { 20 }   # where text starts (icons sit at x = 20)

function New-IconLabel($glyph, $x, $y) {
    $l = New-Label $glyph $x $y 30 32
    if ($hasIcons) {
        $l.Font = $iconFont
        $l.UseCompatibleTextRendering = $true   # required for fonts loaded from a file
        $l.TextAlign = 'MiddleCenter'
    } else {
        $l.Text = ''
        $l.Visible = $false
    }
    $l
}

$semibold = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)

# header: [state icon] Plugged in      [refresh icon] 165 Hz
$icoState = New-IconLabel $G_Plug 20 12
$lblState = New-Label '' $tx 13 130
$lblState.Font = $semibold
$icoRate  = New-IconLabel $G_Refresh 200 12
$lblRate  = New-Label '' (200 + $tx - 20) 13 110
$lblRate.Font = $semibold
$lblDaemon = New-Label '' 20 46 360

# rate pickers (icon, label and combo share one centre line per row)
$icoAc  = New-IconLabel $G_Plug 20 83
$lblAc  = New-Label 'Plugged in'  $tx 84 100
$cmbAc  = New-RateCombo 160 85 ([int]$cfg.AcHz)
$lblAcH = New-Label 'Hz' 258 84 40

$icoBat  = New-IconLabel $G_Batt 20 118
$lblBat  = New-Label 'On battery' $tx 119 100
$cmbBat  = New-RateCombo 160 120 ([int]$cfg.BatteryHz)
$lblBatH = New-Label 'Hz' 258 119 40

$chkStartup   = New-Check 'Run at startup'            20 165 (Test-Path $StartupLink)
$chkStartMenu = New-Check 'Show in Start Menu'        20 195 (Test-Path $StartMenuLink)
$chkNotify    = New-Check 'Show notifications'        20 225 ([bool]$cfg.Notifications)

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = 'Save && Apply now'
$btnSave.Location = [System.Drawing.Point]::new(20, 275)
$btnSave.Size = [System.Drawing.Size]::new(172, 40)
$btnSave.UseCompatibleTextRendering = $false

$btnToggle = New-Object System.Windows.Forms.Button
$btnToggle.Location = [System.Drawing.Point]::new(208, 275)
$btnToggle.Size = [System.Drawing.Size]::new(172, 40)

$lblResult = New-Label '' 20 326 360 44
$lblResult.TextAlign = 'TopLeft'
$lblResult.ForeColor = [System.Drawing.Color]::DimGray

$form.Controls.AddRange(@(
    $icoState, $lblState, $icoRate, $lblRate, $lblDaemon,
    $icoAc, $lblAc, $cmbAc, $lblAcH, $icoBat, $lblBat, $cmbBat, $lblBatH,
    $chkStartup, $chkStartMenu, $chkNotify, $btnSave, $btnToggle, $lblResult
))

function Save-FromUi {
    $c = [pscustomobject]@{
        AcHz          = [int]$cmbAc.SelectedItem
        BatteryHz     = [int]$cmbBat.SelectedItem
        Notifications = $chkNotify.Checked
    }
    Save-Config $c
    $c
}

$btnSave.Add_Click({
    $c = Save-FromUi
    $r = Set-PowerProfile $c
    $lblResult.Text = $r.Message
})

$chkNotify.Add_Click({ [void](Save-FromUi) })

$chkStartup.Add_Click({
    try {
        if ($chkStartup.Checked) {
            Set-Shortcut $StartupLink "$BaseArgs -Daemon" 'Auto-switch refresh rate on power change'
            $lblResult.Text = 'Will run automatically at sign-in.'
        } else {
            Remove-Item $StartupLink -ErrorAction SilentlyContinue
            $lblResult.Text = 'Startup disabled.'
        }
    } catch { $lblResult.Text = "Error: $($_.Exception.Message)" }
})

$chkStartMenu.Add_Click({
    try {
        if ($chkStartMenu.Checked) {
            Set-Shortcut $StartMenuLink $BaseArgs 'Refresh Rate Switcher settings'
            $lblResult.Text = 'Added to Start Menu (search "Refresh Rate Switcher").'
        } else {
            Remove-Item $StartMenuLink -ErrorAction SilentlyContinue
            $lblResult.Text = 'Removed from Start Menu.'
        }
    } catch { $lblResult.Text = "Error: $($_.Exception.Message)" }
})

$btnToggle.Add_Click({
    if (Test-DaemonRunning) {
        Stop-DaemonFromGui
        $lblResult.Text = 'Stopping auto-switching...'
    } else {
        [void](Save-FromUi)
        Start-Process $PowerShellExe -ArgumentList "$BaseArgs -Daemon" -WindowStyle Hidden
        $lblResult.Text = 'Starting auto-switching...'
    }
})

$refreshUi = {
    if (Test-OnBattery) {
        $icoState.Text = $G_Batt; $lblState.Text = 'On battery'
    } else {
        $icoState.Text = $G_Plug; $lblState.Text = 'Plugged in'
    }
    $lblRate.Text = "$([DisplayHelper]::GetRefreshRate()) Hz"
    if (Test-DaemonRunning) {
        $lblDaemon.Text = 'Auto-switching: running (tray)'
        $btnToggle.Text = 'Stop auto-switching'
    } else {
        $lblDaemon.Text = 'Auto-switching: not running'
        $btnToggle.Text = 'Start auto-switching'
    }
}
$ui = New-Object System.Windows.Forms.Timer
$ui.Interval = 1500
$ui.Add_Tick($refreshUi)
& $refreshUi
$ui.Start()

[void]$form.ShowDialog()
$ui.Stop()
$ui.Dispose()
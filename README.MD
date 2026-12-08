# Refresh Rate Switcher

> [!IMPORTANT]
> ## Read first
>
> **1. Windows only (primary display).** This utility uses PowerShell, Windows Forms, and native `user32.dll` display APIs (`ChangeDisplaySettingsEx`). It manages the refresh rate of your **primary display** only.
>
> **2. Keep the folder in place.** Startup and Start Menu shortcuts point directly to `RefreshRateSwitcher.ps1` in its current location. Extract or clone all files into a permanent folder before enabling **Run at startup** or **Show in Start Menu**.

A lightweight Windows tray utility that automatically switches your primary display's refresh rate between plugged-in and battery power. It runs natively without third-party runtimes and stores settings locally as JSON.

![Refresh Rate Switcher settings window](screenshot.png)

## Included

- Automatic refresh rate switching whenever power switches between AC and battery.
- First-run defaults based on your display's highest supported rate (plugged in) and `60 Hz` or lowest supported rate (on battery).
- Silent system tray daemon with optional Windows balloon notifications on switch.
- Automatic light/dark tray and shortcut icon switching to match your Windows theme.
- Settings window for choosing rates, managing Startup and Start Menu shortcuts, and starting or stopping the tray daemon.

## Requirements

- Windows 10 or Windows 11 (uses built-in Windows PowerShell 5.1+ and .NET WinForms).
- A primary display that supports multiple refresh rates at its current resolution and color depth.

## Setup and run

1. Extract or clone this repository into a permanent folder (for example, `C:\Tools\refresh-rate-switcher\`).
2. Double-click **`Open Settings.bat`** to open the settings window.
3. Choose your **Plugged in** and **On battery** refresh rates, check **Run at startup** (and **Show in Start Menu** if desired), then click **Save & Apply now** and **Start auto-switching**.

If you downloaded the files as a `.zip` and Windows blocks the script, right-click `RefreshRateSwitcher.ps1` -> **Properties** -> check **Unblock** -> **OK**, or run:

```
powershell -NoProfile -Command "Unblock-File .\RefreshRateSwitcher.ps1"
```

To launch manually from PowerShell without changing your system execution policy:

```
powershell -NoProfile -ExecutionPolicy Bypass -File .\RefreshRateSwitcher.ps1
```

To launch the tray daemon directly:

```
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File .\RefreshRateSwitcher.ps1 -Daemon
```

Configuration is stored in `%APPDATA%\RefreshRateSwitcher\config.json`.

## Layout

```
RefreshRateSwitcher.ps1         main script (settings window and -Daemon tray mode)
Open Settings.bat               one-click launcher bypassing PowerShell execution policy
RefreshRateSwitcher-white.ico   tray and Start Menu icon for dark Windows themes
RefreshRateSwitcher-black.ico   tray and Start Menu icon for light themes and window title bar
SymbolsNerdFont-Regular.ttf     bundled icon font loaded privately in memory (optional)
screenshot.png                  settings window preview
README.md                       documentation
LICENSE                         MIT License
```

## License

This project is licensed under the [MIT License](LICENSE).

The settings window uses `SymbolsNerdFont-Regular.ttf` from [Nerd Fonts](https://www.nerdfonts.com/), licensed under the SIL Open Font License 1.1. If the font file is removed, the interface falls back to an installed Nerd Font or plain text labels.

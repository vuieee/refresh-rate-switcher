# Refresh Rate Switcher

A lightweight Windows tray utility that automatically switches your primary display's refresh rate when you plug in or unplug your laptop—no external runtimes or background bloat required.

<!-- Replace with your screenshot file -->
![Refresh Rate Switcher settings window](screenshot.png)

## Features

- **Automatic power-based switching:** Uses your preferred high refresh rate when plugged in and saves battery when unplugged.
- **System tray daemon:** Runs quietly in the background with optional toast notifications on switch.
- **Theme-aware tray icon:** Automatically switches between light and dark icons to match your Windows taskbar theme.
- **Zero-install dependencies:** Uses native Windows APIs via PowerShell and loads the bundled icon font privately in memory.

## 3-Step Setup

1. **Download to a permanent folder**  
   Clone this repo or download the ZIP and extract all files together into a permanent folder (for example, `C:\Tools\RefreshRateSwitcher\`).  
   *(Keep the files together—Start Menu and Startup shortcuts point directly to this folder.)*
2. **Open Settings**  
   Double-click **`Open Settings.bat`**.
3. **Configure & enable**  
   Pick your **Plugged in** and **On battery** refresh rates, check **Run at startup** (and **Show in Start Menu** if desired), then click **Save & Apply now** and **Start auto-switching**.

## Running Without Execution Policy Blocks

Windows blocks `.ps1` scripts by default if your PowerShell Execution Policy is restricted.

- **`Open Settings.bat`** (and the Startup / Start Menu shortcuts created by the app) already launch PowerShell with `-ExecutionPolicy Bypass`, so double-clicking **`Open Settings.bat`** works out of the box.
- If you downloaded the files as a `.zip` and Windows warns about an untrusted file (*Mark of the Web*), right-click `RefreshRateSwitcher.ps1` → **Properties** → check **Unblock** → **OK** (or run `Unblock-File .\RefreshRateSwitcher.ps1` in PowerShell).
- To launch manually from PowerShell:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\RefreshRateSwitcher.ps1
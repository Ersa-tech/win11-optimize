# win11-optimize

Windows 11 optimization, debloat, and AI-removal script. A modular, idempotent PowerShell setup for a fresh **Windows 11** PC. It applies the same kind of work you would do by hand after a clean install: remove consumer bloat, turn off ads and extras, install a lean app set with winget, tune Ethernet, and put the machine on a high-performance plan.

The script is generic. There are no hardcoded usernames, machine IDs, email addresses, MAC addresses, serial numbers, or personal folder paths. Edit the JSON files in `config\` before you run it.

It is safe to re-run. Use `-WhatIf` first.

## What it does

With no module switches (or with `-All`), `setup.ps1` runs the **core** modules:

| Module | Switch | What it does |
| --- | --- | --- |
| Debloat | `-Debloat` | Removes the Appx packages in `config\bloat.json` for all users and deprovisions them for new users. Also uninstalls the Copilot desktop app if winget sees it. Leaves Store, Photos, Terminal, Xbox / Game Bar, WebView2, and Defender alone. |
| Privacy | `-Privacy` | Diagnostic data to Required; Copilot / Recall / Widgets / Spotlight / tips / ads / activity history off; location denied; advertising ID and inking personalization off; telemetry scheduled tasks disabled; idle services disabled or set to Manual. |
| Apps | `-Apps` | Installs the winget packages in `config\apps.json`. Optionally maps Print Screen to ShareX, starts Everything in the tray, and points Ctrl+Shift+Esc at System Informer (IFEO). Removes built-in Snipping Tool / Notepad / Calculator / Movies & TV / Groove only if the replacement actually installed. |
| Chrome | `-Chrome` | Writes 26 Chrome policies that turn off Gemini / on-device AI extras, promotions, Privacy Sandbox, Lens overlay, and background mode, and turns Memory Saver on. **Chrome updates stay enabled.** Deletes the on-device model folder if it exists. |
| Network | `-Network` | Prefers a Realtek Ethernet adapter if one is present, otherwise the first connected physical Ethernet adapter. Turns off EEE / Green Ethernet / power saving / interrupt moderation / flow control when the driver exposes those properties, prevents Windows from powering the NIC off, and sets DNS to Cloudflare (IPv4 + IPv6). |
| Performance | `-Performance` | Ultimate Performance power plan (falls back to High performance), Hardware-Accelerated GPU Scheduling, Game Mode on with Game DVR / background capture off, Storage Sense monthly (temp files and Recycle Bin, never Downloads), system-managed pagefile, TRIM on C:, Enhance pointer precision off. |

Opt-in modules (never run unless you pass the switch):

| Module | Switch | What it does |
| --- | --- | --- |
| Remove Edge | `-RemoveEdge` | Uninstalls Microsoft Edge, blocks it from coming back, **keeps WebView2 and the EdgeUpdate service**. |
| OneDrive | `-RemoveOneDrive` | Copies Desktop / Documents / Pictures out of OneDrive into the local profile folders, then uninstalls OneDrive. |
| VB-Cable | `-VBCable` | Downloads the official VB-Audio package and runs the vendor installer. Donationware; this repo does not ship the driver. A reboot is required. |
| Updates | `-Updates` | Defender signatures, `winget upgrade --all`, Windows Update for **software only** (no drivers), and a Microsoft Store update scan. |

## Warnings

- **Create a backup or at least let the script make a restore point.** That is the first thing it does, unless you pass `-SkipRestorePoint`.
- **`-RemoveEdge` is destructive.** Some Windows components still expect Edge. WebView2 is kept so apps that embed it keep working. This is opt-in on purpose.
- **Chrome will show “Managed by your organization”.** That is normal for machine-wide policies. The script does not disable Chrome or Google Update.
- **Restart when you are done.** HAGS, some Appx removals, VB-Cable, and occasional driver changes need a reboot.
- **Print Spooler is disabled** in the default `config\services-tasks.json`. Printers will not work until you re-enable the `Spooler` service or run `undo.ps1 -Services`.
- **Location is denied** and SysMain is disabled when C: looks like an SSD. Change those in config or undo if you need them.
- Review `config\*.json` before the first run, especially the app list and the bloat list.
- This script does **not** flash a BIOS, install motherboard chipset packages, or pin a GPU driver version. Those steps are machine-specific.
- You must set default apps yourself in Windows 11 (Chrome, mpv, NanaZip, ImageGlass, Notepad++).

## Usage

Open PowerShell and run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd path\to\win-setup-script

# Dry run (no changes)
.\setup.ps1 -WhatIf

# Core modules (debloat, privacy, apps, Chrome, network, performance)
.\setup.ps1

# Only some modules
.\setup.ps1 -Debloat -Privacy
.\setup.ps1 -Apps -Chrome

# Opt-in modules
.\setup.ps1 -RemoveEdge
.\setup.ps1 -VBCable
.\setup.ps1 -Updates

# Everything core + Edge removal
.\setup.ps1 -All -RemoveEdge
```

The script re-launches itself as Administrator if needed, creates a restore point, and appends to `%PUBLIC%\win-setup-script.log` (override with `-LogPath`).

## Undo

`undo.ps1` reverses the things that can reasonably be reversed: policy values, the System Informer IFEO hook, Everything’s Run key, service start types, named telemetry tasks, DNS (back to DHCP), the Balanced power plan, HAGS, and the Edge reinstall block.

It does **not** reinstall Edge, OneDrive, Appx packages, or winget apps, and it does not reset every NIC advanced property (those are driver-specific).

```powershell
.\undo.ps1 -WhatIf
.\undo.ps1
.\undo.ps1 -Policies -Chrome -Ifeo
```

## Config

| File | Purpose |
| --- | --- |
| `config\apps.json` | winget package IDs, ShareX / Everything / System Informer hooks, built-in app replacements |
| `config\bloat.json` | Appx names or wildcards to remove, plus packages that must never be removed |
| `config\chrome-policies.json` | Chrome policy values |
| `config\network.json` | DNS servers, preferred adapter pattern, NIC advanced properties |
| `config\services-tasks.json` | Services and scheduled tasks |
| `config\vbcable.json` | Official VB-Cable download URL |

## Requirements

- Windows 11 (Home or Pro). Most of it should also work on Windows 10, untested.
- Administrator approval (the script self-elevates).
- Internet access and winget (`App Installer` from the Microsoft Store) for the Apps / Updates / VB-Cable modules.

## License

MIT. See [LICENSE](LICENSE).

# Forza Pre-Launch & Xbox Environment Checker

English | [繁體中文](README_zh-TW.md)

![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011%20(64--bit)-0078D6?logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![UI](https://img.shields.io/badge/UI-WPF%20Dark%20Mode-18181B)

A standalone bilingual (Traditional Chinese / English) Windows utility designed to run local anti-cheat cleanliness checks and **Xbox / Gaming Services environment diagnostics** before launching **Forza Horizon 6** via Steam (`steam://rungameid/2483190`), with integrated support for Microsoft's official repair tool (`https://aka.ms/GamingRepairTool`).

---

## 1. Project Overview

`Forza-Preflight-Checker` packages the original PowerShell pre-launch script into a self-contained, portable Windows project featuring a double-clickable Batch launcher (`Launch.bat`), a dark-mode WPF interactive GUI, a headless CLI check mode (`-CheckOnly`), daily execution and error logs (`Logs/`), and built-in Xbox Live / Gaming Services health diagnostics.

This tool performs only legitimate local pre-flight and read-only compatibility checks to help players prevent launch failures, sign-in errors, or accidental online risks caused by leftover tools, kernel drivers, injected modules, or broken Xbox services.

---

## 2. Features

1. **Five-Stage System & Xbox Environment Scan**:
   - **Stage 1 — Kernel Driver Check**: Inspects running Windows kernel drivers (`Win32_SystemDriver`) for `dbk64`, `dbk32`, `cedriver`, and `cheatengine`, which require a full Windows reboot to unload.
   - **Stage 2 — Process & Mod-Host Game Check**: Inspects running processes (name, executable path, command line, and main window title) against 22 blocked tool/debugger/script keywords (`cheatengine`, `cheat engine`, `wemod`, `cptntrainer`, `trainer`, `injector`, `modmenu`, `fling`, `plitch`, `aurora`, `x64dbg`, `x32dbg`, `processhacker`, `systeminformer`, `reclass`, `artmoney`, `frostymodmanager`, `openiv`, `savegarage`, `rampage`, `vgamepad`, `autohotkey`) and mod-host games (`gta5`, `gta6`, `playgtav`, `rdr2`, `reddeadredemption2`, `needforspeedunbound`, `needforspeedheat`).
   - **Stage 3 — Loaded Module Check**: Inspects loaded process modules for `.asi` files, non-system-root `dinput8.dll` proxy DLLs (dynamically checked against `$env:SystemRoot`), and blocked mod DLLs (`kerosene`, `menyoo`, `vicehook`, `scripthook`, `cptntrainer`, `rampage`).
   - **Stage 4 — Background Service Check**: Scans running `Win32_Service` instances against blocked service keywords (`wemod`, `cheat`, `trainer`, `plitch`, `aurora`, `dbk`).
   - **Stage 5 — Xbox Environment Detection & Official Repair Integration (Skippable)**:
     - Inspects 5 Windows services: `GamingServices`, `GamingServicesNet`, `XblAuthManager`, `XblGameSave`, and `XboxNetApiSvc` (properly distinguishing healthy demand-start `Manual`/`Stopped` services from `Disabled` or missing services).
     - Inspects 5 Appx packages: `Microsoft.GamingServices`, `Microsoft.XboxIdentityProvider`, and `Microsoft.Xbox.TCUI` (essential), plus `Microsoft.GamingApp` and `Microsoft.XboxGamingOverlay` (optional).
     - Integrates Microsoft's official **Gaming Services Repair Tool (`https://aka.ms/GamingRepairTool`)** modal dialog and support guide (`https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`).
     - **Skippable Xbox Check**: Users can check **Skip Xbox Check** in the main window, click **Skip Check** in the repair dialog, or pass `-SkipXboxCheck` via CLI (Stages 1–4 anti-cheat cleanliness checks always remain active).
2. **Dark-Mode WPF GUI & Risk Management**:
   - Provides **Close Selected**, **Close All Risks** (graceful window close first, force-stop on timeout), and **Rescan** actions.
   - Automatically counts down 3 seconds to launch Forza Horizon 6 via Steam when anti-cheat and Xbox checks are clean (or when anti-cheat passes and Xbox check is skipped; cancellable anytime).
   - Enables native Windows 11 dark title bar via DWM API.
3. **Xbox Diagnostics & Repair Dialog**:
   - Displays live status of all 10 Xbox components and provides user-triggered options: download & run `GamingRepairTool.exe` after verifying its Microsoft Authenticode signature, open `https://aka.ms/GamingRepairTool` in the browser, launch the Xbox App (`xbox://`), or click **Skip Check**.
4. **Automatic Logging & Ancestor Self-Exclusion**:
   - Excludes self and up to 2 ancestor PIDs to prevent false positives from launcher command lines or folder names.
   - Saves bilingual `[中文]` / `[EN]` logs inside `Logs/`.

---

## 3. Requirements

- **Operating System**: Windows 10 or Windows 11 (64-bit)
- **PowerShell**: Windows PowerShell 5.1 (built into Windows)
- **.NET Framework / WPF**: Built-in Windows assemblies (`PresentationFramework`, `PresentationCore`, `WindowsBase`, `System.Windows.Forms`)
- **Game Client**: Steam installed with Forza Horizon 6 (Steam App ID: `2483190`)
- **Internet Connection (Optional)**: Only required if you manually click to download or open `https://aka.ms/GamingRepairTool`
- **Zero Third-Party Dependencies**: No external PowerShell modules required

---

## 4. Installation

This project is fully portable and requires no installer:
1. Place the entire `Forza-Preflight-Checker` folder anywhere on a local drive (paths with spaces and parentheses are supported, e.g., `D:\MyProject_Coding\Forza-Preflight-Checker\`).
2. Keep `Launch.bat` and `Check-Before-Forza.ps1` in the same directory.
3. No registry keys, background services, or global PowerShell settings are modified.

---

## 5. Quick Start

1. Open the project folder `D:\MyProject_Coding\Forza-Preflight-Checker\`.
2. Double-click **`Launch.bat`**.
3. The dark-mode GUI opens automatically and runs all 5 scan stages:
   - **All Green**: Counts down 3 seconds (by default) and launches Forza Horizon 6 via Steam.
   - **Blocking Risks Found**: Disables the launch button until flagged processes/services are closed (or Windows is rebooted for kernel drivers) and you click **Rescan**.
   - **Xbox Environment Warnings**: Pauses auto-launch with an amber banner; click **Xbox Repair** to troubleshoot, check **Skip Xbox Check** to bypass Stage 5, or click **Launch Game** manually (Xbox warnings never hard-block manual launch).

---

## 6. How to Use

### Interactive GUI Mode (Default)
Double-click `Launch.bat` or run it from Command Prompt:
```bat
Launch.bat
```
- **Cancel Auto-Launch**: Click **Cancel Auto-Launch** on the banner or uncheck **Auto-launch when clean**.
- **Resolve Flagged Items**: Select a row and click **Close Selected**, or click **Close All Risks** for all closable processes.
- **Skip Xbox Check**: Check **Skip Xbox Check** on the main window if you prefer to bypass Stage 5 Xbox / Gaming Services detection (Stages 1–4 anti-cheat checks still run).
- **Xbox Diagnostics & Repair**: Click **Xbox Repair** to inspect all 10 Xbox services/packages and choose from:
  1. **Download & Run Tool**: Downloads `GamingRepairTool.exe` from `https://aka.ms/GamingRepairTool` to `%TEMP%`, **verifies its Microsoft Authenticode signature**, and launches it (triggers a Windows UAC prompt).
  2. **Open URL**: Opens `https://aka.ms/GamingRepairTool` in your default browser (official support guide: `https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`).
  3. **Open Xbox App**: Launches `xbox://` if `Microsoft.GamingApp` is installed and displays the built-in repair path.
  4. **Skip Check**: Enables skipping Xbox auto-checks and closes the repair dialog (uncheck anytime to resume).

### CLI Parameters (Advanced)
`Launch.bat` forwards all arguments to `Check-Before-Forza.ps1`:
- `Launch.bat -SkipXboxCheck`: Opens the GUI with Stage 5 Xbox / Gaming Services detection skipped by default (Stages 1–4 anti-cheat checks still run).
- `Launch.bat -CheckOnly`: Runs headless CLI scan, writes bilingual output and logs without opening the GUI or launching the game (Exit codes: `0` clean, `2` blocking items found, `1` error). Can be combined with `-SkipXboxCheck` (`Launch.bat -CheckOnly -SkipXboxCheck`).
- `Launch.bat -NoAutoLaunch`: Opens the GUI with auto-launch countdown unchecked.
- `Launch.bat -KeepConsole`: Keeps the backing console window visible while the GUI is open.

---

## 7. Project Structure

```text
Forza-Preflight-Checker/
│
├── Check-Before-Forza.ps1   # Main bilingual checker script & dark-mode WPF GUI (UTF-8 BOM)
├── Launch.bat               # Double-click Windows Batch launcher (UTF-8 without BOM, CRLF)
├── README.md                # English documentation (this file)
├── README_zh-TW.md          # Traditional Chinese documentation
├── .gitignore               # Git ignore rules (excludes Logs/*.log, temp & OS files)
└── Logs/                    # Log directory (tracked via .gitkeep; *.log files ignored)
    └── .gitkeep
```

---

## 8. PowerShell Execution Policy

Windows default PowerShell execution policies (such as `Restricted`) often block running `.ps1` scripts directly.
`Launch.bat` invokes PowerShell for a single session using:
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
```
- `-ExecutionPolicy Bypass` applies **only to that single PowerShell process** and never permanently modifies Windows Registry or system-wide ExecutionPolicy settings.
- `-NoProfile` prevents personal PowerShell profile scripts from interfering with checks.
- `-Sta` guarantees Single-Threaded Apartment execution required by WPF dialogs.

---

## 9. Troubleshooting

1. **A kernel driver (e.g., `dbk64`, `cedriver`) still appears after closing the app?**
   - Kernel drivers cannot be unloaded by closing user-mode apps. Save your work and perform a full **Restart** (not Shutdown with Fast Startup).
2. **Closing a flagged process fails with permission denied?**
   - Some tray utilities (such as `WeMod`) run elevated. Exit them directly from the system tray icon or via Task Manager.
3. **Scan stats warn that the running driver list could not be read?**
   - WMI/CIM driver enumeration may be restricted under the current session; verify the WMI service or run elevated if needed.
4. **Xbox environment warnings or Xbox Live sign-in / cloud save issues?**
   - Click **Xbox Repair** to open the diagnostic center and run Microsoft's official tool (`https://aka.ms/GamingRepairTool`, support article: `https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`) to repair `GamingServices` and `XboxIdentityProvider`.
   - Note: `XblAuthManager`, `XblGameSave`, `XboxNetApiSvc`, and `GamingServicesNet` are normally `Manual` demand-start services (`Stopped` while idle is healthy); warnings only trigger if missing or `Disabled`.
   - If you want to bypass Xbox checks, check **Skip Xbox Check** in the GUI or run `Launch.bat -SkipXboxCheck` (anti-cheat checks remain active; Xbox warnings also never hard-block manual launch).
5. **Garbled Chinese characters in console output?**
   - Ensure `Check-Before-Forza.ps1` stays **UTF-8 with BOM** and `Launch.bat` stays **UTF-8 without BOM** with CRLF line endings. `Launch.bat` temporarily sets code page `65001` and restores the previous code page upon exit.

---

## 10. Error Handling

- **Exit Code Specification**:
  - `0`: Environment checks passed (or game launched via Steam URI).
  - `1`: Fatal runtime error, invalid CLI argument, or missing `Check-Before-Forza.ps1`.
  - `2`: Unresolved blocking risk item(s) or kernel driver(s) detected (launch blocked).
- **Missing Script Guard**: If `Check-Before-Forza.ps1` is missing beside `Launch.bat`, the launcher displays a bilingual error with the expected path and exits with code `1`.
- **Authenticode Signature Verification**: After downloading `GamingRepairTool.exe` from `https://aka.ms/GamingRepairTool`, the script verifies via `Get-AuthenticodeSignature` that the signature is `Valid` and signed by `Microsoft` before launching; otherwise the file is deleted and execution is aborted.

---

## 11. Logs

All logs are stored inside the project-relative `Logs/` folder (`$PSScriptRoot\Logs`) and excluded from Git commits via `.gitignore`:
- `Logs/Forza-Preflight_YYYY-MM-DD.log`: Daily bilingual session logs covering scan timestamps, statistics, Xbox check results, and user-initiated actions.
- `Logs/Check-Before-Forza-Error.log`: Dedicated log for runtime errors and exceptions.

---

## 12. Safety

- **No Forced Elevation**: The script does not require administrator privileges (`#Requires -RunAsAdministrator` is not used).
- **No Persistent System Changes**: Does not alter the Windows Registry, system-wide ExecutionPolicy, or install software silently.
- **Explicit User Confirmation**: Terminating processes, launching the game via Steam, and downloading/running `https://aka.ms/GamingRepairTool` only happen on explicit user action (and `GamingRepairTool.exe` undergoes Microsoft Authenticode signature verification plus standard Windows UAC confirmation).
- **Purely Local Read-Only Pre-Flight**: Does not hook, patch, or bypass any game or anti-cheat mechanism.

---

## 13. License

The software license for this project is pending confirmation by the project owner and will be specified here once finalized.

# Forza Pre-Launch & Xbox Environment Checker

English | [Traditional Chinese](README_zh-TW.md) | [Project home](../../README.md)

![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011%20(64--bit)-0078D6?logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![UI](https://img.shields.io/badge/UI-WPF%20Dark%20Mode-18181B)

A standalone Windows pre-launch utility that performs heuristic checks of selected live system activity and **Xbox / Gaming Services environment diagnostics** before playing **Forza Horizon 6** across multiple platforms (**Steam**, **Xbox / Microsoft Store**, or **any other launcher / custom executable / shortcut**), with integrated support for Microsoft's official repair tool (`https://aka.ms/GamingRepairTool`).

---

## 1. Project Overview

`Forza-Preflight-Checker` packages local pre-flight checks into a modular, portable Windows tool featuring a double-clickable Batch launcher (`Launch.bat`), a modern dark-mode WPF GUI with non-blocking async scanning, a headless CLI check mode (`-CheckOnly`), daily execution and error logs (`Logs/`), multi-platform launch support, and Xbox Live / Gaming Services health diagnostics.

This tool provides local pre-flight checks to help identify known indicators of leftover tools, running drivers, loaded modules, or Xbox service issues that may affect launching or online play.

**Scope and limitations:** The scan uses a configured set of heuristic indicators. It does not verify Forza game-file integrity and is not Forza's official anti-cheat. A clean result means only that this scan found no configured indicators; it cannot guarantee that all mods or prohibited tools are absent. Legitimate software may also be flagged.

**Player-reported example (not official confirmation):** A player reported receiving an FH6 enforcement warning after forgetting to close `FateInjector.exe`, which they had used with another single-player game. The screenshot confirms a Forza warning dated 2026-12-04, but does not state its cause; it cannot prove that this process triggered it. This checker includes `injector` as a process keyword and will typically flag a running process named `FateInjector.exe`. Before launching FH6, fully exit modding or injection tools used for other games, including background or system-tray processes.

![Forza enforcement warning dated 2026-12-04; the notice does not specify a cause](../screenshots/forza-warning-id-mosaic.png)

---

## 2. Key Features

1. **Five-Stage System & Xbox Environment Scan**:
   - **Stage 1 — Kernel Driver Check**: Inspects running Windows kernel drivers (`Win32_SystemDriver`) for `dbk64`, `dbk32`, `cedriver`, and `cheatengine`, which require a full Windows reboot to unload.
   - **Stage 2 — Process & Mod-Host Game Check**: Inspects running processes (name, executable path, command line, and main window title) against 22 blocked tool/debugger/script keywords (`cheatengine`, `cheat engine`, `wemod`, `cptntrainer`, `trainer`, `injector`, `modmenu`, `fling`, `plitch`, `aurora`, `x64dbg`, `x32dbg`, `processhacker`, `systeminformer`, `reclass`, `artmoney`, `frostymodmanager`, `openiv`, `savegarage`, `rampage`, `vgamepad`, `autohotkey`) and mod-host games (`gta5`, `gta6`, `playgtav`, `rdr2`, `reddeadredemption2`, `needforspeedunbound`, `needforspeedheat`).
   - **Stage 3 — Loaded Module Check**: Inspects loaded process modules for `.asi` files, non-system-root `dinput8.dll` proxy DLLs (dynamically checked against `$env:SystemRoot`), and blocked mod DLLs (`kerosene`, `menyoo`, `vicehook`, `scripthook`, `cptntrainer`, `rampage`).
   - **Stage 4 — Background Service Check**: Scans running `Win32_Service` instances against blocked service keywords (`wemod`, `cheat`, `trainer`, `plitch`, `aurora`, `dbk`).
   - **Stage 5 — Xbox Environment Detection & Official Repair Integration (Skippable)**:
     - Inspects 5 Windows services: `GamingServices`, `GamingServicesNet`, `XblAuthManager`, `XblGameSave`, and `XboxNetApiSvc` (properly distinguishing healthy demand-start `Manual`/`Stopped` services from `Disabled` or missing services).
     - Inspects 5 Appx packages: `Microsoft.GamingServices`, `Microsoft.XboxIdentityProvider`, and `Microsoft.Xbox.TCUI` (essential), plus `Microsoft.GamingApp` and `Microsoft.XboxGamingOverlay` (optional).
     - Integrates Microsoft's official **Gaming Services Repair Tool (`https://aka.ms/GamingRepairTool`)** and support guide (`https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`).
     - Skippable via the **Skip** option in the main window or `-SkipXboxCheck` on the command line (Stages 1–4 local risk checks still run).
2. **Modern Dark-Mode UI & Responsive UX**:
   - **Non-Blocking Async Scanning & Live 5-Stage Stepper**: Runs scans on a background Runspace with a live 5-stage progress card strip and slim progress bar so the window stays responsive.
   - **Color-Coded Severity Badges & Category Filter Pills**: Visual status pills (`Critical`, `Blocked`, `Warning`) and instant filter tabs (**All**, **Blocking**, **Xbox**).
   - **Context-Sensitive Actions, Right-Click Menu & Keyboard Shortcuts**: Selecting a row updates the action button (`End Process`, `Open Services`, `Xbox Repair`, or `Reboot Info`), supports double-click and right-click context actions (including **Open File Location** and **Copy Details**), plus `F5` (Rescan), `Delete` (End Process), and `Ctrl+C` (Copy Item).
   - **One-Click Diagnostic Export**: Copy a clean diagnostic report to the clipboard via **Copy Report**, or open `Logs/` directly via **Logs**.
3. **Automatic System-Language Detection (Strict Single-Language UI & Logs)**:
   - Automatically detects your Windows display language on startup (Chinese systems render purely in Traditional Chinese; non-Chinese systems render purely in English).
   - Every window, dark modal confirmation dialog, console line, and log entry strictly uses a single language without mixing two languages together.
4. **No Unattended Auto-Launch (Explicit Confirmation Required)**:
   - The checker **never auto-launches the game on a countdown timer**.
   - Once checks pass, you can either click **Close** and start the game manually from any launcher, or click **Launch Game** and explicitly press **OK** in the confirmation dialog to launch.
5. **Multi-Platform Launch Support**:
   - **Auto-detect installed platform**: Automatically checks for an installed Microsoft Store / Xbox Forza Horizon 6 package, a local Steam `appmanifest_2483190.acf` manifest, or a saved custom shortcut/executable.
   - **Steam**: Launches via `steam://rungameid/2483190` after verifying that the Steam client is installed.
   - **Xbox / Microsoft Store**: Launches the detected Microsoft Store / Game Pass package directly via `shell:AppsFolder`, or opens the Xbox App (`xbox://`) if the Store package is not directly detected.
   - **Custom shortcut or executable (Other platforms)**: Lets you browse for any `.exe` game binary, `.lnk` shortcut, or `.url` launcher shortcut (such as Epic Games, Battle.net, or custom desktop shortcuts) and remembers your choice locally in `user-settings.json`.

---

## 3. Requirements

- **Operating System**: Windows 10 or Windows 11 (64-bit)
- **PowerShell**: Windows PowerShell 5.1 (built into Windows)
- **.NET Framework / WPF**: Built-in Windows WPF assemblies
- **Game Platform**: Works with Steam, Xbox / Microsoft Store, or any custom game executable / launcher shortcut
- **Internet Connection**: Required by the one-click bootstrapper to check for and download the latest Release; manual downloads can run offline. Internet is also required to download or open `https://aka.ms/GamingRepairTool`.

---

## 4. Installation

This project is fully portable and requires no installer:
1. Place the `Forza-Preflight-Checker` folder anywhere on a local drive (paths with spaces and parentheses are supported).
2. Keep `Launch.bat`, `Check-Before-Forza.ps1`, and the `src/` folder in the same directory.
3. No registry keys, background services, or global PowerShell settings are modified.

### One-click remote launch

The bootstrapper script itself is fetched from `main`; it queries GitHub for the latest published stable Release, downloads that tagged source to `%LOCALAPPDATA%`, and runs it locally. This is required because the checker uses multiple relative PowerShell modules and XAML files. A published Release is required.

```powershell
$bootstrapperPath = Join-Path $env:TEMP 'OneClick.ps1'
Invoke-WebRequest -UseBasicParsing `
  'https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1' `
  -OutFile $bootstrapperPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrapperPath
```

The bootstrapper preserves `Logs/` and `user-settings.json`, and removes obsolete files recorded in its install manifest; unrelated files are left untouched. It deletes its download folder after each run, and removes marked interrupted-download folders older than two days on the next run. Review the bootstrapper before running it; these commands download and execute code from the Internet. `-ExecutionPolicy Bypass` applies only to the new PowerShell process and does not change your saved execution policy. The application code itself comes from the latest stable Release. For a manually auditable run, download a release or clone the repository and use `Launch.bat` instead.

---

## 5. Quick Start

1. Double-click **`Launch.bat`**.
2. The dark-mode window opens immediately and runs all 5 scan stages asynchronously:
   - **No Blocking Indicators Detected**: Displays a green status banner when the scan finds no configured blocking indicators; this is not a guarantee that all mods or prohibited tools are absent. The game does not auto-launch. Verify your **Platform**, click **Launch Game**, and press **OK** to confirm — or click **Close** to launch the game yourself.
   - **Blocking Risks Found**: Disables the launch button until flagged processes/services are closed (or Windows is rebooted for kernel drivers) and you click **Rescan** (or press `F5`).
   - **Xbox Environment Warnings**: Displays an amber warning banner; click **Xbox Repair** to troubleshoot, check **Skip** to bypass Stage 5, or click **Launch Game** and confirm manually.

---

## 6. Usage

### Interactive GUI Mode (Default)
Double-click `Launch.bat` or run it from Command Prompt:
```bat
Launch.bat
```
- **Select Launch Platform**: Choose **Auto-detect installed platform**, **Steam**, **Xbox / Microsoft Store**, or **Custom shortcut or executable** from the **Platform** dropdown. When **Custom** is selected, click **Browse...** to select a `.exe`, `.lnk`, or `.url` file (saved automatically to `user-settings.json`).
- **Confirm Game Launch**: Click **Launch Game** and press **OK** in the confirmation dialog to launch, or **Cancel** to stay in the checker.
- **Check Without Launching**: Click **Close** anytime after reviewing scan results (GUI exits cleanly without prompting to press a key).
- **Resolve Flagged Items**: Select a row (or double-click / right-click) and click the context action button (**End Process**, **Open Services**, **Xbox Repair**, or **Reboot Info**), or click **Close All Risks** (always asks for explicit confirmation first).
- **Xbox Diagnostics & Repair**: Click **Xbox Repair** to inspect all 10 Xbox services/packages, download and run `GamingRepairTool.exe` asynchronously (with Microsoft Authenticode signature verification), open the official website, launch the Xbox App, or skip Xbox checks.

### CLI Parameters (Advanced)
`Launch.bat` forwards all arguments to `Check-Before-Forza.ps1`:
- `Launch.bat -Platform Auto|Steam|Xbox|Custom`: Overrides the selected launch platform mode.
- `Launch.bat -CustomLaunchPath "C:\Games\ForzaHorizon6.exe"`: Specifies a custom executable or shortcut path.
- `Launch.bat -SkipXboxCheck`: Skips Stage 5 Xbox / Gaming Services detection (Stages 1–4 local risk checks still run).
- `Launch.bat -CheckOnly`: Runs a headless CLI scan and writes single-language output and logs without opening the GUI or launching the game (Exit codes: `0` no blocking indicators detected, `2` blocking items detected, `1` error). A `0` result is not a guarantee that the system is free of mods or prohibited tools.
- `Launch.bat -NoPause`: Skips the final `Press any key...` pause in `Launch.bat` (useful for scripts and CI checks).
- `Launch.bat -Lang Auto|zh-TW|en`: Defaults to `Auto` (follows Windows system display language); can be overridden explicitly via CLI.
- `Launch.bat -KeepConsole`: Keeps the backing console window visible while the GUI is open.

---

## 7. Screenshots

The following screenshots show the main user flows. Expand a section to view its screenshot.

<details>
<summary>Scanning in progress</summary>

![Five-stage environment scan in progress](../screenshots/01-scan-in-progress.png)

</details>

<details>
<summary>No blocking indicators detected</summary>

![Pre-launch result with no blocking indicators detected](../screenshots/02-clean-result.png)

</details>

<details>
<summary>Blocking risk detected</summary>

![Blocking risk detected in a running process](../screenshots/03-blocking-risk.png)

</details>

<details>
<summary>Xbox diagnostics</summary>

![Xbox and Gaming Services diagnostics](../screenshots/04-xbox-diagnostics.png)

</details>


---

## 8. Project Structure

```text
Forza-Preflight-Checker/
│
├── Check-Before-Forza.ps1              # Root CLI/GUI entrypoint (UTF-8 with BOM)
├── OneClick.ps1                         # Remote one-click download/bootstrapper
├── Launch.bat                          # Double-click Windows Batch launcher (pure ASCII, CRLF)
├── README.md                           # English landing page
├── README_zh-TW.md                     # Traditional Chinese landing page
├── docs/
│   ├── guides/
│   │   ├── README_en.md                # Full English guide (this file)
│   │   └── README_zh-TW.md             # Full Traditional Chinese guide
│   └── screenshots/                     # UI screenshots used in the guides
├── .gitattributes                      # Enforces CRLF line endings for .ps1/.xaml/.bat
├── .gitignore                          # Excludes Logs/*.log, user-settings.json, temp files
├── src/
│   ├── Config/
│   │   ├── AppConfig.ps1               # Constants, URLs, 5-stage detection keywords & Xbox specs
│   │   └── LocalizationStrings.ps1     # Centralized zh-TW / en dictionary & Select-Text / Get-Text
│   ├── Core/
│   │   ├── Logging.ps1                 # Daily/error logging & clipboard diagnostic summary formatter
│   │   ├── PlatformLauncher.ps1        # Cached platform detection (Steam/Xbox/Custom) & launcher
│   │   ├── ProcessManager.ps1          # Self-PID lineage, process termination & Explorer/Services actions
│   │   ├── ScanEngine.ps1              # Modular 5-stage scan engine with per-stage progress reporting
│   │   └── Settings.ps1                # user-settings.json persistence & validation
│   └── UI/
│       ├── Theme.ps1                   # DWM dark titlebar, brush cache, XAML loader & column auto-stretch
│       ├── Dialogs.ps1                 # Modal AppDialog & async XboxRepairDialog
│       ├── MainWindow.ps1              # MainWindow controller, async scan Runspace, filters & shortcuts
│       └── Xaml/
│           ├── SharedResources.xaml    # Unified dark palette, custom ScrollBar, CheckBox, ComboBox & Pills
│           ├── AppDialog.xaml          # Dark confirmation/alert modal view
│           ├── XboxRepairDialog.xaml   # Xbox 10-component diagnostics & repair view
│           └── MainWindow.xaml         # Main window view with hero banner, 5-stage stepper & badge list
├── tests/
│   └── Test-PreflightChecker.ps1       # Automated encoding, i18n, XAML, unit & CLI/GUI smoke tests
└── Logs/                               # Log directory (tracked via .gitkeep; *.log files ignored)
    └── .gitkeep
```

---

## 9. PowerShell Execution Policy & Self-Tests

Windows default PowerShell execution policies often block running `.ps1` scripts directly. `Launch.bat` invokes PowerShell for a single session using:
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
```
- `-ExecutionPolicy Bypass` applies only to that single PowerShell process and never modifies system-wide settings.
- `-NoProfile` prevents personal profile scripts from interfering with scan results.
- `-Sta` ensures Single-Threaded Apartment execution required by WPF dialogs.

To run the automated verification suite:
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-PreflightChecker.ps1
```

---

## 10. Troubleshooting

1. **A kernel driver (`dbk64`, `cedriver`) still appears after closing the app?**
   - Kernel drivers cannot be unloaded by closing user-mode apps. Save your work and perform a full Windows **Restart**.
2. **Playing on Xbox / Microsoft Store, Epic Games, Battle.net, or another launcher instead of Steam?**
   - Select **Xbox / Microsoft Store** or **Custom shortcut or executable** in the **Platform** dropdown (and pick your `.exe`, `.lnk`, or `.url` shortcut via **Browse...**), or simply click **Close** after checks pass and launch the game from your preferred launcher.
3. **Closing a flagged process fails with insufficient permissions?**
   - Elevated tray utilities (such as `WeMod`) must be exited directly from the system tray icon or via Task Manager.
4. **Console encoding or batch errors?**
   - Keep all `.ps1` files encoded as **UTF-8 with BOM** (CRLF) and `Launch.bat` as **pure 7-bit ASCII** with CRLF line endings.

---

## 11. Error Handling & Logs

- **Exit Codes**:
  - `0`: No blocking indicators detected (or game launched after user confirmation); this does not guarantee that all mods or prohibited tools are absent.
  - `1`: Runtime error, invalid CLI argument, or missing module / `Check-Before-Forza.ps1`.
  - `2`: Unresolved blocking risk item(s) or kernel driver(s) detected (launch blocked).
- **Log Files** (stored in `Logs/` and excluded from Git):
  - `Logs/Forza-Preflight_YYYY-MM-DD.log`: Daily single-language session logs.
  - `Logs/Check-Before-Forza-Error.log`: Dedicated error and exception log.
- **Automatic Log Cleanup**: On every start, daily logs older than 14 days are deleted, and the error log is trimmed to its newest half once it exceeds 1 MB (`LogRetentionDays` / `ErrorLogMaxBytes` in `src/Config/AppConfig.ps1`).

---

## 12. Safety

- **No Forced Elevation & No Unattended Launch**: Never requests administrator privileges on startup and never launches the game, terminates processes, or downloads Microsoft's repair tool without explicit **OK** confirmation.
- **Authenticode Signature Verification**: Verifies via `Get-AuthenticodeSignature` that `GamingRepairTool.exe` has a `Valid` Microsoft signature before execution; failed downloads and invalid signatures are removed immediately. Successful repair-tool downloads are kept in a unique temporary folder and eligible for cleanup after seven days when the repair dialog is next opened.
- **Local Scanning with Explicit Actions**: Scanning is performed locally and does not modify the Windows Registry or game memory. Actions such as ending processes, launching a game, or downloading the repair tool only happen after confirmation.

---

## 13. License

The original source code in this project is licensed under the [MIT License](../../LICENSE). Third-party assets remain under their respective licenses.

The Xbox brand icon in the UI is adapted from [Font Awesome Free Brands](https://fontawesome.com/icons/xbox), whose SVG icons are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Attribution and modification details are in [THIRD-PARTY-NOTICES.md](../../THIRD-PARTY-NOTICES.md). The Xbox name and logo are Microsoft's trademarks; this project is unofficial and is not affiliated with or endorsed by Microsoft. The project and icon licenses do not grant rights to Microsoft's trademarks; confirm Microsoft's current brand guidelines and required permissions before redistributing the logo.

# Forza Preflight Checker

English | [繁體中文](README_zh-TW.md)

**Full guide:** [English](docs/guides/README_en.md) · [繁體中文](docs/guides/README_zh-TW.md)

![Windows 10/11](https://img.shields.io/badge/Windows-10%20%2F%2011%2064--bit-0078D6?logo=windows&logoColor=white)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![MIT](https://img.shields.io/badge/License-MIT-green)

A portable Windows pre-launch checker for Forza Horizon 6. It scans for common mod, trainer, debugger, driver, and Xbox Gaming Services issues.

> Unofficial community project; not affiliated with or endorsed by Microsoft or Xbox.

## Quick start

1. Download the [latest Release](https://github.com/ianlyo/Forza-Preflight-Checker/releases/latest), then choose **Source code (zip)** and extract it.
2. Double-click `Launch.bat`.
3. Review the results. The game only launches after you confirm.

**Requirements:** Windows 10/11 (64-bit), Windows PowerShell 5.1, and built-in WPF.

## Publish a release

Maintainers: open **Actions → Create date-based release → Run workflow** on `main`. It creates a `vYYYY.MM.DD-HHmmss+0800` tag using the UTC date and Taipei time (UTC+8), then generates release notes. For example: `v2026.12.19-213045+0800`.

## What it checks

A five-stage scan of running drivers, processes, loaded modules, background services, and Xbox / Gaming Services. The checker also supports Steam, Xbox / Microsoft Store, and custom `.exe`, `.lnk`, or `.url` launch targets.

The scan uses heuristic matching and may flag legitimate software. It checks selected live system activity; it does **not** verify Forza game-file integrity or replace Forza's official anti-cheat. A clean result only means no configured indicators were found—it cannot guarantee that every mod or prohibited tool is absent. Review results before taking action.

**Player-reported example (not official confirmation):** A player reported receiving an FH6 enforcement warning after forgetting to close `FateInjector.exe`, which they had used with another single-player game. The screenshot confirms a Forza warning dated 2026-12-04, but does not state its cause; it cannot prove that this process triggered it. This checker includes `injector` as a process keyword and will typically flag a running process named `FateInjector.exe`. Before launching FH6, fully exit modding or injection tools used for other games, including background or system-tray processes.

![Forza enforcement warning dated 2026-12-04; the notice does not specify a cause](docs/screenshots/forza-warning-id-mosaic.png)

## Screenshots

![Scan in progress](docs/screenshots/01-scan-in-progress.png)

![Blocking item detected](docs/screenshots/03-blocking-risk.png)

## Safety and privacy

- Scans run locally; the app does not collect telemetry or account data.
- No administrator access is requested at startup.
- Closing processes, launching the game, and downloading Microsoft's repair tool require confirmation.
- The repair tool's Microsoft Authenticode signature is verified before it runs.
- Logs and `user-settings.json` stay on your PC. The bootstrapper preserves them during updates and only prunes obsolete files recorded in its own install manifest.

## More

<details>
<summary>One-click launch</summary>

```powershell
$bootstrapperPath = Join-Path $env:TEMP 'OneClick.ps1'
Invoke-WebRequest -UseBasicParsing `
  'https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1' `
  -OutFile $bootstrapperPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrapperPath
```

The bootstrapper script is fetched from `main`; it then downloads and runs the latest published stable Release in `%LOCALAPPDATA%\Forza-Preflight-Checker`. Review the script first: these commands download and execute code from the Internet. `-ExecutionPolicy Bypass` applies only to the new PowerShell process and does not change your saved execution policy. Temporary download files are removed after the run; interrupted downloads older than two days are cleaned up on the next launch. A published Release is required.

</details>

<details>
<summary>Command-line options</summary>

`Launch.bat` forwards options to `Check-Before-Forza.ps1`.

| Option | Purpose |
|---|---|
| `-CheckOnly` | Scan without opening the GUI or launching the game. |
| `-SkipXboxCheck` | Skip Xbox / Gaming Services checks. |
| `-Platform Auto\|Steam\|Xbox\|Custom` | Choose a launch platform. |
| `-CustomLaunchPath <path>` | Set a custom executable or shortcut. |
| `-Lang Auto\|zh-TW\|en` | Choose the UI language. |
| `-NoPause` | Disable the batch window's final pause. |
| `-KeepConsole` | Keep the console visible while the GUI runs. |

`-CheckOnly` exit codes: `0` no blocking items, `1` error, `2` blocking items found.

</details>

<details>
<summary>Run tests</summary>

On Windows PowerShell 5.1:

```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-PreflightChecker.ps1
```

</details>

## License

Source code: [MIT](LICENSE). Third-party asset notices: [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

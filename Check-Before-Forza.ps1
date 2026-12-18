# ==============================================================================
# Forza Horizon 6 啟動前環境與 Xbox 檢查工具（主進入點）
# ==============================================================================

param(
    [switch]$CheckOnly,
    [switch]$NoAutoLaunch,
    [switch]$KeepConsole,
    [switch]$SkipXboxCheck,
    [switch]$NoPause,
    [string]$Lang = "Auto",
    [string]$Platform = "",
    [string]$CustomLaunchPath = "",
    [int]$AutoCloseGuiSeconds = 0,
    [int[]]$CloseProcessIds = @(),
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
)

# 設定主控台輸出編碼為 UTF-8
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch {}

$script:RootPath = $PSScriptRoot
$script:SrcRoot = Join-Path $PSScriptRoot "src"
$script:ExitCode = 0
$script:HadFatalError = $false
$consoleHandle = [IntPtr]::Zero
$consoleWasHidden = $false

try {
    $coreModules = @(
        "Config\AppConfig.ps1",
        "Config\LocalizationStrings.ps1",
        "Core\Logging.ps1",
        "Core\Settings.ps1",
        "Core\ProcessManager.ps1",
        "Core\PlatformLauncher.ps1",
        "Core\ScanEngine.ps1"
    )
    foreach ($relPath in $coreModules) {
        $fullModPath = Join-Path $script:SrcRoot $relPath
        if (-not (Test-Path -LiteralPath $fullModPath)) {
            throw "Required module not found: $fullModPath"
        }
        . $fullModPath
    }

    if (-not $CheckOnly) {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
        $uiModules = @(
            "UI\Theme.ps1",
            "UI\Dialogs.ps1",
            "UI\MainWindow.ps1"
        )
        foreach ($relPath in $uiModules) {
            $fullModPath = Join-Path $script:SrcRoot $relPath
            if (-not (Test-Path -LiteralPath $fullModPath)) {
                throw "Required UI module not found: $fullModPath"
            }
            . $fullModPath
        }

        if (-not $KeepConsole) {
            $consoleHandle = [Win32GuiHelper]::GetConsoleWindow()
            if ($consoleHandle -ne [IntPtr]::Zero -and [Win32GuiHelper]::IsWindowVisible($consoleHandle)) {
                [void][Win32GuiHelper]::ShowWindow($consoleHandle, 0)
                $consoleWasHidden = $true
            }
        }
    }

    $locInit = Initialize-Localization -RequestedLang $Lang
    $script:InvalidLangValue = $locInit.InvalidLangValue
    $script:InvalidPlatformValue = $null

    Initialize-Logging -RootPath $script:RootPath
    Initialize-SettingsPath -RootPath $script:RootPath

    $cfg = Get-PreflightAppConfig
    $script:UserSettings = Read-UserSettings
    if ($Platform) {
        switch ($Platform.ToLowerInvariant()) {
            "auto"   { $script:UserSettings.Platform = "Auto" }
            "steam"  { $script:UserSettings.Platform = "Steam" }
            "xbox"   { $script:UserSettings.Platform = "Xbox" }
            "custom" { $script:UserSettings.Platform = "Custom" }
            default  { $script:InvalidPlatformValue = $Platform }
        }
    }
    if ($CustomLaunchPath) {
        $script:UserSettings.CustomLaunchPath = $CustomLaunchPath
        if (-not $Platform) {
            $script:UserSettings.Platform = "Custom"
        }
    }
    if ($PSBoundParameters.ContainsKey("SkipXboxCheck")) {
        $script:UserSettings.SkipXboxCheck = [bool]$SkipXboxCheck
    }

    if ($env:FORZA_LAUNCHER -eq "1" -and ($CheckOnly -or $KeepConsole)) {
        Write-Host "============================================================================"
        Write-Host (Get-Text -Key "App.LauncherBanner")
        Write-Host "============================================================================"
        Write-Host ""
    }

    if ($script:InvalidLangValue) {
        throw (Select-Text `
            -Zh "不支援的語系參數「$($script:InvalidLangValue)」（可用值：Auto、zh-TW、en）。" `
            -En "Unsupported -Lang value '$($script:InvalidLangValue)' (valid values: Auto, zh-TW, en).")
    }

    if ($script:InvalidPlatformValue) {
        throw (Select-Text `
            -Zh "不支援的平台參數「$($script:InvalidPlatformValue)」（可用值：Auto、Steam、Xbox、Custom）。" `
            -En "Unsupported -Platform value '$($script:InvalidPlatformValue)' (valid values: Auto, Steam, Xbox, Custom).")
    }

    if ($ExtraArgs -and $ExtraArgs.Count -gt 0) {
        throw (Select-Text `
            -Zh "不支援的命令列參數：$($ExtraArgs -join ' ')" `
            -En "Unsupported command-line argument(s): $($ExtraArgs -join ' ')")
    }

    Write-LocalizedLog `
        -Zh "正在執行 Forza Horizon 6 環境與 Xbox 狀態檢查..." `
        -En "Running Forza Horizon 6 pre-launch & Xbox environment check..." `
        -Level "INFO" `
        -NoConsole:(-not $CheckOnly -and -not $KeepConsole)

    $selfPids = Get-SelfProcessLineage

    # A previously non-elevated GUI may have already received explicit close
    # confirmation before relaunching through UAC. Complete that same action in
    # the elevated instance instead of making the user click Close again.
    $pendingClosePids = @($CloseProcessIds | Where-Object {
        [int]$_ -gt 0 -and -not ($selfPids -contains [int]$_)
    } | Select-Object -Unique)
    foreach ($pendingPid in $pendingClosePids) {
        if (Close-TargetProcess -TargetPid $pendingPid) {
            Write-LocalizedLog -Zh "已以系統管理員權限關閉程序 PID $pendingPid。" -En "Closed process PID $pendingPid with administrator privileges." -Level "INFO"
        } else {
            Write-LocalizedLog -Zh "仍無法關閉程序 PID $pendingPid。" -En "Still unable to close process PID $pendingPid." -Level "WARN"
        }
    }

    if ($CheckOnly) {
        $scan = Invoke-EnvironmentScan -SkipXbox ([bool]$script:UserSettings.SkipXboxCheck) -SelfPids $selfPids
        $xboxStatsZh = if ($scan.XboxSkipped) { "Xbox 檢測已略過" } else { "Xbox 異常 $($scan.XboxWarnCount) 項" }
        $xboxStatsEn = if ($scan.XboxSkipped) { "Xbox check skipped" } else { "$($scan.XboxWarnCount) Xbox warning(s)" }
        Write-LocalizedLog `
            -Zh "掃描統計：$($scan.ProcessCount) 個程序 / $($scan.ServiceCount) 項背景服務 / $($scan.DriverCount) 個執行中驅動 / $xboxStatsZh（耗時 $($scan.DurationMs) ms）" `
            -En "Scan summary: $($scan.ProcessCount) processes / $($scan.ServiceCount) services / $($scan.DriverCount) running drivers / $xboxStatsEn ($($scan.DurationMs) ms)" `
            -Level "INFO"

        if ($scan.DriverCount -eq 0) {
            Write-LocalizedLog `
                -Zh "警告：無法讀取驅動清單，建議重新開機或以系統管理員權限執行。" `
                -En "Warning: Unable to read running drivers; consider rebooting or running as administrator." `
                -Level "WARN"
        }

        if ($scan.XboxSkipped) {
            Write-LocalizedLog `
                -Zh "Xbox 環境檢查：已略過 Xbox 與遊戲服務檢測（防作弊環境檢查仍完整執行）。" `
                -En "Xbox environment check: Skipped Xbox & Gaming Services check (anti-cheat checks still executed in full)." `
                -Level "INFO"
        } elseif ($scan.XboxReport.IsHealthy) {
            Write-LocalizedLog `
                -Zh "Xbox 環境檢查：所有必要 Xbox Live 服務與遊戲服務元件狀態正常。" `
                -En "Xbox environment check: All essential Xbox Live services and Gaming Services packages are healthy." `
                -Level "SUCCESS"
        } else {
            Write-LocalizedLog `
                -Zh "Xbox 環境警告：偵測到 $($scan.XboxWarnCount) 項異常，建議使用官方工具修復：$($cfg.GamingRepairToolUrl)" `
                -En "Xbox environment warning: $($scan.XboxWarnCount) issue(s) found. Repair using official tool: $($cfg.GamingRepairToolUrl)" `
                -Level "WARN"
        }

        foreach ($item in $scan.Items) {
            $itemLevel = if ($item.Category -eq "Xbox") { "WARN" } else { "ERROR" }
            Write-LocalizedLog `
                -Zh "[$($item.LevelZh)] $($item.TypeZh) | 項目：$($item.TargetName) | $($item.DetailZh)" `
                -En "[$($item.LevelEn)] $($item.TypeEn) | Target: $($item.TargetName) | $($item.DetailEn)" `
                -Level $itemLevel
        }

        if ($scan.CriticalCount -gt 0 -or $scan.BlockCount -gt 0) {
            Write-LocalizedLog `
                -Zh "檢查未通過：偵測到 $($scan.CriticalCount) 項核心驅動殘留與 $($scan.BlockCount) 項風險項目，已鎖定啟動。" `
                -En "Check FAILED: Detected $($scan.CriticalCount) kernel driver(s) and $($scan.BlockCount) blocking item(s). Game launch blocked." `
                -Level "ERROR"
            $script:ExitCode = 2
        } else {
            Write-LocalizedLog `
                -Zh "檢查通過：防作弊相容環境乾淨無風險。" `
                -En "Check PASSED: System environment is clean and ready for Forza Horizon 6." `
                -Level "SUCCESS"
            $script:ExitCode = 0
        }
    } else {
        Start-PreflightGui -RootPath $script:RootPath -SrcRoot $script:SrcRoot -SelfPids $selfPids -AutoCloseGuiSeconds $AutoCloseGuiSeconds
    }
} catch {
    $script:ExitCode = 1
    $script:HadFatalError = $true
    $errText = "$($_.Exception.Message)`n$($_.ScriptStackTrace)"
    if (Get-Command Show-FatalError -ErrorAction SilentlyContinue) {
        Show-FatalError -Message $errText
    } elseif (Get-Command Write-LocalizedLog -ErrorAction SilentlyContinue) {
        Write-LocalizedLog -Zh "執行錯誤：$errText" -En "Execution error: $errText" -Level "ERROR"
    } else {
        Write-Host $errText -ForegroundColor Red
    }
} finally {
    $shouldShowConsoleSummary = ($CheckOnly -or $KeepConsole -or $script:HadFatalError)
    if ($consoleWasHidden -and $consoleHandle -ne [IntPtr]::Zero -and $shouldShowConsoleSummary) {
        [void][Win32GuiHelper]::ShowWindow($consoleHandle, 5)
    }
    if ($env:FORZA_LAUNCHER -eq "1" -and $shouldShowConsoleSummary) {
        Write-Host ""
        if (Get-Command Select-Text -ErrorAction SilentlyContinue) {
            if ($script:ExitCode -eq 0) {
                Write-Host (Select-Text `
                    -Zh "檢查流程已結束（結束代碼：0）。" `
                    -En "Check workflow finished (Exit Code: 0).")
            } elseif ($script:ExitCode -eq 2) {
                Write-Host (Select-Text `
                    -Zh "警告：偵測到未排除的風險項目，已阻止啟動遊戲（結束代碼：2）。" `
                    -En "Warning: Unresolved blocking risk item(s) detected; launch blocked (Exit Code: 2).") -ForegroundColor Yellow
            } else {
                Write-Host (Select-Text `
                    -Zh "錯誤：執行過程中發生異常（結束代碼：$($script:ExitCode)）。" `
                    -En "Error: An error occurred during execution (Exit Code: $($script:ExitCode)).") -ForegroundColor Red
                Write-Host (Select-Text `
                    -Zh "請檢視上方錯誤訊息，或查閱 Logs 資料夾中的記錄檔。" `
                    -En "Please review the error output above or inspect the log files inside the Logs folder.") -ForegroundColor Red
            }
            if (-not $NoPause) {
                Write-Host ""
                Write-Host (Select-Text `
                    -Zh "請按任意鍵關閉此視窗..." `
                    -En "Press any key to close this window...")
            }
        } else {
            Write-Host "Execution failed (Exit Code: $($script:ExitCode))." -ForegroundColor Red
            if (-not $NoPause) {
                Write-Host ""
                Write-Host "Press any key to close this window..."
            }
        }
    }
}

exit $script:ExitCode

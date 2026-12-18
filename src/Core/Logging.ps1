# ==============================================================================
# Session / Error Logging & Diagnostic Summary Formatter
# ==============================================================================

$script:LogDir = $null
$script:SessionLogPath = $null
$script:LogPath = $null

function Initialize-Logging {
    <#
    .SYNOPSIS
        Initializes the Logs directory and daily/error log file paths.
    #>
    param([Parameter(Mandatory = $true)][string]$RootPath)

    $script:LogDir = Join-Path $RootPath "Logs"
    if (-not (Test-Path -LiteralPath $script:LogDir)) {
        try { [void](New-Item -ItemType Directory -Path $script:LogDir -Force) } catch {}
    }
    $script:SessionLogPath = Join-Path $script:LogDir ("Forza-Preflight_{0}.log" -f (Get-Date -Format "yyyy-MM-dd"))
    $script:LogPath = Join-Path $script:LogDir "Check-Before-Forza-Error.log"
    $cfg = Get-PreflightAppConfig
    Invoke-LogCleanup -RetentionDays $cfg.LogRetentionDays -ErrorLogMaxBytes $cfg.ErrorLogMaxBytes
}

function Invoke-LogCleanup {
    <#
    .SYNOPSIS
        Deletes daily session logs older than the retention window and trims an oversized error log.
    #>
    param(
        [int]$RetentionDays = 14,
        [long]$ErrorLogMaxBytes = 1048576
    )

    if (-not $script:LogDir -or -not (Test-Path -LiteralPath $script:LogDir)) { return }
    $removed = 0
    try {
        $cutoff = (Get-Date).Date.AddDays(-[Math]::Max(1, $RetentionDays))
        foreach ($f in @(Get-ChildItem -LiteralPath $script:LogDir -Filter "Forza-Preflight_*.log" -File -ErrorAction SilentlyContinue)) {
            if ($f.FullName -eq $script:SessionLogPath) { continue }
            $logDate = $f.LastWriteTime
            if ($f.BaseName -match '(\d{4}-\d{2}-\d{2})$') {
                $parsed = [datetime]::MinValue
                if ([datetime]::TryParseExact($Matches[1], "yyyy-MM-dd", [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
                    $logDate = $parsed
                }
            }
            if ($logDate -lt $cutoff) {
                try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $removed++ } catch {}
            }
        }

        if ($script:LogPath -and (Test-Path -LiteralPath $script:LogPath)) {
            $errFile = Get-Item -LiteralPath $script:LogPath -ErrorAction SilentlyContinue
            if ($errFile -and $errFile.Length -gt $ErrorLogMaxBytes) {
                $lines = @(Get-Content -LiteralPath $script:LogPath -Encoding UTF8 -ErrorAction SilentlyContinue)
                $keep = [Math]::Max(1, [int]($lines.Count / 2))
                $tail = $lines | Select-Object -Last $keep
                $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText($script:LogPath, (($tail -join "`r`n") + "`r`n"), $utf8NoBom)
            }
        }
    } catch {}

    if ($removed -gt 0) {
        Write-LocalizedLog `
            -Zh "已自動清理 $removed 個超過 $RetentionDays 天的舊記錄檔。" `
            -En "Auto-cleanup removed $removed log file(s) older than $RetentionDays days." `
            -Level "INFO" -NoConsole
    }
}
function Write-LocalizedLog {
    <#
    .SYNOPSIS
        Writes a strictly single-language message to console (unless -NoConsole) and log files.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Zh,
        [Parameter(Mandatory = $true)][string]$En,
        [ValidateSet("INFO", "WARN", "ERROR", "SUCCESS")][string]$Level = "INFO",
        [switch]$NoConsole
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $message = Select-Text -Zh $Zh -En $En

    if (-not $NoConsole) {
        $color = switch ($Level) {
            "ERROR"   { "Red" }
            "WARN"    { "Yellow" }
            "SUCCESS" { "Green" }
            default   { $null }
        }
        if ($color) {
            Write-Host $message -ForegroundColor $color
        } else {
            Write-Host $message
        }
    }

    if ($script:LogDir -and (Test-Path -LiteralPath $script:LogDir)) {
        try {
            "[$timestamp][$Level] $message" | Out-File -FilePath $script:SessionLogPath -Append -Encoding utf8
            if ($Level -eq "ERROR") {
                "[$timestamp][$Level] $message" | Out-File -FilePath $script:LogPath -Append -Encoding utf8
            }
        } catch {}
    }
}

function Format-DiagnosticSummary {
    <#
    .SYNOPSIS
        Formats a single-language plain-text diagnostic report suitable for clipboard export.
    #>
    param(
        [Parameter(Mandatory = $true)]$ScanResult,
        $PlatformPlan = $null
    )

    $lines = New-Object System.Collections.Generic.List[string]
    $now = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $osText = ""
    try {
        $osInfo = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($osInfo) {
            if ($script:CurrentLang -eq "zh-TW") {
                $osText = "$($osInfo.Caption) ($($osInfo.Version))"
            } else {
                $arch = if ([System.Environment]::Is64BitOperatingSystem) { "64-bit" } else { "32-bit" }
                $osText = "Windows $($osInfo.Version) ($arch)"
            }
        }
    } catch {}

    $lines.Add((Select-Text -Zh "=== Forza Horizon 6 啟動前環境診斷報告 ===" -En "=== Forza Horizon 6 Pre-Launch Diagnostic Report ==="))
    $lines.Add((Select-Text -Zh "產生時間：$now" -En "Generated: $now"))
    if ($osText) {
        $lines.Add((Select-Text -Zh "作業系統：$osText" -En "OS: $osText"))
    }
    $lines.Add((Select-Text `
        -Zh "掃描耗時：$([Math]::Round($ScanResult.DurationMs / 1000.0, 2)) 秒" `
        -En "Scan Duration: $([Math]::Round($ScanResult.DurationMs / 1000.0, 2))s"))
    $lines.Add((Select-Text `
        -Zh "掃描統計：$($ScanResult.ProcessCount) 個程序 / $($ScanResult.ServiceCount) 項服務 / $($ScanResult.DriverCount) 個執行中驅動" `
        -En "Scan Stats: $($ScanResult.ProcessCount) processes / $($ScanResult.ServiceCount) services / $($ScanResult.DriverCount) running drivers"))
    $lines.Add((Select-Text `
        -Zh "檢查摘要：核心驅動=$($ScanResult.CriticalCount)，阻擋項目=$($ScanResult.BlockCount)，Xbox 異常=$($ScanResult.XboxWarnCount)（略過=$($ScanResult.XboxSkipped)）" `
        -En "Summary: Critical=$($ScanResult.CriticalCount), Blocked=$($ScanResult.BlockCount), XboxWarnings=$($ScanResult.XboxWarnCount) (Skipped=$($ScanResult.XboxSkipped))"))

    if ($PlatformPlan) {
        $platLabel = if ($PlatformPlan.PlatformLabel) { $PlatformPlan.PlatformLabel } else { Select-Text -Zh "尚未指定" -En "Unspecified" }
        $lines.Add((Select-Text -Zh "啟動平台：$platLabel — $($PlatformPlan.HintText)" -En "Launch Platform: $platLabel — $($PlatformPlan.HintText)"))
    }

    if ($ScanResult.StageResults) {
        $lines.Add("")
        $lines.Add((Select-Text -Zh "--- 五階段掃描狀態 ---" -En "--- Five-Stage Scan Breakdown ---"))
        foreach ($st in $ScanResult.StageResults) {
            $stageTitle = Get-Text -Key "Stage.$($st.StageNumber).Title"
            $stateText = switch ($st.State) {
                "Clean"    { Get-Text -Key "Stage.State.Clean" }
                "Skipped"  { Get-Text -Key "Stage.State.Skipped" }
                "Blocked"  { Get-Text -Key "Stage.State.Blocked" -FormatArgs @($st.IssueCount) }
                "Critical" { Get-Text -Key "Stage.State.Critical" -FormatArgs @($st.IssueCount) }
                "Warning"  { Get-Text -Key "Stage.State.Warning" -FormatArgs @($st.IssueCount) }
                default    { $st.State }
            }
            $lines.Add("$stageTitle : $stateText")
        }
    }

    $lines.Add("")
    if ($ScanResult.Items.Count -eq 0) {
        $lines.Add((Select-Text -Zh "偵測項目：無（環境乾淨）" -En "Flagged Items: None (System Clean)"))
    } else {
        $lines.Add((Select-Text -Zh "--- 偵測到的項目 ($($ScanResult.Items.Count)) ---" -En "--- Flagged Items ($($ScanResult.Items.Count)) ---"))
        foreach ($item in $ScanResult.Items) {
            $lines.Add("[$($item.Level)] $($item.TypeLabel) | $($item.TargetName) | $($item.Detail)")
        }
    }

    return ($lines -join "`r`n")
}

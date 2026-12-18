# ==============================================================================
# Centralized Single-Language Localization (zh-TW / en)
# ==============================================================================

$script:CurrentLang = "en"

function Resolve-SystemLanguage {
    <#
    .SYNOPSIS
        Detects the active Windows display language and returns 'zh-TW' or 'en'.
    #>
    try {
        if (Get-Command Get-WinUILanguageOverride -ErrorAction SilentlyContinue) {
            $override = Get-WinUILanguageOverride -ErrorAction SilentlyContinue
            if ($override -and $override.Name) {
                return $(if ($override.Name -like "zh*") { "zh-TW" } else { "en" })
            }
        }
    } catch {}

    try {
        if (Get-Command Get-WinUserLanguageList -ErrorAction SilentlyContinue) {
            $langList = @(Get-WinUserLanguageList -ErrorAction SilentlyContinue)
            if ($langList.Count -gt 0 -and $langList[0].LanguageTag) {
                return $(if ($langList[0].LanguageTag -like "zh*") { "zh-TW" } else { "en" })
            }
        }
    } catch {}

    try {
        $uiName = [System.Globalization.CultureInfo]::CurrentUICulture.Name
        if ($uiName) {
            return $(if ($uiName -like "zh*") { "zh-TW" } else { "en" })
        }
    } catch {}

    try {
        $instName = [System.Globalization.CultureInfo]::InstalledUICulture.Name
        if ($instName) {
            return $(if ($instName -like "zh*") { "zh-TW" } else { "en" })
        }
    } catch {}

    return "en"
}

function Initialize-Localization {
    <#
    .SYNOPSIS
        Initializes the active UI/log language based on -Lang parameter and Windows culture.
    #>
    param([string]$RequestedLang = "Auto")

    $autoDetected = Resolve-SystemLanguage
    $invalidValue = $null
    $normalized = if ($RequestedLang) { $RequestedLang.Trim().ToLowerInvariant() } else { "auto" }

    switch ($normalized) {
        "auto"  { $script:CurrentLang = $autoDetected }
        "zh-tw" { $script:CurrentLang = "zh-TW" }
        "en"    { $script:CurrentLang = "en" }
        default {
            $script:CurrentLang = $autoDetected
            $invalidValue = $RequestedLang
        }
    }

    return [PSCustomObject]@{
        CurrentLang      = $script:CurrentLang
        InvalidLangValue = $invalidValue
    }
}

function Select-Text {
    <#
    .SYNOPSIS
        Returns either the Traditional Chinese or English string based on active language.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Zh,
        [Parameter(Mandatory = $true)][string]$En
    )
    if ($script:CurrentLang -eq "zh-TW") { return $Zh } else { return $En }
}

$script:LocalizationTable = [ordered]@{
    "App.WindowTitle"             = @{ Zh = "Forza Horizon 6 啟動前環境檢查"; En = "Forza Horizon 6 Pre-Launch Checker" }
    "App.DialogTitleError"        = @{ Zh = "啟動前檢查發生錯誤"; En = "Pre-Launch Check Error" }
    "App.LauncherBanner"          = @{ Zh = "正在啟動 Forza Horizon 6 環境與 Xbox 檢查工具..."; En = "Starting Forza Horizon 6 Pre-Launch & Xbox Environment Checker..." }

    "Title.Scanning"              = @{ Zh = "掃描中..."; En = "Scanning..." }
    "Title.Clean"                 = @{ Zh = "✓ 環境乾淨"; En = "✓ Clean" }
    "Title.XboxWarn"              = @{ Zh = "⚠ Xbox 環境異常"; En = "⚠ Xbox Warning" }
    "Title.Blocked"               = @{ Zh = "✗ {0} 項風險"; En = "✗ {0} Blocking" }
    "Title.Critical"              = @{ Zh = "✗ 殘留核心驅動"; En = "✗ Kernel Driver" }

    "Common.OK"                   = @{ Zh = "確定"; En = "OK" }
    "Common.Cancel"               = @{ Zh = "取消"; En = "Cancel" }
    "Common.Close"                = @{ Zh = "關閉"; En = "Close" }

    "Header.CopySummary"          = @{ Zh = "複製報告"; En = "Copy Report" }
    "Header.CopySummaryTip"       = @{ Zh = "將完整診斷摘要複製到剪貼簿"; En = "Copy diagnostic summary to clipboard" }
    "Header.OpenLogs"             = @{ Zh = "記錄資料夾"; En = "Logs" }
    "Header.OpenLogsTip"          = @{ Zh = "開啟 Logs 執行記錄資料夾"; En = "Open Logs folder in File Explorer" }

    "Status.PreparingTitle"       = @{ Zh = "正在準備環境檢查..."; En = "Preparing environment check..." }
    "Status.PreparingSub"         = @{ Zh = "請稍候，正在初始化五階段掃描與平台偵測。"; En = "Please wait while five-stage scanning and platform detection initialize." }
    "Status.ScanningTitle"        = @{ Zh = "正在掃描系統環境..."; En = "Scanning system environment..." }
    "Status.ScanningSub"          = @{ Zh = "正在執行階段 {0}/5：{1}，請稍候。"; En = "Running stage {0}/5: {1}. Please wait." }
    "Status.CriticalTitle"        = @{ Zh = "嚴重阻擋：偵測到殘留的核心驅動（已鎖定啟動）"; En = "Critical Block: Kernel Driver Remnant Detected" }
    "Status.CriticalSub"          = @{ Zh = "關閉一般程式無法卸載核心驅動，請先儲存工作並重新開機。"; En = "Closing apps cannot unload kernel drivers. Please save your work and reboot Windows." }
    "Status.BlockedTitle"         = @{ Zh = "檢查未通過：偵測到 {0} 個風險項目（已鎖定啟動）"; En = "Check Failed: {0} Blocking Item(s) Detected" }
    "Status.BlockedSub"           = @{ Zh = "請點選項目並使用下方操作關閉程序或停止服務，完成後按「重新掃描」。"; En = "Select a flagged item below to end the process or manage the service, then click Rescan." }
    "Status.XboxWarnTitle"        = @{ Zh = "防作弊檢查通過，但 Xbox 環境有異常"; En = "Anti-Cheat Clean · Xbox Warning Detected" }
    "Status.XboxWarnSub"          = @{ Zh = "建議先點選「Xbox 診斷與修復」，或點擊右下角「啟動遊戲」並按「確定」手動進入遊戲。"; En = "Click 'Xbox Repair' to troubleshoot, or click 'Launch Game' and press 'OK' to launch manually." }
    "Status.CleanAntiCheatTitle"  = @{ Zh = "防作弊環境檢查通過"; En = "Anti-Cheat Checks Passed" }
    "Status.CleanAllTitle"        = @{ Zh = "全部檢查通過：系統環境乾淨"; En = "All Checks Passed: System Clean" }
    "Status.CleanSub"             = @{ Zh = "不會自動啟動遊戲。請確認下方啟動平台後點擊「啟動遊戲」並按下「確定」，或直接關閉此視窗自行開啟遊戲。"; En = "Auto-launch is off. Verify your platform below, click 'Launch Game' and press 'OK', or close this window to start the game yourself." }
    "Status.MetaFormat"           = @{ Zh = "完成於 {0} · 耗時 {1} 秒"; En = "Done {0} · {1}s" }
    "Status.MetaScanning"         = @{ Zh = "掃描進行中..."; En = "Scanning..." }

    "Stage.1.Title"               = @{ Zh = "1. 核心驅動"; En = "1. Drivers" }
    "Stage.2.Title"               = @{ Zh = "2. 執行程序"; En = "2. Processes" }
    "Stage.3.Title"               = @{ Zh = "3. 載入模組"; En = "3. Modules" }
    "Stage.4.Title"               = @{ Zh = "4. 背景服務"; En = "4. Services" }
    "Stage.5.Title"               = @{ Zh = "5. Xbox 環境"; En = "5. Xbox Env" }

    "Stage.State.Waiting"         = @{ Zh = "等待中"; En = "Pending" }
    "Stage.State.Scanning"        = @{ Zh = "掃描中"; En = "Scanning" }
    "Stage.State.Clean"           = @{ Zh = "通過"; En = "Clean" }
    "Stage.State.Blocked"         = @{ Zh = "{0} 項風險"; En = "{0} Blocked" }
    "Stage.State.Critical"        = @{ Zh = "{0} 項嚴重"; En = "{0} Critical" }
    "Stage.State.Warning"         = @{ Zh = "{0} 項異常"; En = "{0} Warning" }
    "Stage.State.Skipped"         = @{ Zh = "已略過"; En = "Skipped" }

    "Xbox.Waiting"                = @{ Zh = "Xbox 環境：等待檢查中..."; En = "Xbox Environment: Waiting..." }
    "Xbox.Skipped"                = @{ Zh = "Xbox 環境：已略過檢測"; En = "Xbox Environment: Skipped" }
    "Xbox.Healthy"                = @{ Zh = "Xbox 環境：正常（遊戲服務與 Xbox Live 元件就緒）"; En = "Xbox Environment: Healthy (Gaming Services & Xbox Live ready)" }
    "Xbox.Warning"                = @{ Zh = "Xbox 環境：發現 {0} 項異常（可能影響登入或雲端存檔）"; En = "Xbox Environment: {0} issue(s) found (may affect sign-in or cloud saves)" }
    "Xbox.SkipCheck"              = @{ Zh = "略過檢測"; En = "Skip" }
    "Xbox.RepairBtn"              = @{ Zh = "Xbox 診斷與修復"; En = "Xbox Repair" }

    "Platform.Label"              = @{ Zh = "啟動平台："; En = "Platform:" }
    "Platform.Browse"             = @{ Zh = "選擇檔案..."; En = "Browse..." }
    "Platform.ChoiceAuto"         = @{ Zh = "自動偵測已安裝平台"; En = "Auto-detect installed platform" }
    "Platform.ChoiceCustom"       = @{ Zh = "自訂捷徑或執行檔（其他平台）"; En = "Custom shortcut or executable" }

    "Filter.All"                  = @{ Zh = "全部 ({0})"; En = "All ({0})" }
    "Filter.Blocking"             = @{ Zh = "阻擋與驅動 ({0})"; En = "Blocking ({0})" }
    "Filter.Xbox"                 = @{ Zh = "Xbox 環境 ({0})"; En = "Xbox ({0})" }

    "Stats.Waiting"               = @{ Zh = "掃描統計：等待掃描中"; En = "Scan stats: Waiting..." }
    "Stats.Summary"               = @{ Zh = "已掃描：{0} 個程序 · {1} 項背景服務 · {2} 個執行中驅動"; En = "Scanned: {0} processes · {1} services · {2} drivers" }
    "Stats.DriverUnavailable"     = @{ Zh = "（警告：無法讀取驅動清單）"; En = " (Warning: driver list unavailable)" }

    "Grid.Level"                  = @{ Zh = "等級"; En = "Level" }
    "Grid.Category"               = @{ Zh = "風險類型"; En = "Category" }
    "Grid.Target"                 = @{ Zh = "程序或項目名稱"; En = "Target" }
    "Grid.Detail"                 = @{ Zh = "詳細說明"; En = "Details" }

    "Overlay.ScanningTitle"       = @{ Zh = "正在執行五階段環境掃描..."; En = "Running five-stage environment scan..." }
    "Overlay.ScanningSub"         = @{ Zh = "正在檢查核心驅動、程序、載入模組、背景服務與 Xbox 環境"; En = "Inspecting kernel drivers, processes, modules, services, and Xbox components" }
    "Overlay.EmptyCleanTitle"     = @{ Zh = "未偵測到任何衝突程序、殘留驅動或環境異常"; En = "No conflicting processes, leftover drivers, or issues detected" }
    "Overlay.EmptyCleanSub"       = @{ Zh = "本機環境符合 Forza Horizon 6 安全啟動條件，可點擊右下角啟動或關閉此視窗自行遊玩。"; En = "Your environment is clean and ready for Forza Horizon 6. Launch below or close this window to start manually." }
    "Overlay.EmptyFilterTitle"    = @{ Zh = "目前篩選分類下沒有符合的項目"; En = "No items match the selected filter" }
    "Overlay.EmptyFilterSub"      = @{ Zh = "請切換上方「全部」標籤檢視其他檢測結果。"; En = "Switch back to the 'All' tab above to inspect remaining findings." }

    "Hint.Default"                = @{ Zh = "提示：檢查完成後不會自動開啟遊戲；按 F5 可重新掃描，雙擊或右鍵點擊項目可執行對應處置。"; En = "Tip: The game never launches automatically. Press F5 to rescan, or double-click / right-click an item for actions." }
    "Toast.CopiedSummary"         = @{ Zh = "已將完整診斷摘要複製到剪貼簿。"; En = "Diagnostic summary copied to clipboard." }
    "Toast.CopiedItem"            = @{ Zh = "已複製選取項目的詳細資訊到剪貼簿。"; En = "Selected item details copied to clipboard." }
    "Toast.ClipboardFailed"       = @{ Zh = "無法存取剪貼簿，請稍後再試。"; En = "Unable to access clipboard; please try again." }
    "Toast.OpenLocationFailed"    = @{ Zh = "找不到該項目的對應檔案路徑，或檔案已移除。"; En = "Could not locate the file path on disk for this item." }

    "Action.CloseSelectedDefault" = @{ Zh = "處置選取項目"; En = "Resolve Selected" }
    "Action.EndProcess"           = @{ Zh = "關閉選取程序"; En = "End Process" }
    "Action.OpenServices"         = @{ Zh = "開啟服務管理"; En = "Open Services" }
    "Action.XboxRepair"           = @{ Zh = "開啟 Xbox 修復"; En = "Xbox Repair" }
    "Action.RebootInfo"           = @{ Zh = "檢視重開機說明"; En = "Reboot Info" }
    "Action.CloseAll"             = @{ Zh = "一鍵關閉風險"; En = "Close All Risks" }
    "Action.CloseAllCount"        = @{ Zh = "一鍵關閉風險 ({0})"; En = "Close All ({0})" }
    "Action.Rescan"               = @{ Zh = "重新掃描"; En = "Rescan" }
    "Action.ExitWindow"           = @{ Zh = "關閉視窗"; En = "Close" }
    "Action.LaunchGame"           = @{ Zh = "啟動遊戲"; En = "Launch Game" }

    "Menu.OpenLocation"           = @{ Zh = "開啟檔案位置"; En = "Open File Location" }
    "Menu.CopyDetail"             = @{ Zh = "複製項目資訊 (Ctrl+C)"; En = "Copy Details (Ctrl+C)" }

    "XboxDlg.Title"               = @{ Zh = "Xbox 環境診斷與修復"; En = "Xbox Diagnostics & Repair" }
    "XboxDlg.ColStatus"           = @{ Zh = "狀態"; En = "Status" }
    "XboxDlg.ColType"             = @{ Zh = "類型"; En = "Type" }
    "XboxDlg.ColComponent"        = @{ Zh = "元件名稱"; En = "Component" }
    "XboxDlg.ColDetail"           = @{ Zh = "診斷結果"; En = "Details" }
    "XboxDlg.Note"                = @{ Zh = "微軟官方修復工具：https://aka.ms/GamingRepairTool（啟動時會由系統詢問系統管理員權限）"; En = "Official Microsoft Repair Tool: https://aka.ms/GamingRepairTool (Prompts Windows UAC when launched)" }
    "XboxDlg.BtnDownloadRun"      = @{ Zh = "下載並執行修復工具"; En = "Download & Run Tool" }

    "XboxDlg.BtnOpenXboxApp"      = @{ Zh = "開啟 Xbox 應用程式"; En = "Open Xbox App" }

    "XboxDlg.BtnRecheck"          = @{ Zh = "重新檢測"; En = "Re-check" }
    "XboxDlg.BannerSkippedTitle"  = @{ Zh = "目前已略過 Xbox 環境自動檢測"; En = "Xbox Auto-Check is Skipped" }
    "XboxDlg.BannerSkippedSub"    = @{ Zh = "點擊「重新檢測」可立即執行診斷，或直接使用下方官方修復工具。"; En = "Click 'Re-check' to run diagnostics now, or use the official repair options below." }
    "XboxDlg.BannerHealthyTitle"  = @{ Zh = "Xbox 與遊戲服務環境正常"; En = "Xbox & Gaming Services Healthy" }
    "XboxDlg.BannerHealthySub"    = @{ Zh = "所有必要服務與套件皆就緒。若遊戲內仍無法登入或同步存檔，可使用下方官方工具修復。"; En = "All required services and packages are ready. Use the repair tool below if sign-in issues persist." }
    "XboxDlg.BannerWarnTitle"     = @{ Zh = "偵測到 {0} 項 Xbox 環境異常"; En = "{0} Xbox Environment Issue(s) Found" }
    "XboxDlg.BannerWarnSub"       = @{ Zh = "建議點擊「下載並執行修復工具」修復遊戲服務與 Xbox 登入元件。"; En = "Click 'Download & Run Tool' below to repair Gaming Services and Xbox components." }
    "XboxDlg.Downloading"         = @{ Zh = "正在從微軟伺服器下載 GamingRepairTool.exe..."; En = "Downloading GamingRepairTool.exe from Microsoft..." }
    "XboxDlg.Verifying"           = @{ Zh = "正在驗證 Microsoft 數位簽章..."; En = "Verifying Microsoft Authenticode signature..." }
    "XboxDlg.Rescanning"          = @{ Zh = "正在重新檢測 Xbox 與遊戲服務..."; En = "Re-checking Xbox and Gaming Services..." }
    "XboxDlg.RescanningStage"     = @{ Zh = "正在檢測第 {0}/5 階段：{1}"; En = "Scanning stage {0}/5: {1}" }
}

function Get-Text {
    <#
    .SYNOPSIS
        Retrieves a localized string by key from $script:LocalizationTable and formats it if args are provided.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Key,
        [object[]]$FormatArgs
    )

    if (-not $script:LocalizationTable.Contains($Key)) {
        return $Key
    }

    $entry = $script:LocalizationTable[$Key]
    $template = if ($script:CurrentLang -eq "zh-TW") { $entry.Zh } else { $entry.En }

    if ($FormatArgs -and $FormatArgs.Count -gt 0) {
        return ($template -f $FormatArgs)
    }
    return $template
}

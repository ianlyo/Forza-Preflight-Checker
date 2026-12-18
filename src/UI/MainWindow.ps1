# ==============================================================================
# Main Window Controller (Async Scan, 5-Stage Stepper, Filters & Shortcuts)
# ==============================================================================

function Start-PreflightGui {
    <#
    .SYNOPSIS
        Initializes and displays the main WPF dark-mode pre-flight window.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$RootPath,
        [Parameter(Mandatory = $true)][string]$SrcRoot,
        [int[]]$SelfPids = @(),
        [int]$AutoCloseGuiSeconds = 0
    )

    $window = Import-WpfWindowXaml -XamlFileName "MainWindow.xaml"
    Enable-DarkTitleBar -WpfWindow $window

    # Control references
    $statusBanner     = $window.FindName("StatusBanner")
    $statusIconBadge  = $window.FindName("StatusIconBadge")
    $statusIconPath   = $window.FindName("StatusIconPath")
    $txtStatusTitle   = $window.FindName("TxtStatusTitle")
    $txtStatusSub     = $window.FindName("TxtStatusSub")
    $txtScanMeta      = $window.FindName("TxtScanMeta")
    $btnCopySummary   = $window.FindName("BtnCopySummary")
    $btnOpenLogs      = $window.FindName("BtnOpenLogs")
    $scanProgressBar  = $window.FindName("ScanProgressBar")

    $stageWidgets = @(
        @{ Card = $window.FindName("StageCard1"); Dot = $window.FindName("DotStage1"); Name = $window.FindName("TxtStage1Name"); State = $window.FindName("TxtStage1State") },
        @{ Card = $window.FindName("StageCard2"); Dot = $window.FindName("DotStage2"); Name = $window.FindName("TxtStage2Name"); State = $window.FindName("TxtStage2State") },
        @{ Card = $window.FindName("StageCard3"); Dot = $window.FindName("DotStage3"); Name = $window.FindName("TxtStage3Name"); State = $window.FindName("TxtStage3State") },
        @{ Card = $window.FindName("StageCard4"); Dot = $window.FindName("DotStage4"); Name = $window.FindName("TxtStage4Name"); State = $window.FindName("TxtStage4State") },
        @{ Card = $window.FindName("StageCard5"); Dot = $window.FindName("DotStage5"); Name = $window.FindName("TxtStage5Name"); State = $window.FindName("TxtStage5State") }
    )

    $xboxBanner       = $window.FindName("XboxBanner")

    $xboxDot          = $window.FindName("XboxDot")
    $txtXboxStatus    = $window.FindName("TxtXboxStatus")
    $chkSkipXbox      = $window.FindName("ChkSkipXbox")
    $btnXboxRepair    = $window.FindName("BtnXboxRepair")

    $txtXboxRepairButton  = $window.FindName("TxtXboxRepairButton")

    $lblPlatform      = $window.FindName("LblPlatform")
    $cmbPlatform      = $window.FindName("CmbPlatform")
    $platformDot      = $window.FindName("PlatformDot")
    $txtPlatformHint  = $window.FindName("TxtPlatformHint")
    $btnBrowseCustom  = $window.FindName("BtnBrowseCustom")

    $tabFilterAll     = $window.FindName("TabFilterAll")
    $tabFilterBlock   = $window.FindName("TabFilterBlocking")
    $tabFilterXbox    = $window.FindName("TabFilterXbox")
    $txtScanStats     = $window.FindName("TxtScanStats")

    $lstIssues        = $window.FindName("LstIssues")
    $mnuPrimaryAction = $window.FindName("MnuPrimaryAction")
    $mnuOpenLocation  = $window.FindName("MnuOpenLocation")
    $mnuCopyDetail    = $window.FindName("MnuCopyDetail")
    $pnlScanningState = $window.FindName("PnlScanningState")
    $txtScanningTitle = $window.FindName("TxtScanningTitle")
    $txtScanningSub   = $window.FindName("TxtScanningSub")
    $pnlEmptyState    = $window.FindName("PnlEmptyState")
    $emptyIconBadge   = $window.FindName("EmptyIconBadge")
    $emptyIconPath    = $window.FindName("EmptyIconPath")
    $txtEmptyState    = $window.FindName("TxtEmptyState")
    $txtEmptySub      = $window.FindName("TxtEmptySub")

    $txtHint          = $window.FindName("TxtHint")
    $btnCloseSelected = $window.FindName("BtnCloseSelected")
    $btnCloseAll      = $window.FindName("BtnCloseAll")
    $btnRescan        = $window.FindName("BtnRescan")
    $txtRescan        = $window.FindName("TxtRescan")
    $btnLaunch        = $window.FindName("BtnLaunch")
    $txtLaunch        = $window.FindName("TxtLaunch")
    $mainRescanIcon   = $window.FindName("MainRescanIcon")
    $mainLaunchIcon   = $window.FindName("MainLaunchIcon")

    Register-ListViewColumnAutoStretch -ListView $lstIssues -StretchColumnIndex 3 -MinWidth 240

    # Window state
    $uiState = @{
        UiReady             = $false
        IsScanning          = $false
        CurrentScanResult   = $null
        CurrentPlatformPlan = $null
        ActiveFilter        = "All"
        AutoCloseArmed      = ($AutoCloseGuiSeconds -gt 0)
        ScanTimer           = $null
        ScanPowerShell      = $null
        ScanRunspace        = $null
        ScanSync            = $null
        ToastTimer          = $null
        AutoCloseTimer      = $null
    }

    # Static localized labels
    $window.Title              = Get-Text -Key "App.WindowTitle"
    $btnCopySummary.Content    = Get-Text -Key "Header.CopySummary"
    $btnCopySummary.ToolTip    = Get-Text -Key "Header.CopySummaryTip"
    $btnOpenLogs.Content       = Get-Text -Key "Header.OpenLogs"
    $btnOpenLogs.ToolTip       = Get-Text -Key "Header.OpenLogsTip"
    $chkSkipXbox.Content       = Get-Text -Key "Xbox.SkipCheck"
    $txtXboxRepairButton.Text  = Get-Text -Key "Xbox.RepairBtn"


    $lblPlatform.Text          = Get-Text -Key "Platform.Label"
    $btnBrowseCustom.Content   = Get-Text -Key "Platform.Browse"
    $txtScanningTitle.Text     = Get-Text -Key "Overlay.ScanningTitle"
    $txtScanningSub.Text       = Get-Text -Key "Overlay.ScanningSub"
    $txtHint.Text              = Get-Text -Key "Hint.Default"
    $btnCloseSelected.Content  = Get-Text -Key "Action.CloseSelectedDefault"
    $btnCloseAll.Content       = Get-Text -Key "Action.CloseAll"
    $txtRescan.Text            = Get-Text -Key "Action.Rescan"
    $txtLaunch.Text            = Get-Text -Key "Action.LaunchGame"
    Set-IconGeometry -PathElement $mainRescanIcon -IconKey "Refresh"
    Set-IconGeometry -PathElement $mainLaunchIcon -IconKey "Play"
    $mnuPrimaryAction.Header   = Get-Text -Key "Action.CloseSelectedDefault"
    $mnuOpenLocation.Header    = Get-Text -Key "Menu.OpenLocation"
    $mnuCopyDetail.Header      = Get-Text -Key "Menu.CopyDetail"

    $gridCols = ($lstIssues.View).Columns
    $gridCols[0].Header = Get-Text -Key "Grid.Level"
    $gridCols[1].Header = Get-Text -Key "Grid.Category"
    $gridCols[2].Header = Get-Text -Key "Grid.Target"
    $gridCols[3].Header = Get-Text -Key "Grid.Detail"

    for ($i = 0; $i -lt $stageWidgets.Count; $i++) {
        $stageWidgets[$i].Name.Text  = Get-Text -Key ("Stage.{0}.Title" -f ($i + 1))
        $stageWidgets[$i].State.Text = Get-Text -Key "Stage.State.Waiting"
    }

    $txtStatusTitle.Text = Get-Text -Key "Status.PreparingTitle"
    $txtStatusSub.Text   = Get-Text -Key "Status.PreparingSub"
    $txtScanMeta.Text    = Get-Text -Key "Status.MetaScanning"
    $txtXboxStatus.Text  = Get-Text -Key "Xbox.Waiting"
    $txtScanStats.Text   = Get-Text -Key "Stats.Waiting"
    $tabFilterAll.Content   = Get-Text -Key "Filter.All" -FormatArgs @(0)
    $tabFilterBlock.Content = Get-Text -Key "Filter.Blocking" -FormatArgs @(0)
    $tabFilterXbox.Content  = Get-Text -Key "Filter.Xbox" -FormatArgs @(0)
    Set-IconGeometry -PathElement $statusIconPath -IconKey "Scanning"

    # Platform choices dropdown
    $platformChoices = @(
        @{ Mode = "Auto";   Label = (Get-Text -Key "Platform.ChoiceAuto") },
        @{ Mode = "Steam";  Label = "Steam" },
        @{ Mode = "Xbox";   Label = "Xbox / Microsoft Store" },
        @{ Mode = "Custom"; Label = (Get-Text -Key "Platform.ChoiceCustom") }
    )
    $selectedIdx = 0
    for ($idx = 0; $idx -lt $platformChoices.Count; $idx++) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $platformChoices[$idx].Label
        $item.Tag = $platformChoices[$idx].Mode
        [void]$cmbPlatform.Items.Add($item)
        if ($platformChoices[$idx].Mode -eq $script:UserSettings.Platform) {
            $selectedIdx = $idx
        }
    }
    $cmbPlatform.SelectedIndex = $selectedIdx
    $chkSkipXbox.IsChecked = [bool]$script:UserSettings.SkipXboxCheck

    # Toast helper on TxtHint
    # Dynamic title bar: window title suffix + Windows 11 caption color reflect the scan result
    $setResultTitle = {
        param([string]$Tone, [object[]]$TitleArgs = @())
        $suffix = Get-Text -Key "Title.$Tone" -FormatArgs $TitleArgs
        $window.Title = "$(Get-Text -Key 'App.WindowTitle') · $suffix"
        Set-TitleBarColor -WpfWindow $window -CaptionHex (Get-TitleToneColor -Tone $Tone) -Animate
    }

    $showToast = {
        param([string]$Message, [string]$HexColor = "#4ADE80")
        if ($uiState.ToastTimer) {
            try { $uiState.ToastTimer.Stop() } catch {}
        }
        $txtHint.Text = $Message
        $txtHint.Foreground = Get-Brush $HexColor

        $t = New-Object System.Windows.Threading.DispatcherTimer
        $t.Interval = [TimeSpan]::FromSeconds(3.2)
        $t.Add_Tick({
            param($sender, $e)
            $sender.Stop()
            $txtHint.Text = Get-Text -Key "Hint.Default"
            $txtHint.Foreground = Get-Brush "#94A3B8"
        })
        $uiState.ToastTimer = $t
        $t.Start()
    }

    $getSelectedPlatformMode = {
        if ($cmbPlatform.SelectedItem -and $cmbPlatform.SelectedItem.Tag) {
            return [string]$cmbPlatform.SelectedItem.Tag
        }
        return "Auto"
    }

    $updatePlatformBarState = {
        $mode = & $getSelectedPlatformMode
        $btnBrowseCustom.Visibility = if ($mode -eq "Custom") {
            [System.Windows.Visibility]::Visible
        } else {
            [System.Windows.Visibility]::Collapsed
        }
        $plan = Resolve-PlatformLaunchPlan -PlatformMode $mode -CustomPath $script:UserSettings.CustomLaunchPath -RootPath $RootPath
        $uiState.CurrentPlatformPlan = $plan
        $txtPlatformHint.Text = $plan.HintText
        $txtPlatformHint.ToolTip = if ($plan.TargetDisplay) { $plan.TargetDisplay } else { $plan.HintText }
        $platformDot.Fill = switch ($plan.ReadyState) {
            "Ready"       { Get-Brush "#22C55E" }
            "NeedsAction" { Get-Brush "#F59E0B" }
            default       { Get-Brush "#EF4444" }
        }
    }

    $selectCustomLaunchFile = {
        $ofd = New-Object Microsoft.Win32.OpenFileDialog
        $ofd.Title = Select-Text -Zh "選擇遊戲執行檔或平台啟動捷徑" -En "Select Game Executable or Launcher Shortcut"
        $ofd.Filter = Select-Text `
            -Zh "遊戲執行檔或捷徑 (*.exe;*.lnk;*.url)|*.exe;*.lnk;*.url|所有檔案 (*.*)|*.*" `
            -En "Game Executable or Shortcut (*.exe;*.lnk;*.url)|*.exe;*.lnk;*.url|All Files (*.*)|*.*"
        $ofd.DereferenceLinks = $false
        if ($script:UserSettings.CustomLaunchPath) {
            $prevDir = [System.IO.Path]::GetDirectoryName($script:UserSettings.CustomLaunchPath)
            if ($prevDir -and (Test-Path -LiteralPath $prevDir)) {
                $ofd.InitialDirectory = $prevDir
            }
        }
        if ($ofd.ShowDialog($window) -eq $true) {
            if (Test-IsSelfScriptPath -CandidatePath $ofd.FileName -RootPath $RootPath) {
                [void](Show-AppDialog `
                    -Title (Select-Text -Zh "無效的啟動目標" -En "Invalid Launch Target") `
                    -Message (Select-Text -Zh "不可選擇檢查工具本身作為啟動目標，請選擇遊戲執行檔或桌面平台捷徑。" -En "Cannot select this checker itself. Please pick your game executable or launcher shortcut.") `
                    -Buttons "OK" -Tone "Warn" -OwnerWindow $window)
                return $false
            }
            $script:UserSettings.CustomLaunchPath = $ofd.FileName
            Save-UserSettings -SelectedPlatform (& $getSelectedPlatformMode) -SelectedCustomPath $script:UserSettings.CustomLaunchPath -SelectedSkipXbox ([bool]$chkSkipXbox.IsChecked)
            & $updatePlatformBarState
            return $true
        }
        return $false
    }

    $updateSelectedActionState = {
        $sel = $lstIssues.SelectedItem
        if (-not $sel) {
            $btnCloseSelected.IsEnabled = $false
            $btnCloseSelected.Content = Get-Text -Key "Action.CloseSelectedDefault"
            $btnCloseSelected.Background = Get-Brush "#7F1D1D"
            $btnCloseSelected.BorderBrush = Get-Brush "#DC2626"
            $mnuPrimaryAction.IsEnabled = $false
            $mnuOpenLocation.IsEnabled = $false
            $mnuCopyDetail.IsEnabled = $false
            return
        }

        $btnCloseSelected.IsEnabled = $true
        $mnuPrimaryAction.IsEnabled = $true
        $mnuCopyDetail.IsEnabled = $true
        $hasFileOnDisk = ($sel.FilePath -and (Test-Path -LiteralPath $sel.FilePath -PathType Leaf))
        $mnuOpenLocation.IsEnabled = [bool]$hasFileOnDisk

        switch ($sel.Category) {
            "Xbox" {
                $label = Get-Text -Key "Action.XboxRepair"
                $btnCloseSelected.Content = $label
                $btnCloseSelected.Background = Get-Brush "#78350F"
                $btnCloseSelected.BorderBrush = Get-Brush "#D97706"
                $mnuPrimaryAction.Header = $label
            }
            "Service" {
                $label = Get-Text -Key "Action.OpenServices"
                $btnCloseSelected.Content = $label
                $btnCloseSelected.Background = Get-Brush "#1E3A5F"
                $btnCloseSelected.BorderBrush = Get-Brush "#0284C7"
                $mnuPrimaryAction.Header = $label
            }
            "Driver" {
                $label = Get-Text -Key "Action.RebootInfo"
                $btnCloseSelected.Content = $label
                $btnCloseSelected.Background = Get-Brush "#581C87"
                $btnCloseSelected.BorderBrush = Get-Brush "#A855F7"
                $mnuPrimaryAction.Header = $label
            }
            default {
                $label = Get-Text -Key "Action.EndProcess"
                $btnCloseSelected.Content = $label
                $btnCloseSelected.Background = Get-Brush "#7F1D1D"
                $btnCloseSelected.BorderBrush = Get-Brush "#DC2626"
                $mnuPrimaryAction.Header = $label
            }
        }
    }

    $applyIssueFilter = {
        $scan = $uiState.CurrentScanResult
        if (-not $scan) { return }

        $allItems = @($scan.Items)
        $blockingCount = @($allItems | Where-Object { $_.IsBlocking }).Count
        $xboxCount = @($allItems | Where-Object { $_.Category -eq "Xbox" }).Count

        $tabFilterAll.Content   = Get-Text -Key "Filter.All" -FormatArgs @($allItems.Count)
        $tabFilterBlock.Content = Get-Text -Key "Filter.Blocking" -FormatArgs @($blockingCount)
        $tabFilterXbox.Content  = Get-Text -Key "Filter.Xbox" -FormatArgs @($xboxCount)

        $filtered = switch ($uiState.ActiveFilter) {
            "Blocking" { @($allItems | Where-Object { $_.IsBlocking }) }
            "Xbox"     { @($allItems | Where-Object { $_.Category -eq "Xbox" }) }
            default    { $allItems }
        }

        $lstIssues.ItemsSource = $null
        $filtered = @($filtered)
        $lstIssues.ItemsSource = [object[]]$filtered

        if ($filtered.Count -eq 0) {
            $pnlEmptyState.Visibility = [System.Windows.Visibility]::Visible
            if ($allItems.Count -eq 0) {
                $emptyIconBadge.Background  = Get-Brush "#082F1A"
                $emptyIconBadge.BorderBrush = Get-Brush "#15803D"
                $emptyIconPath.Stroke       = Get-Brush "#4ADE80"
                Set-IconGeometry -PathElement $emptyIconPath -IconKey "ShieldCheck"
                $txtEmptyState.Text = Get-Text -Key "Overlay.EmptyCleanTitle"
                $txtEmptySub.Text   = Get-Text -Key "Overlay.EmptyCleanSub"
            } else {
                $emptyIconBadge.Background  = Get-Brush "#1E222E"
                $emptyIconBadge.BorderBrush = Get-Brush "#383C4D"
                $emptyIconPath.Stroke       = Get-Brush "#94A3B8"
                Set-IconGeometry -PathElement $emptyIconPath -IconKey "Info"
                $txtEmptyState.Text = Get-Text -Key "Overlay.EmptyFilterTitle"
                $txtEmptySub.Text   = Get-Text -Key "Overlay.EmptyFilterSub"
            }
        } else {
            $pnlEmptyState.Visibility = [System.Windows.Visibility]::Collapsed
        }

        & $updateSelectedActionState
    }

    $updateStageCardsLive = {
        param([int]$ActiveStage)
        for ($i = 0; $i -lt $stageWidgets.Count; $i++) {
            $stageNum = $i + 1
            $w = $stageWidgets[$i]
            if ($stageNum -lt $ActiveStage) {
                $w.Card.Background  = Get-Brush "#14261E"
                $w.Card.BorderBrush = Get-Brush "#1E563B"
                $w.Dot.Fill         = Get-Brush "#22C55E"
                $w.State.Foreground = Get-Brush "#86EFAC"
                $w.State.Text       = Get-Text -Key "Stage.State.Clean"
            } elseif ($stageNum -eq $ActiveStage) {
                $w.Card.Background  = Get-Brush "#152538"
                $w.Card.BorderBrush = Get-Brush "#0284C7"
                $w.Dot.Fill         = Get-Brush "#38BDF8"
                $w.State.Foreground = Get-Brush "#7DD3FC"
                $w.State.Text       = Get-Text -Key "Stage.State.Scanning"
            } else {
                $w.Card.Background  = Get-Brush "#171921"
                $w.Card.BorderBrush = Get-Brush "#282B37"
                $w.Dot.Fill         = Get-Brush "#64748B"
                $w.State.Foreground = Get-Brush "#94A3B8"
                $w.State.Text       = Get-Text -Key "Stage.State.Waiting"
            }
        }
    }

    $renderCompletedScanState = {
        $scan = $uiState.CurrentScanResult
        if (-not $scan) { return }

        # Stage stepper final cards
        foreach ($st in $scan.StageResults) {
            $idx = [int]$st.StageNumber - 1
            if ($idx -lt 0 -or $idx -ge $stageWidgets.Count) { continue }
            $w = $stageWidgets[$idx]
            switch ($st.State) {
                "Clean" {
                    $w.Card.Background  = Get-Brush "#10231A"
                    $w.Card.BorderBrush = Get-Brush "#166534"
                    $w.Dot.Fill         = Get-Brush "#22C55E"
                    $w.State.Foreground = Get-Brush "#86EFAC"
                    $w.State.Text       = Get-Text -Key "Stage.State.Clean"
                }
                "Critical" {
                    $w.Card.Background  = Get-Brush "#2D0A4E"
                    $w.Card.BorderBrush = Get-Brush "#9333EA"
                    $w.Dot.Fill         = Get-Brush "#C084FC"
                    $w.State.Foreground = Get-Brush "#E9D5FF"
                    $w.State.Text       = Get-Text -Key "Stage.State.Critical" -FormatArgs @($st.IssueCount)
                }
                "Blocked" {
                    $w.Card.Background  = Get-Brush "#380D0D"
                    $w.Card.BorderBrush = Get-Brush "#DC2626"
                    $w.Dot.Fill         = Get-Brush "#F87171"
                    $w.State.Foreground = Get-Brush "#FCA5A5"
                    $w.State.Text       = Get-Text -Key "Stage.State.Blocked" -FormatArgs @($st.IssueCount)
                }
                "Warning" {
                    $w.Card.Background  = Get-Brush "#351C06"
                    $w.Card.BorderBrush = Get-Brush "#D97706"
                    $w.Dot.Fill         = Get-Brush "#FBBF24"
                    $w.State.Foreground = Get-Brush "#FCD34D"
                    $w.State.Text       = Get-Text -Key "Stage.State.Warning" -FormatArgs @($st.IssueCount)
                }
                default {
                    $w.Card.Background  = Get-Brush "#191B22"
                    $w.Card.BorderBrush = Get-Brush "#333745"
                    $w.Dot.Fill         = Get-Brush "#71717A"
                    $w.State.Foreground = Get-Brush "#A1A1AA"
                    $w.State.Text       = Get-Text -Key "Stage.State.Skipped"
                }
            }
        }

        # Stats & meta
        $secText = [Math]::Round($scan.DurationMs / 1000.0, 2).ToString("0.00")
        $txtScanMeta.Text = Get-Text -Key "Status.MetaFormat" -FormatArgs @($scan.CompletedAt, $secText)

        $statsText = Get-Text -Key "Stats.Summary" -FormatArgs @($scan.ProcessCount, $scan.ServiceCount, $scan.DriverCount)
        if ($scan.DriverCount -eq 0) {
            $statsText += Get-Text -Key "Stats.DriverUnavailable"
        }
        $txtScanStats.Text = $statsText

        # Xbox bar
        if ($scan.XboxSkipped) {
            $xboxBanner.Background     = Get-Brush "#171921"
            $xboxBanner.BorderBrush    = Get-Brush "#282B37"
            $xboxDot.Fill              = Get-Brush "#71717A"
            $btnXboxRepair.Background  = Get-Brush "#242733"
            $btnXboxRepair.BorderBrush = Get-Brush "#383C4D"
            $txtXboxStatus.Text        = Get-Text -Key "Xbox.Skipped"
        } elseif ($scan.XboxReport.IsHealthy) {
            $xboxBanner.Background     = Get-Brush "#171921"
            $xboxBanner.BorderBrush    = Get-Brush "#282B37"
            $xboxDot.Fill              = Get-Brush "#22C55E"
            $btnXboxRepair.Background  = Get-Brush "#242733"
            $btnXboxRepair.BorderBrush = Get-Brush "#383C4D"
            $txtXboxStatus.Text        = Get-Text -Key "Xbox.Healthy"
        } else {
            $xboxBanner.Background     = Get-Brush "#381B06"
            $xboxBanner.BorderBrush    = Get-Brush "#D97706"
            $xboxDot.Fill              = Get-Brush "#F59E0B"
            $btnXboxRepair.Background  = Get-Brush "#B45309"
            $btnXboxRepair.BorderBrush = Get-Brush "#F59E0B"
            $txtXboxStatus.Text        = Get-Text -Key "Xbox.Warning" -FormatArgs @($scan.XboxWarnCount)
        }

        # Hero status banner
        if ($scan.CriticalCount -gt 0) {
            $statusBanner.Background    = Get-Brush "#3B0764"
            $statusBanner.BorderBrush   = Get-Brush "#9333EA"
            $statusIconBadge.Background = Get-Brush "#581C87"
            Set-IconGeometry -PathElement $statusIconPath -IconKey "Lock"
            & $setResultTitle "Critical"
            $txtStatusTitle.Text = Get-Text -Key "Status.CriticalTitle"
            $txtStatusSub.Text   = Get-Text -Key "Status.CriticalSub"
        } elseif ($scan.BlockCount -gt 0) {
            $statusBanner.Background    = Get-Brush "#450A0A"
            $statusBanner.BorderBrush   = Get-Brush "#DC2626"
            $statusIconBadge.Background = Get-Brush "#7F1D1D"
            Set-IconGeometry -PathElement $statusIconPath -IconKey "Lock"
            & $setResultTitle "Blocked" @($scan.BlockCount)
            $txtStatusTitle.Text = Get-Text -Key "Status.BlockedTitle" -FormatArgs @($scan.BlockCount)
            $txtStatusSub.Text   = Get-Text -Key "Status.BlockedSub"
        } elseif ($scan.XboxWarnCount -gt 0) {
            $statusBanner.Background    = Get-Brush "#422006"
            $statusBanner.BorderBrush   = Get-Brush "#D97706"
            $statusIconBadge.Background = Get-Brush "#78350F"
            Set-IconGeometry -PathElement $statusIconPath -IconKey "Alert"
            & $setResultTitle "XboxWarn"
            $txtStatusTitle.Text = Get-Text -Key "Status.XboxWarnTitle"
            $txtStatusSub.Text   = Get-Text -Key "Status.XboxWarnSub"
        } else {
            $statusBanner.Background    = Get-Brush "#082F1A"
            $statusBanner.BorderBrush   = Get-Brush "#15803D"
            $statusIconBadge.Background = Get-Brush "#14532D"
            Set-IconGeometry -PathElement $statusIconPath -IconKey "ShieldCheck"
            & $setResultTitle "Clean"
            $txtStatusTitle.Text = if ($scan.XboxSkipped) { Get-Text -Key "Status.CleanAntiCheatTitle" } else { Get-Text -Key "Status.CleanAllTitle" }
            $txtStatusSub.Text   = Get-Text -Key "Status.CleanSub"
        }

        $closableProcs = @($scan.Items | Where-Object { $_.ProcessId -gt 0 })
        $btnCloseAll.IsEnabled = ($closableProcs.Count -gt 0)
        $btnCloseAll.Content = if ($closableProcs.Count -gt 0) {
            Get-Text -Key "Action.CloseAllCount" -FormatArgs @($closableProcs.Count)
        } else {
            Get-Text -Key "Action.CloseAll"
        }

        if ($scan.CriticalCount -gt 0 -or $scan.BlockCount -gt 0) {
            $script:ExitCode = 2
            $btnLaunch.IsEnabled = $false
        } else {
            $script:ExitCode = 0
            $btnLaunch.IsEnabled = $true
        }

        & $updatePlatformBarState
        & $applyIssueFilter
    }

    $cleanupAsyncScan = {
        if ($uiState.ScanTimer) {
            try { $uiState.ScanTimer.Stop() } catch {}
            $uiState.ScanTimer = $null
        }
        if ($uiState.ScanPowerShell) {
            try { $uiState.ScanPowerShell.Dispose() } catch {}
            $uiState.ScanPowerShell = $null
        }
        if ($uiState.ScanRunspace) {
            try { $uiState.ScanRunspace.Close(); $uiState.ScanRunspace.Dispose() } catch {}
            $uiState.ScanRunspace = $null
        }
        $uiState.ScanSync = $null
    }

    $startAsyncScan = {
        if ($uiState.IsScanning) { return }
        & $cleanupAsyncScan

        $uiState.IsScanning = $true
        $window.Cursor = [System.Windows.Input.Cursors]::Wait
        $btnRescan.IsEnabled = $false
        $btnLaunch.IsEnabled = $false
        $btnCloseSelected.IsEnabled = $false
        $btnCloseAll.IsEnabled = $false
        $chkSkipXbox.IsEnabled = $false

        $lstIssues.ItemsSource = $null
        $pnlEmptyState.Visibility = [System.Windows.Visibility]::Collapsed
        $pnlScanningState.Visibility = [System.Windows.Visibility]::Visible

        $statusBanner.Background    = Get-Brush "#1B2230"
        $statusBanner.BorderBrush   = Get-Brush "#334155"
        $statusIconBadge.Background = Get-Brush "#1E3A5F"
        Set-IconGeometry -PathElement $statusIconPath -IconKey "Scanning"
        $txtStatusTitle.Text = Get-Text -Key "Status.ScanningTitle"
        $txtStatusSub.Text   = Get-Text -Key "Status.ScanningSub" -FormatArgs @(1, (Get-Text -Key "Stage.1.Title"))
        $txtScanMeta.Text    = Get-Text -Key "Status.MetaScanning"
        & $setResultTitle "Scanning"
        $scanProgressBar.Value = 0
        $scanProgressBar.Visibility = [System.Windows.Visibility]::Visible
        & $updateStageCardsLive 1

        $skipXboxNow = [bool]$chkSkipXbox.IsChecked
        $syncState = [hashtable]::Synchronized(@{
            CurrentStage     = 1
            IsDone           = $false
            Result           = $null
            PlatformSnapshot = $null
            ErrorText        = ""
        })

        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
        $rs.Open()

        $ps = [powershell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript({
            param($SrcDir, $LangCode, $ParentSelfPids, $SkipXboxFlag, $Sync)
            try {
                . (Join-Path $SrcDir "Config\AppConfig.ps1")
                . (Join-Path $SrcDir "Config\LocalizationStrings.ps1")
                . (Join-Path $SrcDir "Core\ProcessManager.ps1")
                . (Join-Path $SrcDir "Core\PlatformLauncher.ps1")
                . (Join-Path $SrcDir "Core\ScanEngine.ps1")

                $script:CurrentLang = $LangCode
                $Sync.PlatformSnapshot = Update-PlatformEnvironmentSnapshot
                $Sync.Result = Invoke-EnvironmentScan -SkipXbox ([bool]$SkipXboxFlag) -SelfPids $ParentSelfPids -ProgressState $Sync
            } catch {
                $Sync.ErrorText = $_.Exception.Message
            } finally {
                $Sync.IsDone = $true
            }
        }).AddArgument($SrcRoot).AddArgument($script:CurrentLang).AddArgument($SelfPids).AddArgument($skipXboxNow).AddArgument($syncState)

        $uiState.ScanSync = $syncState
        $uiState.ScanRunspace = $rs
        $uiState.ScanPowerShell = $ps
        [void]$ps.BeginInvoke()

        $pollTimer = New-Object System.Windows.Threading.DispatcherTimer
        $pollTimer.Interval = [TimeSpan]::FromMilliseconds(60)
        $pollTimer.Add_Tick({
            param($sender, $e)
            $sync = $uiState.ScanSync
            if (-not $sync) { return }

            $curStage = [int]$sync.CurrentStage
            if ($curStage -ge 1 -and $curStage -le 5) {
                $scanProgressBar.Value = $curStage
                $stageTitle = Get-Text -Key ("Stage.{0}.Title" -f $curStage)
                $txtStatusSub.Text = Get-Text -Key "Status.ScanningSub" -FormatArgs @($curStage, $stageTitle)
                & $updateStageCardsLive $curStage
            }

            if (-not $sync.IsDone) { return }

            $finalSync = $sync
            & $cleanupAsyncScan
            $uiState.IsScanning = $false
            $window.Cursor = [System.Windows.Input.Cursors]::Arrow
            $scanProgressBar.Visibility = [System.Windows.Visibility]::Collapsed
            $pnlScanningState.Visibility = [System.Windows.Visibility]::Collapsed
            $btnRescan.IsEnabled = $true
            $chkSkipXbox.IsEnabled = $true

            if ($finalSync.ErrorText) {
                $script:ExitCode = 1
                Show-FatalError -Message $finalSync.ErrorText -OwnerWindow $window
                return
            }

            if ($finalSync.PlatformSnapshot) {
                $script:CachedPlatformSnapshot = $finalSync.PlatformSnapshot
            }

            $scan = $finalSync.Result
            $uiState.CurrentScanResult = $scan

            $xboxLogZh = if ($scan.XboxSkipped) { "Xbox 狀態=已略過" } else { "Xbox 警告=$($scan.XboxWarnCount)" }
            $xboxLogEn = if ($scan.XboxSkipped) { "xbox=skipped" } else { "xboxWarnings=$($scan.XboxWarnCount)" }
            Write-LocalizedLog `
                -Zh "環境掃描完成（$($scan.DurationMs) ms）：$($scan.ProcessCount) 個程序 / $($scan.ServiceCount) 項服務 / $($scan.DriverCount) 個驅動；核心驅動=$($scan.CriticalCount)，阻擋項目=$($scan.BlockCount)，$xboxLogZh" `
                -En "Scan completed ($($scan.DurationMs) ms): $($scan.ProcessCount) procs / $($scan.ServiceCount) svcs / $($scan.DriverCount) drivers; critical=$($scan.CriticalCount), blocked=$($scan.BlockCount), $xboxLogEn" `
                -Level "INFO"

            & $renderCompletedScanState

            if ($uiState.AutoCloseArmed) {
                $uiState.AutoCloseArmed = $false
                $acTimer = New-Object System.Windows.Threading.DispatcherTimer
                $acTimer.Interval = [TimeSpan]::FromSeconds($AutoCloseGuiSeconds)
                $acTimer.Add_Tick({
                    param($acSender, $acArgs)
                    $acSender.Stop()
                    $window.Close()
                })
                $uiState.AutoCloseTimer = $acTimer
                $acTimer.Start()
            }
        })
        $uiState.ScanTimer = $pollTimer
        $pollTimer.Start()
    }

    # Shared Xbox Diagnostics Modal launcher (eliminates duplicate callback code)
    $openXboxDiagnosticsModal = {
        if (-not $uiState.CurrentScanResult) { return }
        Show-XboxRepairDialog `
            -OwnerWindow $window `
            -InitialScanResult $uiState.CurrentScanResult `
            -SrcRoot $SrcRoot `
            -LangCode $script:CurrentLang `
            -SelfPids $SelfPids `
            -OnRescanStarted {
                if ($chkSkipXbox.IsChecked) {
                    $chkSkipXbox.IsChecked = $false
                    $script:UserSettings.SkipXboxCheck = $false
                    Save-UserSettings -SelectedPlatform (& $getSelectedPlatformMode) -SelectedCustomPath $script:UserSettings.CustomLaunchPath -SelectedSkipXbox $false
                }
            } `
            -OnRescanRequested {
                param($freshScan, $freshSnap)
                $script:CachedPlatformSnapshot = $freshSnap
                $uiState.CurrentScanResult = $freshScan
                & $renderCompletedScanState
            }
    }

    # When a close attempt fails and we are not elevated, offer to relaunch as administrator.
    # Single combined dialog: lists failed items and offers elevation (or plain info if already admin).
    $offerElevation = {
        param(
            [string[]]$FailedNames,
            [int[]]$FailedPids = @()
        )
        $failText = ($FailedNames | ForEach-Object { "- $_" }) -join "`n"
        if (Test-IsAdministrator) {
            [void](Show-AppDialog `
                -Title (Select-Text -Zh "關閉失敗" -En "Failed to Close") `
                -Message (Select-Text -Zh "以下項目無法關閉，請手動結束：`n`n$failText" -En "Could not close the following item(s). Please end them manually:`n`n$failText") `
                -Buttons "OK" -Tone "Warn" -OwnerWindow $window)
            return $false
        }
        $wantElevate = Show-AppDialog `
            -Title (Select-Text -Zh "需要系統管理員權限" -En "Administrator Rights Required") `
            -Message (Select-Text `
                -Zh "以下項目因權限不足無法關閉：`n`n$failText`n`n是否以系統管理員身分重新啟動本工具？（將顯示 UAC 確認視窗，授權後會自動繼續關閉）" `
                -En "These items could not be closed (insufficient permissions):`n`n$failText`n`nRestart as administrator? (A UAC prompt will appear; after approval, closing will continue automatically.)") `
            -Buttons "OKCancel" -Tone "Warn" -OwnerWindow $window
        if ($wantElevate) {
            if (Restart-AsAdministrator -ScriptPath (Join-Path $script:RootPath "Check-Before-Forza.ps1") -TargetPids $FailedPids) {
                $window.Close()
                return $true
            } else {
                [void](Show-AppDialog `
                    -Title (Select-Text -Zh "提升權限失敗" -En "Elevation Failed") `
                    -Message (Select-Text -Zh "無法以系統管理員身分啟動（可能已取消 UAC）。" -En "Could not start as administrator (UAC may have been cancelled).") `
                    -Buttons "OK" -Tone "Warn" -OwnerWindow $window)
            }
        }
        return $false
    }

    $invokePrimaryActionOnSelected = {
        $selected = $lstIssues.SelectedItem
        if (-not $selected) { return }

        if ($selected.Category -eq "Xbox") {
            & $openXboxDiagnosticsModal
            return
        }

        if ($selected.Category -eq "Driver") {
            [void](Show-AppDialog `
                -Title (Select-Text -Zh "需要重新開機" -En "Reboot Required") `
                -Message (Select-Text -Zh "「$($selected.TargetName)」屬於核心驅動，無法透過關閉程式卸載，請直接重新開機。" -En "'$($selected.TargetName)' is a kernel driver and cannot be closed as an app. Please reboot Windows.") `
                -Buttons "OK" -Tone "Warn" -OwnerWindow $window)
            return
        }

        if ($selected.Category -eq "Service") {
            $openSvc = Show-AppDialog `
                -Title (Select-Text -Zh "開啟 Windows 服務管理" -En "Open Windows Services") `
                -Message (Select-Text `
                    -Zh "「$($selected.TargetName)」屬於背景服務，需於系統服務主控台停止。`n是否立即開啟「服務 (services.msc)」？" `
                    -En "'$($selected.TargetName)' is a background service. Open Windows Services (services.msc) so you can stop it?") `
                -Buttons "OKCancel" -Tone "Info" -OwnerWindow $window
            if ($openSvc) {
                [void](Open-WindowsServicesManager)
            }
            return
        }

        $confirmed = Show-AppDialog `
            -Title (Select-Text -Zh "確認關閉程序" -En "Confirm Process Termination") `
            -Message (Select-Text -Zh "確定要關閉以下程序嗎？`n`n$($selected.TargetName)`n（若有未儲存資料請先存檔）" -En "Terminate this process?`n`n$($selected.TargetName)`n(Save any unsaved work first.)") `
            -Buttons "OKCancel" -Tone "Warn" -OwnerWindow $window
        if ($confirmed) {
            $ok = Close-TargetProcess -TargetPid $selected.ProcessId
            if (-not $ok) {
                if (& $offerElevation @($selected.TargetName) @([int]$selected.ProcessId)) { return }
            }
            Start-Sleep -Milliseconds 350
            & $startAsyncScan
        }
    }

    $copySelectedIssueToClipboard = {
        $sel = $lstIssues.SelectedItem
        if (-not $sel) { return }
        try {
            $txt = "[$($sel.Level)] $($sel.TypeLabel) | $($sel.TargetName) | $($sel.Detail)"
            if ($sel.FilePath) { $txt += " | $($sel.FilePath)" }
            [System.Windows.Clipboard]::SetText($txt)
            & $showToast (Get-Text -Key "Toast.CopiedItem") "#4ADE80"
        } catch {
            & $showToast (Get-Text -Key "Toast.ClipboardFailed") "#FBBF24"
        }
    }

    $requestConfirmedGameLaunch = {
        if ($uiState.IsScanning) { return }
        $mode = & $getSelectedPlatformMode
        if ($mode -eq "Custom" -and (-not $script:UserSettings.CustomLaunchPath)) {
            if (-not (& $selectCustomLaunchFile)) { return }
        }

        $plan = Resolve-PlatformLaunchPlan -PlatformMode $mode -CustomPath $script:UserSettings.CustomLaunchPath -RootPath $RootPath
        if (-not $plan.CanLaunch) {
            if ($plan.Kind -eq "CustomEmpty") {
                if (-not (& $selectCustomLaunchFile)) { return }
                $plan = Resolve-PlatformLaunchPlan -PlatformMode $mode -CustomPath $script:UserSettings.CustomLaunchPath -RootPath $RootPath
            }
            if (-not $plan.CanLaunch) {
                $errTitle = Select-Text -Zh "無法啟動遊戲" -En "Cannot Launch Game"
                $errBody = if ($plan.ErrorMessage) { $plan.ErrorMessage } else { $plan.HintText }
                [void](Show-AppDialog -Title $errTitle -Message $errBody -Buttons "OK" -Tone "Warn" -OwnerWindow $window)
                return
            }
        }

        $confirmTitle = Select-Text -Zh "確認啟動遊戲" -En "Confirm Game Launch"
        $confirmBody = Select-Text `
            -Zh "環境檢查已通過。`n`n啟動平台：$($plan.PlatformLabel)`n啟動目標：$($plan.TargetDisplay)" `
            -En "Environment checks passed.`n`nPlatform: $($plan.PlatformLabel)`nTarget: $($plan.TargetDisplay)"
        if ($plan.ConfirmNote) {
            $confirmBody += "`n`n$($plan.ConfirmNote)"
        }
        $confirmBody += Select-Text `
            -Zh "`n`n按下「確定」後將立即啟動，按「取消」則不啟動。" `
            -En "`n`nPress 'OK' to launch now, or 'Cancel' to stay in this window."

        $userConfirmed = Show-AppDialog `
            -Title $confirmTitle `
            -Message $confirmBody `
            -Buttons "OKCancel" `
            -Tone "Confirm" `
            -OwnerWindow $window

        if (-not $userConfirmed) { return }

        try {
            Write-LocalizedLog `
                -Zh "使用者已確認啟動，正在透過「$($plan.PlatformLabel)」開啟目標：$($plan.TargetDisplay)" `
                -En "User confirmed launch via '$($plan.PlatformLabel)': $($plan.TargetDisplay)" `
                -Level "SUCCESS"
            Invoke-PlatformLaunchPlan -Plan $plan
            $script:ExitCode = 0
            $window.Close()
        } catch {
            $script:ExitCode = 1
            Show-FatalError -Message $_.Exception.Message -OwnerWindow $window
        }
    }

    # Event wiring
    & $updatePlatformBarState

    $cmbPlatform.Add_SelectionChanged({
        if (-not $uiState.UiReady) { return }
        $mode = & $getSelectedPlatformMode
        $script:UserSettings.Platform = $mode
        Save-UserSettings -SelectedPlatform $mode -SelectedCustomPath $script:UserSettings.CustomLaunchPath -SelectedSkipXbox ([bool]$chkSkipXbox.IsChecked)
        & $updatePlatformBarState
    })

    $btnBrowseCustom.Add_Click({ [void](& $selectCustomLaunchFile) })

    $tabFilterAll.Add_Checked({
        if (-not $uiState.UiReady) { return }
        $uiState.ActiveFilter = "All"
        & $applyIssueFilter
    })
    $tabFilterBlock.Add_Checked({
        if (-not $uiState.UiReady) { return }
        $uiState.ActiveFilter = "Blocking"
        & $applyIssueFilter
    })
    $tabFilterXbox.Add_Checked({
        if (-not $uiState.UiReady) { return }
        $uiState.ActiveFilter = "Xbox"
        & $applyIssueFilter
    })

    $lstIssues.Add_SelectionChanged({ & $updateSelectedActionState })
    $lstIssues.Add_MouseDoubleClick({
        if ($lstIssues.SelectedItem) {
            & $invokePrimaryActionOnSelected
        }
    })

    $mnuPrimaryAction.Add_Click({ & $invokePrimaryActionOnSelected })
    $mnuOpenLocation.Add_Click({
        $sel = $lstIssues.SelectedItem
        if ($sel -and (Open-TargetFileLocation -FilePath $sel.FilePath)) { return }
        & $showToast (Get-Text -Key "Toast.OpenLocationFailed") "#FBBF24"
    })
    $mnuCopyDetail.Add_Click({ & $copySelectedIssueToClipboard })

    $btnCopySummary.Add_Click({
        if (-not $uiState.CurrentScanResult) { return }
        try {
            $reportText = Format-DiagnosticSummary -ScanResult $uiState.CurrentScanResult -PlatformPlan $uiState.CurrentPlatformPlan
            [System.Windows.Clipboard]::SetText($reportText)
            & $showToast (Get-Text -Key "Toast.CopiedSummary") "#4ADE80"
        } catch {
            & $showToast (Get-Text -Key "Toast.ClipboardFailed") "#FBBF24"
        }
    })

    $btnOpenLogs.Add_Click({
        [void](Open-TargetFileLocation -FilePath $script:LogDir)
    })

    $chkSkipXbox.Add_Click({
        if (-not $uiState.UiReady) { return }
        $isSkipped = [bool]$chkSkipXbox.IsChecked
        $script:UserSettings.SkipXboxCheck = $isSkipped
        Save-UserSettings -SelectedPlatform (& $getSelectedPlatformMode) -SelectedCustomPath $script:UserSettings.CustomLaunchPath -SelectedSkipXbox $isSkipped
        if ($isSkipped) {
            Write-LocalizedLog -Zh "使用者已勾選「略過檢測」Xbox 環境。" -En "User enabled 'Skip' for Xbox environment check." -Level "INFO"
        } else {
            Write-LocalizedLog -Zh "使用者已取消「略過檢測」，恢復 Xbox 環境檢查。" -En "User disabled 'Skip'; resuming Xbox environment check." -Level "INFO"
        }
        & $startAsyncScan
    })

    $btnXboxRepair.Add_Click({ & $openXboxDiagnosticsModal })
    $btnCloseSelected.Add_Click({ & $invokePrimaryActionOnSelected })

    $btnCloseAll.Add_Click({
        if (-not $uiState.CurrentScanResult -or $uiState.IsScanning) { return }
        $targets = @($uiState.CurrentScanResult.Items | Where-Object { $_.ProcessId -gt 0 })
        if ($targets.Count -eq 0) { return }

        $nameList = ($targets | ForEach-Object { "- $($_.TargetName)" }) -join "`n"
        $confirmed = Show-AppDialog `
            -Title (Select-Text -Zh "確認一鍵關閉" -En "Confirm Close All") `
            -Message (Select-Text -Zh "確定要關閉以下 $($targets.Count) 個程序嗎？`n`n$nameList" -En "Terminate these $($targets.Count) process(es)?`n`n$nameList") `
            -Buttons "OKCancel" -Tone "Warn" -OwnerWindow $window
        if ($confirmed) {
            $failed = @()
            $failedPids = @()
            foreach ($t in $targets) {
                if (-not (Close-TargetProcess -TargetPid $t.ProcessId)) {
                    $failed += $t.TargetName
                    $failedPids += [int]$t.ProcessId
                }
            }
            if ($failed.Count -gt 0) {
                if (& $offerElevation $failed $failedPids) { return }
            }
            Start-Sleep -Milliseconds 400
            & $startAsyncScan
        }
    })

    $btnRescan.Add_Click({ & $startAsyncScan })
    $btnLaunch.Add_Click({ & $requestConfirmedGameLaunch })

    # Keyboard shortcuts: F5 = Rescan, Delete = End Process, Ctrl+C = Copy Row
    $window.Add_PreviewKeyDown({
        param($sender, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::F5 -and (-not $uiState.IsScanning)) {
            & $startAsyncScan
            $e.Handled = $true
            return
        }
        if ($e.Key -eq [System.Windows.Input.Key]::Delete -and (-not $uiState.IsScanning)) {
            $sel = $lstIssues.SelectedItem
            if ($sel -and $sel.ProcessId -gt 0) {
                & $invokePrimaryActionOnSelected
                $e.Handled = $true
            }
            return
        }
        if ($e.Key -eq [System.Windows.Input.Key]::C -and
            ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0) {
            if ($lstIssues.SelectedItem) {
                & $copySelectedIssueToClipboard
                $e.Handled = $true
            }
        }
    })

    $window.Add_ContentRendered({
        $uiState.UiReady = $true
        & $startAsyncScan
    })

    $window.Add_Closed({
        & $cleanupAsyncScan
        if ($uiState.ToastTimer) { try { $uiState.ToastTimer.Stop() } catch {} }
        if ($uiState.AutoCloseTimer) { try { $uiState.AutoCloseTimer.Stop() } catch {} }
    })

    [void]$window.ShowDialog()
}

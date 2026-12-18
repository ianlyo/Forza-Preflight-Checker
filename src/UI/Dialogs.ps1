# ==============================================================================
# Dark-Mode Confirmation Dialogs & Xbox Repair Diagnostics Dialog
# ==============================================================================

function Remove-StaleRepairToolDownloads {
    param(
        [int]$RetentionDays = 7,
        [string]$TempRoot = ""
    )

    $tempRoot = if ($TempRoot) { $TempRoot } else { [System.IO.Path]::GetTempPath() }
    $cutoff = (Get-Date).AddDays(-[Math]::Max(1, $RetentionDays))
    foreach ($directory in @(Get-ChildItem -LiteralPath $tempRoot -Directory -Force -ErrorAction SilentlyContinue)) {
        $ownershipMarker = Join-Path $directory.FullName '.forza-preflight-temp'
        if ($directory.Name -notmatch '^Forza-Preflight-RepairTool-[0-9a-f]{32}$' -or
            $directory.LastWriteTime -ge $cutoff -or -not (Test-Path -LiteralPath $ownershipMarker -PathType Leaf)) {
            continue
        }
        try { Remove-Item -LiteralPath $directory.FullName -Recurse -Force -ErrorAction Stop } catch {}
    }
}

function Show-AppDialog {
    <#
    .SYNOPSIS
        Displays a dark-mode, strictly single-language modal confirmation or alert dialog.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet("OK", "OKCancel")][string]$Buttons = "OK",
        [ValidateSet("Info", "Warn", "Error", "Confirm")][string]$Tone = "Info",
        $OwnerWindow = $null,
        [string]$OkText = "",
        [string]$CancelText = ""
    )

    $dlg = Import-WpfWindowXaml -XamlFileName "AppDialog.xaml"
    Enable-DarkTitleBar -WpfWindow $dlg

    if ($OwnerWindow -and $OwnerWindow.IsVisible) {
        $dlg.Owner = $OwnerWindow
        $dlg.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterOwner
    } else {
        $dlg.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen
    }

    $dlg.Title      = $Title
    $toneBar        = $dlg.FindName("ToneBar")
    $toneIconBadge  = $dlg.FindName("ToneIconBadge")
    $toneIconPath   = $dlg.FindName("ToneIconPath")
    $txtHeading     = $dlg.FindName("TxtDlgHeading")
    $txtBody        = $dlg.FindName("TxtDlgBody")
    $btnOk          = $dlg.FindName("BtnDlgOk")
    $btnCancel      = $dlg.FindName("BtnDlgCancel")

    $txtHeading.Text = $Title
    $txtBody.Text    = $Message

    switch ($Tone) {
        "Confirm" {
            $toneBar.Background       = Get-Brush "#082F1A"
            $toneBar.BorderBrush      = Get-Brush "#15803D"
            $toneIconBadge.Background = Get-Brush "#14532D"
            Set-IconGeometry -PathElement $toneIconPath -IconKey "ShieldCheck"
            $btnOk.Background         = Get-Brush "#15803D"
            $btnOk.BorderBrush        = Get-Brush "#22C55E"
        }
        "Warn" {
            $toneBar.Background       = Get-Brush "#422006"
            $toneBar.BorderBrush      = Get-Brush "#D97706"
            $toneIconBadge.Background = Get-Brush "#78350F"
            Set-IconGeometry -PathElement $toneIconPath -IconKey "Alert"
            $btnOk.Background         = Get-Brush "#B45309"
            $btnOk.BorderBrush        = Get-Brush "#F59E0B"
        }
        "Error" {
            $toneBar.Background       = Get-Brush "#450A0A"
            $toneBar.BorderBrush      = Get-Brush "#DC2626"
            $toneIconBadge.Background = Get-Brush "#7F1D1D"
            Set-IconGeometry -PathElement $toneIconPath -IconKey "Lock"
            $btnOk.Background         = Get-Brush "#991B1B"
            $btnOk.BorderBrush        = Get-Brush "#EF4444"
        }
        default {
            $toneBar.Background       = Get-Brush "#1B2230"
            $toneBar.BorderBrush      = Get-Brush "#334155"
            $toneIconBadge.Background = Get-Brush "#1E3A5F"
            Set-IconGeometry -PathElement $toneIconPath -IconKey "Info"
            $btnOk.Background         = Get-Brush "#0E7490"
            $btnOk.BorderBrush        = Get-Brush "#06B6D4"
        }
    }

    $btnOk.Content     = if ($OkText) { $OkText } else { Get-Text -Key "Common.OK" }
    $btnCancel.Content = if ($CancelText) { $CancelText } else { Get-Text -Key "Common.Cancel" }

    if ($Buttons -eq "OKCancel") {
        $btnCancel.Visibility = [System.Windows.Visibility]::Visible
    }

    $script:LastDialogConfirmed = $false
    $btnOk.Add_Click({
        $script:LastDialogConfirmed = $true
        $dlg.Close()
    })
    $btnCancel.Add_Click({
        $script:LastDialogConfirmed = $false
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
    return [bool]$script:LastDialogConfirmed
}

function Show-FatalError {
    param([string]$Message, $OwnerWindow = $null)

    Write-LocalizedLog `
        -Zh "腳本執行發生錯誤：$Message（詳細記錄：$($script:LogPath)）" `
        -En "Script error occurred: $Message (Details logged to: $($script:LogPath))" `
        -Level "ERROR"

    if (-not $CheckOnly) {
        $body = Select-Text `
            -Zh "執行時發生錯誤，詳細記錄已寫入：`n$($script:LogPath)`n`n錯誤內容：`n$Message" `
            -En "An error occurred. Details logged to:`n$($script:LogPath)`n`nError:`n$Message"
        $title = Get-Text -Key "App.DialogTitleError"
        [void](Show-AppDialog -Title $title -Message $body -Buttons "OK" -Tone "Error" -OwnerWindow $OwnerWindow)
    }
}

function Show-XboxRepairDialog {
    <#
    .SYNOPSIS
        Displays the 10-component Xbox environment diagnostics window with async download
        and Microsoft Authenticode signature verification for GamingRepairTool.exe.
    #>
    param(
        [Parameter(Mandatory = $true)]$OwnerWindow,
        [Parameter(Mandatory = $true)]$InitialScanResult,
        [Parameter(Mandatory = $true)][string]$SrcRoot,
        [Parameter(Mandatory = $true)][string]$LangCode,
        [int[]]$SelfPids = @(),
        [Parameter(Mandatory = $true)][scriptblock]$OnRescanRequested,
        [scriptblock]$OnRescanStarted
    )

    Remove-StaleRepairToolDownloads
    $cfg = Get-PreflightAppConfig
    $dlg = Import-WpfWindowXaml -XamlFileName "XboxRepairDialog.xaml"
    $dlg.Owner = $OwnerWindow
    Enable-DarkTitleBar -WpfWindow $dlg

    $xboxDlgBanner        = $dlg.FindName("XboxDlgBanner")
    $txtXboxDlgTitle      = $dlg.FindName("TxtXboxDlgTitle")
    $txtXboxDlgSub        = $dlg.FindName("TxtXboxDlgSub")
    $lstXboxComponents    = $dlg.FindName("LstXboxComponents")
    $mnuXboxCopy          = $dlg.FindName("MnuXboxCopy")
    $pnlRepairProgress    = $dlg.FindName("PnlRepairProgress")
    $txtRepairProgress    = $dlg.FindName("TxtRepairProgress")
    $txtXboxRepairNote    = $dlg.FindName("TxtXboxRepairNote")
    $btnDownloadRunRepair = $dlg.FindName("BtnDownloadRunRepair")
    $downloadRepairIcon   = $dlg.FindName("DownloadRepairIcon")
    $txtDownloadRunRepair = $dlg.FindName("TxtDownloadRunRepair")
    $btnOpenXboxApp       = $dlg.FindName("BtnOpenXboxApp")
    $txtOpenXboxApp       = $dlg.FindName("TxtOpenXboxApp")
    $btnXboxRecheck       = $dlg.FindName("BtnXboxRecheck")
    $xboxRecheckIcon      = $dlg.FindName("XboxRecheckIcon")
    $txtXboxRecheck       = $dlg.FindName("TxtXboxRecheck")
    $btnXboxClose         = $dlg.FindName("BtnXboxClose")
    $xboxCloseIcon        = $dlg.FindName("XboxCloseIcon")
    $txtXboxClose         = $dlg.FindName("TxtXboxClose")

    Register-ListViewColumnAutoStretch -ListView $lstXboxComponents -StretchColumnIndex 3 -MinWidth 220

    $dlg.Title                    = Get-Text -Key "XboxDlg.Title"
    $cols                         = ($lstXboxComponents.View).Columns
    $cols[0].Header               = Get-Text -Key "XboxDlg.ColStatus"
    $cols[1].Header               = Get-Text -Key "XboxDlg.ColType"
    $cols[2].Header               = Get-Text -Key "XboxDlg.ColComponent"
    $cols[3].Header               = Get-Text -Key "XboxDlg.ColDetail"
    $mnuXboxCopy.Header           = Get-Text -Key "Menu.CopyDetail"
    $txtXboxRepairNote.Text       = Get-Text -Key "XboxDlg.Note"
    $txtDownloadRunRepair.Text = Get-Text -Key "XboxDlg.BtnDownloadRun"
    $txtOpenXboxApp.Text       = Get-Text -Key "XboxDlg.BtnOpenXboxApp"
    $txtXboxRecheck.Text       = Get-Text -Key "XboxDlg.BtnRecheck"
    $txtXboxClose.Text         = Get-Text -Key "Common.Close"

    Set-IconGeometry -PathElement $downloadRepairIcon -IconKey "Download"
    Set-IconGeometry -PathElement $xboxRecheckIcon -IconKey "Refresh"
    Set-IconGeometry -PathElement $xboxCloseIcon -IconKey "Close"

    $bindXboxReport = {
        param($report)
        $lstXboxComponents.ItemsSource = $null
        $lstXboxComponents.ItemsSource = $report.Components
        if ($report.IsSkipped) {
            $xboxDlgBanner.Background    = Get-Brush "#18181B"
            $xboxDlgBanner.BorderBrush   = Get-Brush "#52525B"
            $txtXboxDlgTitle.Text = Get-Text -Key "XboxDlg.BannerSkippedTitle"
            $txtXboxDlgSub.Text   = Get-Text -Key "XboxDlg.BannerSkippedSub"
        } elseif ($report.IsHealthy) {
            $xboxDlgBanner.Background    = Get-Brush "#082F1A"
            $xboxDlgBanner.BorderBrush   = Get-Brush "#15803D"
            $txtXboxDlgTitle.Text = Get-Text -Key "XboxDlg.BannerHealthyTitle"
            $txtXboxDlgSub.Text   = Get-Text -Key "XboxDlg.BannerHealthySub"
        } else {
            $xboxDlgBanner.Background    = Get-Brush "#422006"
            $xboxDlgBanner.BorderBrush   = Get-Brush "#D97706"
            $txtXboxDlgTitle.Text = Get-Text -Key "XboxDlg.BannerWarnTitle" -FormatArgs @($report.WarningCount)
            $txtXboxDlgSub.Text   = Get-Text -Key "XboxDlg.BannerWarnSub"
        }
    }

    & $bindXboxReport $InitialScanResult.XboxReport

    $copySelectedComponent = {
        $sel = $lstXboxComponents.SelectedItem
        if (-not $sel) { return }
        try {
            $txt = "[$($sel.StatusLabel)] $($sel.ComponentType) | $($sel.Name) | $($sel.Detail)"
            [System.Windows.Clipboard]::SetText($txt)
        } catch {}
    }

    $mnuXboxCopy.Add_Click({ & $copySelectedComponent })
    $dlg.Add_PreviewKeyDown({
        param($sender, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::C -and
            ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -ne 0) {
            if ($lstXboxComponents.SelectedItem) {
                & $copySelectedComponent
                $e.Handled = $true
            }
        }
    })

    $activeDownload = @{
        Timer      = $null
        PowerShell = $null
        Runspace   = $null
        Async      = $null
        Sync       = $null
    }

    $cleanupDownload = {
        if ($activeDownload.Timer) {
            try { $activeDownload.Timer.Stop() } catch {}
            $activeDownload.Timer = $null
        }
        if ($activeDownload.PowerShell) {
            try { $activeDownload.PowerShell.Dispose() } catch {}
            $activeDownload.PowerShell = $null
        }
        if ($activeDownload.Runspace) {
            try { $activeDownload.Runspace.Close(); $activeDownload.Runspace.Dispose() } catch {}
            $activeDownload.Runspace = $null
        }
        $activeDownload.Async = $null
        $activeDownload.Sync = $null
    }

    $btnDownloadRunRepair.Add_Click({
        $msg = Select-Text `
            -Zh "即將從微軟官方網址下載並啟動 GamingRepairTool.exe：`n$($cfg.GamingRepairToolUrl)`n`n下載後將自動驗證 Microsoft 數位簽章，按下「確定」後才會開始下載與啟動。" `
            -En "Download and launch GamingRepairTool.exe from Microsoft?`n$($cfg.GamingRepairToolUrl)`n`nMicrosoft Authenticode signature will be verified before launch. Press 'OK' to proceed."
        $cap = Select-Text -Zh "確認執行官方修復工具" -En "Run Official Repair Tool"
        $confirmed = Show-AppDialog -Title $cap -Message $msg -Buttons "OKCancel" -Tone "Info" -OwnerWindow $dlg
        if (-not $confirmed) { return }

        Write-LocalizedLog `
            -Zh "使用者請求下載微軟官方修復工具：$($cfg.GamingRepairToolUrl)" `
            -En "User initiated download of official Gaming Services Repair Tool: $($cfg.GamingRepairToolUrl)" `
            -Level "INFO"

        $btnDownloadRunRepair.IsEnabled = $false
        $btnXboxRecheck.IsEnabled = $false
        $pnlRepairProgress.Visibility = [System.Windows.Visibility]::Visible
        $txtRepairProgress.Text = Get-Text -Key "XboxDlg.Downloading"

        $repairTempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("Forza-Preflight-RepairTool-{0}" -f ([guid]::NewGuid().ToString("N")))
        $tempExe = Join-Path $repairTempDir "GamingRepairTool.exe"
        New-Item -ItemType Directory -Path $repairTempDir -Force | Out-Null
        New-Item -ItemType File -Path (Join-Path $repairTempDir '.forza-preflight-temp') -Force | Out-Null
        $syncState = [hashtable]::Synchronized(@{
            Phase     = "Downloading"
            IsDone    = $false
            Success   = $false
            ErrorText = ""
            SigStatus = ""
            TempExe   = $tempExe
        })

        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
        $rs.Open()

        $ps = [powershell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript({
            param($Url, $OutFile, $Sync)
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -ErrorAction Stop

                $Sync.Phase = "Verifying"
                $sig = Get-AuthenticodeSignature -FilePath $OutFile -ErrorAction Stop
                $Sync.SigStatus = "$($sig.Status)"
                if ($sig.Status -ne "Valid" -or ($sig.SignerCertificate.Subject -notmatch "Microsoft")) {
                    if (Test-Path -LiteralPath $OutFile) {
                        Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
                    }
                    $failedDirectory = Split-Path -Parent $OutFile
                    if ($failedDirectory -and (Test-Path -LiteralPath $failedDirectory -PathType Container)) {
                        Remove-Item -LiteralPath $failedDirectory -Recurse -Force -ErrorAction SilentlyContinue
                    }
                    $Sync.Success = $false
                    $Sync.ErrorText = "SIGNATURE_INVALID:$($sig.Status)"
                } else {
                    $Sync.Success = $true
                }
            } catch {
                $Sync.Success = $false
                $Sync.ErrorText = $_.Exception.Message
                $failedDirectory = Split-Path -Parent $OutFile
                if ($failedDirectory -and (Test-Path -LiteralPath $failedDirectory -PathType Container)) {
                    Remove-Item -LiteralPath $failedDirectory -Recurse -Force -ErrorAction SilentlyContinue
                }
            } finally {
                $Sync.IsDone = $true
            }
        }).AddArgument($cfg.GamingRepairToolUrl).AddArgument($tempExe).AddArgument($syncState)

        $activeDownload.Sync = $syncState
        $activeDownload.Runspace = $rs
        $activeDownload.PowerShell = $ps
        $activeDownload.Async = $ps.BeginInvoke()

        $pollTimer = New-Object System.Windows.Threading.DispatcherTimer
        $pollTimer.Interval = [TimeSpan]::FromMilliseconds(80)
        $pollTimer.Add_Tick({
            param($sender, $e)
            if (-not $activeDownload.Sync) { return }

            if ($activeDownload.Sync.Phase -eq "Verifying") {
                $txtRepairProgress.Text = Get-Text -Key "XboxDlg.Verifying"
            }
            if (-not $activeDownload.Sync.IsDone) { return }

            $resultSync = $activeDownload.Sync
            & $cleanupDownload
            $pnlRepairProgress.Visibility = [System.Windows.Visibility]::Collapsed
            $btnDownloadRunRepair.IsEnabled = $true
            $btnXboxRecheck.IsEnabled = $true

            if ($resultSync.Success) {
                try {
                    Write-LocalizedLog `
                        -Zh "已驗證 Microsoft 數位簽章，正在啟動 GamingRepairTool.exe..." `
                        -En "Microsoft digital signature verified. Launching GamingRepairTool.exe..." `
                        -Level "SUCCESS"
                    Start-Process -FilePath $resultSync.TempExe -ErrorAction Stop
                    return
                } catch {
                    $resultSync.ErrorText = $_.Exception.Message
                }
            }

            $errMsg = $resultSync.ErrorText
            if ($errMsg -like "SIGNATURE_INVALID:*") {
                $sigState = $errMsg.Substring("SIGNATURE_INVALID:".Length)
                $errMsg = Select-Text -Zh "數位簽章驗證未通過（狀態：$sigState）。" -En "Authenticode signature verification failed (Status: $sigState)."
            }

            Write-LocalizedLog `
                -Zh "下載或啟動 GamingRepairTool 失敗：$errMsg" `
                -En "Failed to download or launch GamingRepairTool: $errMsg" `
                -Level "ERROR"

            $fbMsg = Select-Text `
                -Zh "自動下載或啟動失敗：$errMsg`n是否改用瀏覽器開啟官方下載網址？" `
                -En "Download or launch failed: $errMsg`nOpen $($cfg.GamingRepairToolUrl) in your browser instead?"
            $fbCap = Select-Text -Zh "下載失敗" -En "Download Failed"
            if (Show-AppDialog -Title $fbCap -Message $fbMsg -Buttons "OKCancel" -Tone "Warn" -OwnerWindow $dlg) {
                Start-Process $cfg.GamingRepairToolUrl -ErrorAction SilentlyContinue
            }
        })
        $activeDownload.Timer = $pollTimer
        $pollTimer.Start()
    })


    $btnOpenXboxApp.Add_Click({
        $xboxPkg = Get-AppxPackage -Name "Microsoft.GamingApp" -ErrorAction SilentlyContinue
        if (-not $xboxPkg) {
            [void](Show-AppDialog `
                -Title (Select-Text -Zh "未安裝 Xbox 應用程式" -En "Xbox App Not Installed") `
                -Message (Select-Text -Zh "系統尚未安裝 Xbox 應用程式，請使用「下載並執行修復工具」。" -En "Xbox PC App is not installed. Please use 'Download & Run Tool'.") `
                -Buttons "OK" -Tone "Info" -OwnerWindow $dlg)
            return
        }

        try {
            Write-LocalizedLog `
                -Zh "正在開啟 Xbox 應用程式供使用者執行內建修復工具..." `
                -En "Opening Xbox App for built-in Gaming Services Repair Tool..." `
                -Level "INFO"
            Start-Process "xbox://" -ErrorAction Stop
            [void](Show-AppDialog `
                -Title (Select-Text -Zh "Xbox 應用程式修復步驟" -En "Xbox App Repair Steps") `
                -Message (Select-Text `
                    -Zh "Xbox 應用程式已開啟，請依序點擊：`n左上角個人資料圖示 -> 支援 -> 遊戲服務修復工具 -> 開始疑難排解。" `
                    -En "Xbox App opened. Go to:`nProfile icon -> Support -> Gaming Services Repair Tool -> Start Troubleshooting.") `
                -Buttons "OK" -Tone "Info" -OwnerWindow $dlg)
        } catch {
            Show-FatalError -Message $_.Exception.Message -OwnerWindow $dlg
        }
    })


    $activeRescan = @{
        Timer      = $null
        PowerShell = $null
        Runspace   = $null
        Sync       = $null
    }

    $cleanupRescan = {
        if ($activeRescan.Timer) {
            try { $activeRescan.Timer.Stop() } catch {}
            $activeRescan.Timer = $null
        }
        if ($activeRescan.PowerShell) {
            try { $activeRescan.PowerShell.Dispose() } catch {}
            $activeRescan.PowerShell = $null
        }
        if ($activeRescan.Runspace) {
            try { $activeRescan.Runspace.Close(); $activeRescan.Runspace.Dispose() } catch {}
            $activeRescan.Runspace = $null
        }
        $activeRescan.Sync = $null
    }

    $btnXboxRecheck.Add_Click({
        if ($activeRescan.Sync) { return }
        if ($OnRescanStarted) { & $OnRescanStarted }

        $dlg.Cursor = [System.Windows.Input.Cursors]::Wait
        $btnXboxRecheck.IsEnabled = $false
        $btnDownloadRunRepair.IsEnabled = $false
        $btnOpenXboxApp.IsEnabled = $false
        $pnlRepairProgress.Visibility = [System.Windows.Visibility]::Visible
        $txtRepairProgress.Text = Get-Text -Key "XboxDlg.Rescanning"

        $syncState = [hashtable]::Synchronized(@{
            CurrentStage = 1
            IsDone = $false
            Result = $null
            PlatformSnapshot = $null
            ErrorText = ""
        })

        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
        $rs.Open()

        $ps = [powershell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript({
            param($ScanSrcRoot, $ScanLangCode, $ParentSelfPids, $Sync)
            try {
                . (Join-Path $ScanSrcRoot "Config\AppConfig.ps1")
                . (Join-Path $ScanSrcRoot "Config\LocalizationStrings.ps1")
                . (Join-Path $ScanSrcRoot "Core\ProcessManager.ps1")
                . (Join-Path $ScanSrcRoot "Core\PlatformLauncher.ps1")
                . (Join-Path $ScanSrcRoot "Core\ScanEngine.ps1")

                $script:CurrentLang = $ScanLangCode
                $Sync.PlatformSnapshot = Update-PlatformEnvironmentSnapshot
                $Sync.Result = Invoke-EnvironmentScan -SkipXbox $false -SelfPids $ParentSelfPids -ProgressState $Sync
            } catch {
                $Sync.ErrorText = $_.Exception.Message
            } finally {
                $Sync.IsDone = $true
            }
        }).AddArgument($SrcRoot).AddArgument($LangCode).AddArgument($SelfPids).AddArgument($syncState)

        $activeRescan.Sync = $syncState
        $activeRescan.Runspace = $rs
        $activeRescan.PowerShell = $ps
        [void]$ps.BeginInvoke()

        $pollTimer = New-Object System.Windows.Threading.DispatcherTimer
        $pollTimer.Interval = [TimeSpan]::FromMilliseconds(80)
        $pollTimer.Add_Tick({
            param($sender, $e)
            $sync = $activeRescan.Sync
            if (-not $sync) { return }

            if (-not $sync.IsDone) {
                $stage = [int]$sync.CurrentStage
                if ($stage -ge 1 -and $stage -le 5) {
                    $txtRepairProgress.Text = Get-Text -Key "XboxDlg.RescanningStage" -FormatArgs @($stage, (Get-Text -Key ("Stage.{0}.Title" -f $stage)))
                }
                return
            }

            $completed = $sync
            & $cleanupRescan
            $dlg.Cursor = [System.Windows.Input.Cursors]::Arrow
            $pnlRepairProgress.Visibility = [System.Windows.Visibility]::Collapsed
            $btnXboxRecheck.IsEnabled = $true
            $btnDownloadRunRepair.IsEnabled = $true
            $btnOpenXboxApp.IsEnabled = $true

            if ($completed.ErrorText) {
                Write-LocalizedLog -Zh "Xbox 環境重新檢測失敗：$($completed.ErrorText)" -En "Xbox environment re-check failed: $($completed.ErrorText)" -Level "ERROR"
                [void](Show-AppDialog -Title (Select-Text -Zh "檢測失敗" -En "Scan Failed") -Message $completed.ErrorText -Buttons "OK" -Tone "Warn" -OwnerWindow $dlg)
                return
            }

            & $bindXboxReport $completed.Result.XboxReport
            & $OnRescanRequested $completed.Result $completed.PlatformSnapshot
        })
        $activeRescan.Timer = $pollTimer
        $pollTimer.Start()
    })

    $btnXboxClose.Add_Click({ $dlg.Close() })
    $dlg.Add_Closed({ & $cleanupDownload; & $cleanupRescan })

    [void]$dlg.ShowDialog()
}

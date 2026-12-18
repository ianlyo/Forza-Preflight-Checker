# ==============================================================================
# Five-Stage Environment & Xbox Scan Engine
# ==============================================================================

function New-ScanIssueItem {
    param(
        [string]$Category,
        [string]$TargetName,
        [int]$ProcessId,
        [string]$FilePath = "",
        [string]$LevelZh,
        [string]$LevelEn,
        [string]$TypeZh,
        [string]$TypeEn,
        [string]$DetailZh,
        [string]$DetailEn
    )
    $isZh = ($script:CurrentLang -eq "zh-TW")
    $severityKey = switch ($Category) {
        "Driver" { "Critical" }
        "Xbox"   { "Warning" }
        default  { "Blocked" }
    }
    return [PSCustomObject]@{
        Category    = $Category
        SeverityKey = $severityKey
        IsBlocking  = ($Category -ne "Xbox")
        TargetName  = $TargetName
        ProcessId   = $ProcessId
        FilePath    = $FilePath
        LevelZh     = $LevelZh
        LevelEn     = $LevelEn
        TypeZh      = $TypeZh
        TypeEn      = $TypeEn
        DetailZh    = $DetailZh
        DetailEn    = $DetailEn
        Level       = if ($isZh) { $LevelZh } else { $LevelEn }
        TypeLabel   = if ($isZh) { $TypeZh } else { $TypeEn }
        Detail      = if ($isZh) { $DetailZh } else { $DetailEn }
    }
}

function Invoke-Stage1DriverCheck {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][hashtable]$SeenKeys
    )

    $items = New-Object System.Collections.Generic.List[PSObject]
    $runningDrivers = @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue | Where-Object { $_.State -eq "Running" })

    foreach ($drv in $runningDrivers) {
        $drvText = "$($drv.Name) $($drv.DisplayName) $($drv.PathName)".ToLower()
        foreach ($kw in $Config.BlockedDriverKeywords) {
            if ($drvText -like "*$kw*") {
                $key = "DRV_$($drv.Name)"
                if (-not $SeenKeys.ContainsKey($key)) {
                    $SeenKeys[$key] = $true
                    $items.Add((New-ScanIssueItem -Category "Driver" -TargetName $drv.Name -ProcessId 0 -FilePath ([string]$drv.PathName) `
                        -LevelZh "嚴重" -LevelEn "Critical" -TypeZh "核心驅動殘留" -TypeEn "Kernel Driver" `
                        -DetailZh "命中關鍵字：$kw（關閉程式無效，請直接重新開機）" `
                        -DetailEn "Matched '$kw' (Closing apps won't unload driver; reboot PC)"))
                }
                break
            }
        }
    }

    return [PSCustomObject]@{
        Items       = $items
        DriverCount = $runningDrivers.Count
    }
}

function Invoke-Stage2ProcessCheck {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [int[]]$SelfPids = @(),
        [Parameter(Mandatory = $true)]$CimProcs,
        [Parameter(Mandatory = $true)][hashtable]$TitleMap,
        [Parameter(Mandatory = $true)][hashtable]$SeenKeys
    )

    $items = New-Object System.Collections.Generic.List[PSObject]
    $selfLookup = @{}
    foreach ($sp in $SelfPids) { $selfLookup[[int]$sp] = $true }

    foreach ($p in $CimProcs) {
        $procId = [int]$p.ProcessId
        if ($selfLookup.ContainsKey($procId)) { continue }

        $procNameNoExt = [System.IO.Path]::GetFileNameWithoutExtension($p.Name).ToLower()
        $title = if ($TitleMap.ContainsKey($procId)) { $TitleMap[$procId] } else { "" }
        $combined = "$($p.Name) $($p.ExecutablePath) $($p.CommandLine) $title".ToLower()
        $exePath = if ($p.ExecutablePath) { [string]$p.ExecutablePath } else { "" }

        $matched = $false
        foreach ($kw in $Config.BlockedProcessKeywords) {
            if ($combined -like "*$kw*") {
                $key = "PID_$procId"
                if (-not $SeenKeys.ContainsKey($key)) {
                    $SeenKeys[$key] = $true
                    $items.Add((New-ScanIssueItem -Category "Process" -TargetName "$($p.Name) (PID: $procId)" -ProcessId $procId -FilePath $exePath `
                        -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "工具或腳本程序" -TypeEn "Tool / Script" `
                        -DetailZh "命中關鍵字：$kw" -DetailEn "Matched keyword: $kw"))
                }
                $matched = $true
                break
            }
        }
        if ($matched) { continue }

        foreach ($hostGame in $Config.ModHostGameNames) {
            if ($procNameNoExt -eq $hostGame) {
                $key = "PID_$procId"
                if (-not $SeenKeys.ContainsKey($key)) {
                    $SeenKeys[$key] = $true
                    $items.Add((New-ScanIssueItem -Category "ModHost" -TargetName "$($p.Name) (PID: $procId)" -ProcessId $procId -FilePath $exePath `
                        -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "模組宿主遊戲" -TypeEn "Mod Host Game" `
                        -DetailZh "可能載入外部模組，請先完全關閉該遊戲" `
                        -DetailEn "May host external mods; please close this game first"))
                }
                break
            }
        }
    }

    return $items
}

function Invoke-Stage3ModuleCheck {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [int[]]$SelfPids = @(),
        [Parameter(Mandatory = $true)]$LiveProcs,
        [Parameter(Mandatory = $true)][hashtable]$SeenKeys
    )

    $items = New-Object System.Collections.Generic.List[PSObject]
    $selfLookup = @{}
    foreach ($sp in $SelfPids) { $selfLookup[[int]$sp] = $true }
    $sysRootPattern = if ($env:SystemRoot) { "$($env:SystemRoot.ToLower())\*" } else { "c:\windows\*" }

    foreach ($up in $LiveProcs) {
        $procId = [int]$up.Id
        if ($selfLookup.ContainsKey($procId)) { continue }
        $key = "PID_$procId"
        if ($SeenKeys.ContainsKey($key)) { continue }

        try {
            $modules = $up.Modules
        } catch {
            continue
        }

        foreach ($mod in $modules) {
            $modName = $mod.ModuleName.ToLower()
            $modPath = if ($mod.FileName) { $mod.FileName.ToLower() } else { "" }
            $rawModPath = if ($mod.FileName) { [string]$mod.FileName } else { "" }

            if ($modName -match "\.asi$") {
                $SeenKeys[$key] = $true
                $items.Add((New-ScanIssueItem -Category "Module" -TargetName "$($up.ProcessName) (PID: $procId)" -ProcessId $procId -FilePath $rawModPath `
                    -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "已載入 ASI 模組" -TypeEn "Loaded ASI" `
                    -DetailZh "載入檔案：$($mod.ModuleName)" -DetailEn "Loaded file: $($mod.ModuleName)"))
                break
            }

            if ($modName -eq "dinput8.dll" -and $modPath -notlike $sysRootPattern) {
                $SeenKeys[$key] = $true
                $items.Add((New-ScanIssueItem -Category "Module" -TargetName "$($up.ProcessName) (PID: $procId)" -ProcessId $procId -FilePath $rawModPath `
                    -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "非系統代理 DLL" -TypeEn "Proxy DLL" `
                    -DetailZh "路徑：$($mod.FileName)" -DetailEn "Path: $($mod.FileName)"))
                break
            }

            $modHit = $false
            foreach ($mkw in $Config.BlockedModuleKeywords) {
                if ($modName -like "*$mkw*") {
                    $SeenKeys[$key] = $true
                    $items.Add((New-ScanIssueItem -Category "Module" -TargetName "$($up.ProcessName) (PID: $procId)" -ProcessId $procId -FilePath $rawModPath `
                        -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "已載入模組 DLL" -TypeEn "Loaded Mod DLL" `
                        -DetailZh "載入檔案：$($mod.ModuleName)" -DetailEn "Loaded file: $($mod.ModuleName)"))
                    $modHit = $true
                    break
                }
            }
            if ($modHit) { break }
        }
    }

    return $items
}

function Invoke-Stage4ServiceCheck {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][hashtable]$SeenKeys
    )

    $items = New-Object System.Collections.Generic.List[PSObject]
    $runningServices = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.State -eq "Running" })

    foreach ($svc in $runningServices) {
        $svcText = "$($svc.Name) $($svc.DisplayName) $($svc.PathName)".ToLower()
        foreach ($kw in $Config.BlockedServiceKeywords) {
            if ($svcText -like "*$kw*") {
                $key = "SVC_$($svc.Name)"
                if (-not $SeenKeys.ContainsKey($key)) {
                    $SeenKeys[$key] = $true
                    $items.Add((New-ScanIssueItem -Category "Service" -TargetName $svc.Name -ProcessId 0 -FilePath ([string]$svc.PathName) `
                        -LevelZh "阻擋" -LevelEn "Blocked" -TypeZh "背景服務" -TypeEn "Service" `
                        -DetailZh "$($svc.DisplayName)（請於 services.msc 停止）" `
                        -DetailEn "$($svc.DisplayName) (Stop via services.msc)"))
                }
                break
            }
        }
    }

    return [PSCustomObject]@{
        Items        = $items
        ServiceCount = $runningServices.Count
    }
}

function New-XboxComponentRow {
    param(
        [string]$State,
        [string]$StatusZh,
        [string]$StatusEn,
        [string]$TypeZh,
        [string]$TypeEn,
        [string]$Name,
        [string]$DetailZh,
        [string]$DetailEn
    )
    $isZh = ($script:CurrentLang -eq "zh-TW")
    $badgeKey = switch ($State) {
        "OK"       { "OK" }
        "Optional" { "Optional" }
        default    { "Warning" }
    }
    return [PSCustomObject]@{
        State         = $State
        BadgeKey      = $badgeKey
        StatusZh      = $StatusZh
        StatusEn      = $StatusEn
        TypeZh        = $TypeZh
        TypeEn        = $TypeEn
        Name          = $Name
        DetailZh      = $DetailZh
        DetailEn      = $DetailEn
        StatusLabel   = if ($isZh) { $StatusZh } else { $StatusEn }
        ComponentType = if ($isZh) { $TypeZh } else { $TypeEn }
        Detail        = if ($isZh) { $DetailZh } else { $DetailEn }
    }
}

function Invoke-XboxEnvironmentCheck {
    param($Config = $null)

    if (-not $Config) { $Config = Get-PreflightAppConfig }
    $components = New-Object System.Collections.Generic.List[PSObject]
    $warningItems = New-Object System.Collections.Generic.List[PSObject]

    foreach ($spec in $Config.XboxServiceSpecs) {
        $svc = Get-Service -Name $spec.Name -ErrorAction SilentlyContinue
        if (-not $svc) {
            $dZh = "找不到「$($spec.ZhDesc)」服務，可能導致無法登入 Xbox Live"
            $dEn = "Service '$($spec.EnDesc)' is missing; Xbox sign-in may fail"
            $components.Add((New-XboxComponentRow -State "Warning" -StatusZh "缺失" -StatusEn "Missing" `
                -TypeZh "系統服務" -TypeEn "Service" -Name $spec.Name -DetailZh $dZh -DetailEn $dEn))
            $warningItems.Add((New-ScanIssueItem -Category "Xbox" -TargetName $spec.Name -ProcessId 0 `
                -LevelZh "警告" -LevelEn "Warning" -TypeZh "Xbox 服務缺失" -TypeEn "Xbox Service" `
                -DetailZh $dZh -DetailEn $dEn))
            continue
        }

        $startType = "$($svc.StartType)"
        $status = "$($svc.Status)"
        $statusZh = switch ($status) {
            "Running"         { "執行中" }
            "Stopped"         { "已停止" }
            "Paused"          { "已暫停" }
            "StartPending"    { "啟動中" }
            "StopPending"     { "停止中" }
            "ContinuePending" { "恢復中" }
            "PausePending"    { "暫停中" }
            default           { $status }
        }
        $startTypeZh = switch ($startType) {
            "Automatic" { "自動" }
            "Manual"    { "手動" }
            "Disabled"  { "已停用" }
            "Boot"      { "開機啟動" }
            "System"    { "系統啟動" }
            default     { $startType }
        }

        if ($startType -eq "Disabled") {
            $dZh = "「$($spec.ZhDesc)」已被停用，請啟用此服務或執行官方修復工具"
            $dEn = "'$($spec.EnDesc)' is Disabled; enable it or run the Repair Tool"
            $components.Add((New-XboxComponentRow -State "Warning" -StatusZh "已停用" -StatusEn "Disabled" `
                -TypeZh "系統服務" -TypeEn "Service" -Name $spec.Name -DetailZh $dZh -DetailEn $dEn))
            $warningItems.Add((New-ScanIssueItem -Category "Xbox" -TargetName $spec.Name -ProcessId 0 `
                -LevelZh "警告" -LevelEn "Warning" -TypeZh "Xbox 服務停用" -TypeEn "Xbox Disabled" `
                -DetailZh $dZh -DetailEn $dEn))
        } elseif ($spec.RequireRunning -and $status -ne "Running") {
            $dZh = "「$($spec.ZhDesc)」目前未執行（$statusZh），建議執行官方修復工具"
            $dEn = "'$($spec.EnDesc)' is not running ($status); repair recommended"
            $components.Add((New-XboxComponentRow -State "Warning" -StatusZh "未執行" -StatusEn "Stopped" `
                -TypeZh "系統服務" -TypeEn "Service" -Name $spec.Name -DetailZh $dZh -DetailEn $dEn))
            $warningItems.Add((New-ScanIssueItem -Category "Xbox" -TargetName $spec.Name -ProcessId 0 `
                -LevelZh "警告" -LevelEn "Warning" -TypeZh "Xbox 服務未啟動" -TypeEn "Not Running" `
                -DetailZh $dZh -DetailEn $dEn))
        } else {
            $dZh = "$($spec.ZhDesc)（狀態：$statusZh，啟動類型：$startTypeZh）"
            $dEn = "$($spec.EnDesc) (Status: $status, StartType: $startType)"
            $components.Add((New-XboxComponentRow -State "OK" -StatusZh "正常" -StatusEn "OK" `
                -TypeZh "系統服務" -TypeEn "Service" -Name $spec.Name -DetailZh $dZh -DetailEn $dEn))
        }
    }

    foreach ($pkgSpec in $Config.XboxPackageSpecs) {
        $pkgs = @(Get-AppxPackage -Name $pkgSpec.Name -ErrorAction SilentlyContinue)
        if ($pkgs.Count -eq 0) {
            if ($pkgSpec.Essential) {
                $dZh = "缺少必要套件「$($pkgSpec.ZhDesc)」，可能導致無法登入 Xbox Live"
                $dEn = "Missing essential package '$($pkgSpec.EnDesc)'; Xbox sign-in may fail"
                $components.Add((New-XboxComponentRow -State "Warning" -StatusZh "缺失" -StatusEn "Missing" `
                    -TypeZh "應用程式套件" -TypeEn "Appx Package" -Name $pkgSpec.Name -DetailZh $dZh -DetailEn $dEn))
                $warningItems.Add((New-ScanIssueItem -Category "Xbox" -TargetName $pkgSpec.Name -ProcessId 0 `
                    -LevelZh "警告" -LevelEn "Warning" -TypeZh "Xbox 套件缺失" -TypeEn "Missing Package" `
                    -DetailZh $dZh -DetailEn $dEn))
            } else {
                $dZh = "$($pkgSpec.ZhDesc) 未安裝（選用元件）"
                $dEn = "$($pkgSpec.EnDesc) not installed (optional component)"
                $components.Add((New-XboxComponentRow -State "Optional" -StatusZh "選用未裝" -StatusEn "Optional" `
                    -TypeZh "應用程式套件" -TypeEn "Appx Package" -Name $pkgSpec.Name -DetailZh $dZh -DetailEn $dEn))
            }
            continue
        }

        $primaryPkg = $pkgs[0]
        $pkgStatus = "$($primaryPkg.Status)"
        if ($pkgStatus -ne "Ok") {
            $dZh = "「$($pkgSpec.ZhDesc)」狀態異常（版本 v$($primaryPkg.Version)）"
            $dEn = "'$($pkgSpec.EnDesc)' unhealthy ($pkgStatus, v$($primaryPkg.Version))"
            $components.Add((New-XboxComponentRow -State "Warning" -StatusZh "異常" -StatusEn $pkgStatus `
                -TypeZh "應用程式套件" -TypeEn "Appx Package" -Name $pkgSpec.Name -DetailZh $dZh -DetailEn $dEn))
            $warningItems.Add((New-ScanIssueItem -Category "Xbox" -TargetName $pkgSpec.Name -ProcessId 0 `
                -LevelZh "警告" -LevelEn "Warning" -TypeZh "Xbox 套件異常" -TypeEn "Package Issue" `
                -DetailZh $dZh -DetailEn $dEn))
        } else {
            $dZh = "$($pkgSpec.ZhDesc) v$($primaryPkg.Version)"
            $dEn = "$($pkgSpec.EnDesc) v$($primaryPkg.Version)"
            $components.Add((New-XboxComponentRow -State "OK" -StatusZh "正常" -StatusEn "OK" `
                -TypeZh "應用程式套件" -TypeEn "Appx Package" -Name $pkgSpec.Name -DetailZh $dZh -DetailEn $dEn))
        }
    }

    return [PSCustomObject]@{
        IsSkipped    = $false
        Components   = $components
        WarningItems = $warningItems
        WarningCount = $warningItems.Count
        IsHealthy    = ($warningItems.Count -eq 0)
    }
}

function Invoke-EnvironmentScan {
    <#
    .SYNOPSIS
        Executes all 5 pre-flight environment scan stages and returns structured metrics,
        per-stage outcomes, and detected issues.
    #>
    param(
        [bool]$SkipXbox = $false,
        [int[]]$SelfPids = $null,
        [hashtable]$ProgressState = $null
    )

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $cfg = Get-PreflightAppConfig
    if (-not $SelfPids -or $SelfPids.Count -eq 0) {
        $SelfPids = Get-SelfProcessLineage
    }

    $items = New-Object System.Collections.Generic.List[PSObject]
    $seenKeys = @{}

    # Stage 1: Kernel Drivers
    if ($ProgressState) { $ProgressState.CurrentStage = 1 }
    $stage1 = Invoke-Stage1DriverCheck -Config $cfg -SeenKeys $seenKeys
    foreach ($it in $stage1.Items) { $items.Add($it) }

    # Collect process snapshots once for Stages 2 & 3
    if ($ProgressState) { $ProgressState.CurrentStage = 2 }
    $cimProcs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Select-Object ProcessId, Name, ExecutablePath, CommandLine)
    $liveProcs = @(Get-Process -ErrorAction SilentlyContinue)
    $titleMap = @{}
    foreach ($lp in $liveProcs) {
        $titleMap[[int]$lp.Id] = $lp.MainWindowTitle
    }

    # Stage 2: Processes & Mod-Host Games
    $stage2Items = Invoke-Stage2ProcessCheck -Config $cfg -SelfPids $SelfPids -CimProcs $cimProcs -TitleMap $titleMap -SeenKeys $seenKeys
    foreach ($it in $stage2Items) { $items.Add($it) }

    # Stage 3: Loaded Modules (.asi / proxy dinput8.dll / mod DLLs)
    if ($ProgressState) { $ProgressState.CurrentStage = 3 }
    $stage3Items = Invoke-Stage3ModuleCheck -Config $cfg -SelfPids $SelfPids -LiveProcs $liveProcs -SeenKeys $seenKeys
    foreach ($it in $stage3Items) { $items.Add($it) }

    # Stage 4: Background Services
    if ($ProgressState) { $ProgressState.CurrentStage = 4 }
    $stage4 = Invoke-Stage4ServiceCheck -Config $cfg -SeenKeys $seenKeys
    foreach ($it in $stage4.Items) { $items.Add($it) }

    # Stage 5: Xbox Environment (Skippable)
    if ($ProgressState) { $ProgressState.CurrentStage = 5 }
    if ($SkipXbox) {
        $xboxReport = [PSCustomObject]@{
            IsSkipped    = $true
            Components   = @()
            WarningItems = @()
            WarningCount = 0
            IsHealthy    = $true
        }
    } else {
        $xboxReport = Invoke-XboxEnvironmentCheck -Config $cfg
        foreach ($xWarn in $xboxReport.WarningItems) {
            $items.Add($xWarn)
        }
    }

    $sw.Stop()

    $stageResults = @(
        [PSCustomObject]@{
            StageNumber = 1
            Key         = "Drivers"
            State       = if ($stage1.Items.Count -gt 0) { "Critical" } else { "Clean" }
            IssueCount  = $stage1.Items.Count
        },
        [PSCustomObject]@{
            StageNumber = 2
            Key         = "Processes"
            State       = if ($stage2Items.Count -gt 0) { "Blocked" } else { "Clean" }
            IssueCount  = $stage2Items.Count
        },
        [PSCustomObject]@{
            StageNumber = 3
            Key         = "Modules"
            State       = if ($stage3Items.Count -gt 0) { "Blocked" } else { "Clean" }
            IssueCount  = $stage3Items.Count
        },
        [PSCustomObject]@{
            StageNumber = 4
            Key         = "Services"
            State       = if ($stage4.Items.Count -gt 0) { "Blocked" } else { "Clean" }
            IssueCount  = $stage4.Items.Count
        },
        [PSCustomObject]@{
            StageNumber = 5
            Key         = "Xbox"
            State       = if ($SkipXbox) { "Skipped" } elseif ($xboxReport.WarningCount -gt 0) { "Warning" } else { "Clean" }
            IssueCount  = $xboxReport.WarningCount
        }
    )

    return [PSCustomObject]@{
        Items         = $items
        CriticalCount = @($items | Where-Object { $_.Category -eq "Driver" }).Count
        BlockCount    = @($items | Where-Object { $_.Category -notin @("Driver", "Xbox") }).Count
        XboxWarnCount = @($items | Where-Object { $_.Category -eq "Xbox" }).Count
        XboxSkipped   = [bool]$SkipXbox
        XboxReport    = $xboxReport
        ProcessCount  = $cimProcs.Count
        ServiceCount  = $stage4.ServiceCount
        DriverCount   = $stage1.DriverCount
        StageResults  = $stageResults
        DurationMs    = [int]$sw.ElapsedMilliseconds
        CompletedAt   = (Get-Date -Format "HH:mm:ss")
    }
}

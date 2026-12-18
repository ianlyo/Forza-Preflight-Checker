# ==============================================================================
# Multi-Platform Detection, Caching & Game Launch Execution
# ==============================================================================

$script:CachedPlatformSnapshot = $null

function Get-SteamInstallPath {
    try {
        $hkcu = Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -ErrorAction SilentlyContinue
        if ($hkcu -and $hkcu.SteamPath -and (Test-Path -LiteralPath $hkcu.SteamPath)) {
            return [string]$hkcu.SteamPath
        }
    } catch {}

    try {
        $hklm = Get-ItemProperty -Path "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam" -ErrorAction SilentlyContinue
        if ($hklm -and $hklm.InstallPath -and (Test-Path -LiteralPath $hklm.InstallPath)) {
            return [string]$hklm.InstallPath
        }
    } catch {}

    return $null
}

function Test-SteamClientAvailable {
    if (Get-SteamInstallPath) { return $true }
    return (Test-Path -Path "Registry::HKEY_CLASSES_ROOT\steam")
}

function Test-SteamForzaManifestInstalled {
    $cfg = Get-PreflightAppConfig
    $steamRoot = Get-SteamInstallPath
    if (-not $steamRoot) { return $false }

    $manifestName = "appmanifest_$($cfg.SteamAppId).acf"
    $defaultManifest = Join-Path (Join-Path $steamRoot "steamapps") $manifestName
    if (Test-Path -LiteralPath $defaultManifest) { return $true }

    $vdfPath = Join-Path (Join-Path $steamRoot "steamapps") "libraryfolders.vdf"
    if (Test-Path -LiteralPath $vdfPath) {
        try {
            $vdfText = Get-Content -LiteralPath $vdfPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            $matches = [regex]::Matches($vdfText, '"path"\s+"([^"]+)"')
            foreach ($m in $matches) {
                $libPath = $m.Groups[1].Value -replace '\\\\', '\'
                $candidate = Join-Path (Join-Path $libPath "steamapps") $manifestName
                if (Test-Path -LiteralPath $candidate) { return $true }
            }
        } catch {}
    }
    return $false
}

function Find-XboxStoreForzaTarget {
    try {
        $candidates = @(Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object {
            ($_.Name -match "ForzaHorizon6|Forza\.Horizon\.6|Forza.*6") -and ($_.Name -notmatch "Overlay")
        })
        foreach ($pkg in $candidates) {
            if (-not $pkg.PackageFamilyName) { continue }
            $appId = "App"
            if ($pkg.InstallLocation) {
                $manifestPath = Join-Path $pkg.InstallLocation "AppxManifest.xml"
                if (Test-Path -LiteralPath $manifestPath) {
                    try {
                        [xml]$xml = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 -ErrorAction Stop
                        $apps = @($xml.Package.Applications.Application)
                        if ($apps.Count -gt 0 -and $apps[0].Id) {
                            $appId = [string]$apps[0].Id
                        }
                    } catch {}
                }
            }
            return [PSCustomObject]@{
                Found       = $true
                PackageName = $pkg.Name
                ShellTarget = "shell:AppsFolder\$($pkg.PackageFamilyName)!$appId"
            }
        }
    } catch {}

    return [PSCustomObject]@{
        Found       = $false
        PackageName = ""
        ShellTarget = ""
    }
}

function Test-XboxClientAvailable {
    $pkgs = @(Get-AppxPackage -Name "Microsoft.GamingApp" -ErrorAction SilentlyContinue)
    if ($pkgs.Count -gt 0) { return $true }
    return (Test-Path -Path "Registry::HKEY_CLASSES_ROOT\xbox")
}

function Test-IsSelfScriptPath {
    param(
        [string]$CandidatePath,
        [string]$RootPath = ""
    )
    if (-not $CandidatePath) { return $false }
    try {
        $baseDir = if ($RootPath) { $RootPath } else { Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
        $fullCandidate = [System.IO.Path]::GetFullPath($CandidatePath).TrimEnd('\').ToLowerInvariant()
        $selfPs1 = [System.IO.Path]::GetFullPath((Join-Path $baseDir "Check-Before-Forza.ps1")).TrimEnd('\').ToLowerInvariant()
        $selfBat = [System.IO.Path]::GetFullPath((Join-Path $baseDir "Launch.bat")).TrimEnd('\').ToLowerInvariant()
        return ($fullCandidate -eq $selfPs1 -or $fullCandidate -eq $selfBat)
    } catch {
        return $false
    }
}

function Get-PlatformEnvironmentSnapshot {
    <#
    .SYNOPSIS
        Queries local Steam and Xbox Store/App installation state once and caches it.
    #>
    param([switch]$ForceRefresh)

    if (-not $ForceRefresh -and $null -ne $script:CachedPlatformSnapshot) {
        return $script:CachedPlatformSnapshot
    }

    $snapshot = [PSCustomObject]@{
        XboxGame           = Find-XboxStoreForzaTarget
        XboxAppReady       = Test-XboxClientAvailable
        SteamGameInstalled = Test-SteamForzaManifestInstalled
        SteamClientReady   = Test-SteamClientAvailable
        Timestamp          = Get-Date
    }
    $script:CachedPlatformSnapshot = $snapshot
    return $snapshot
}

function Update-PlatformEnvironmentSnapshot {
    <#
    .SYNOPSIS
        Refreshes the cached platform detection snapshot.
    #>
    return (Get-PlatformEnvironmentSnapshot -ForceRefresh)
}

function Resolve-PlatformLaunchPlan {
    <#
    .SYNOPSIS
        Resolves the active launch plan from platform mode, custom path, and cached environment snapshot.
    #>
    param(
        [string]$PlatformMode,
        [string]$CustomPath,
        [string]$RootPath = "",
        $Snapshot = $null
    )

    $cfg = Get-PreflightAppConfig
    $envSnap = if ($null -ne $Snapshot) { $Snapshot } else { Get-PlatformEnvironmentSnapshot }
    $xboxGame = $envSnap.XboxGame
    $xboxAppReady = [bool]$envSnap.XboxAppReady
    $steamGameInstalled = [bool]$envSnap.SteamGameInstalled
    $steamClientReady = [bool]$envSnap.SteamClientReady
    $customValid = ($CustomPath -and (Test-Path -LiteralPath $CustomPath -PathType Leaf) -and (-not (Test-IsSelfScriptPath -CandidatePath $CustomPath -RootPath $RootPath)))

    switch ($PlatformMode) {
        "Steam" {
            if (-not $steamClientReady) {
                return [PSCustomObject]@{
                    CanLaunch     = $false
                    ReadyState    = "Missing"
                    Kind          = "SteamMissing"
                    PlatformLabel = "Steam"
                    TargetDisplay = $cfg.Fh6SteamUri
                    HintText      = Select-Text -Zh "本機未偵測到 Steam 客戶端，請改選其他啟動平台" -En "Steam client not detected on this PC; please choose another platform"
                    ErrorMessage  = Select-Text `
                        -Zh "系統未偵測到已安裝的 Steam 客戶端，無法透過 Steam 啟動遊戲。`n請在「啟動平台」改選「Xbox / Microsoft Store」或「自訂捷徑或執行檔（其他平台）」。" `
                        -En "Steam client was not detected on this PC.`nPlease switch the Launch Platform to 'Xbox / Microsoft Store' or 'Custom shortcut or executable'."
                }
            }
            $hint = if ($steamGameInstalled) {
                Select-Text -Zh "已偵測到本機 Steam 版遊戲安裝" -En "Local Steam installation detected"
            } else {
                Select-Text -Zh "透過 Steam 客戶端啟動遊戲" -En "Launch via Steam client"
            }
            return [PSCustomObject]@{
                CanLaunch     = $true
                ReadyState    = "Ready"
                Kind          = "SteamUri"
                LaunchTarget  = $cfg.Fh6SteamUri
                PlatformLabel = "Steam"
                TargetDisplay = $cfg.Fh6SteamUri
                HintText      = $hint
                ConfirmNote   = ""
            }
        }

        "Xbox" {
            if ($xboxGame.Found) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "ShellApp"
                    LaunchTarget  = $xboxGame.ShellTarget
                    PlatformLabel = "Xbox / Microsoft Store"
                    TargetDisplay = $xboxGame.PackageName
                    HintText      = Select-Text -Zh "已偵測到 Microsoft Store 遊戲套件：$($xboxGame.PackageName)" -En "Detected Microsoft Store package: $($xboxGame.PackageName)"
                    ConfirmNote   = ""
                }
            }
            if ($xboxAppReady) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "XboxApp"
                    LaunchTarget  = "xbox://"
                    PlatformLabel = Select-Text -Zh "Xbox 應用程式" -En "Xbox App"
                    TargetDisplay = "xbox://"
                    HintText      = Select-Text -Zh "將開啟 Xbox 應用程式供您啟動遊戲（或可改用自訂桌面捷徑）" -En "Opens the Xbox App to launch your game (or choose a custom shortcut)"
                    ConfirmNote   = Select-Text `
                        -Zh "本機尚未直接偵測到 Forza Horizon 6 商店套件，按下「確定」將開啟 Xbox 應用程式。" `
                        -En "Forza Horizon 6 Store package was not detected directly; pressing 'OK' will open the Xbox App."
                }
            }
            return [PSCustomObject]@{
                CanLaunch     = $false
                ReadyState    = "Missing"
                Kind          = "XboxMissing"
                PlatformLabel = "Xbox / Microsoft Store"
                TargetDisplay = ""
                HintText      = Select-Text -Zh "未偵測到 Forza 商店套件或 Xbox 應用程式" -En "Neither Forza Store package nor Xbox App was detected"
                ErrorMessage  = Select-Text `
                    -Zh "本機未偵測到 Microsoft Store 版 Forza Horizon 6 套件，也未安裝 Xbox 應用程式。`n若您使用其他平台或桌面捷徑，請改選「自訂捷徑或執行檔（其他平台）」。" `
                    -En "Neither the Microsoft Store Forza Horizon 6 package nor the Xbox App was found on this PC.`nIf you use another launcher or shortcut, select 'Custom shortcut or executable'."
            }
        }

        "Custom" {
            if (-not $CustomPath) {
                return [PSCustomObject]@{
                    CanLaunch     = $false
                    ReadyState    = "NeedsAction"
                    Kind          = "CustomEmpty"
                    PlatformLabel = Select-Text -Zh "自訂捷徑或執行檔" -En "Custom Shortcut / Executable"
                    TargetDisplay = ""
                    HintText      = Select-Text -Zh "請點擊右側「選擇檔案...」指定遊戲執行檔或平台捷徑" -En "Click 'Browse...' on the right to pick your game executable or shortcut"
                    ErrorMessage  = ""
                }
            }
            if (Test-IsSelfScriptPath -CandidatePath $CustomPath -RootPath $RootPath) {
                return [PSCustomObject]@{
                    CanLaunch     = $false
                    ReadyState    = "Missing"
                    Kind          = "CustomInvalid"
                    PlatformLabel = Select-Text -Zh "自訂捷徑或執行檔" -En "Custom Shortcut / Executable"
                    TargetDisplay = $CustomPath
                    HintText      = Select-Text -Zh "不可選擇檢查工具本身作為啟動目標" -En "Cannot select this checker script itself as the launch target"
                    ErrorMessage  = Select-Text -Zh "自訂啟動路徑不可指向本檢查工具本身，請重新選擇遊戲執行檔或捷徑。" -En "Custom launch path cannot point to this checker itself. Please select your game executable or shortcut."
                }
            }
            if (-not (Test-Path -LiteralPath $CustomPath -PathType Leaf)) {
                return [PSCustomObject]@{
                    CanLaunch     = $false
                    ReadyState    = "Missing"
                    Kind          = "CustomNotFound"
                    PlatformLabel = Select-Text -Zh "自訂捷徑或執行檔" -En "Custom Shortcut / Executable"
                    TargetDisplay = $CustomPath
                    HintText      = Select-Text -Zh "找不到指定檔案：$CustomPath" -En "File not found: $CustomPath"
                    ErrorMessage  = Select-Text -Zh "找不到您設定的自訂遊戲檔案或捷徑：`n$CustomPath`n請點擊「選擇檔案...」重新指定。" -En "The configured custom file or shortcut could not be found:`n$CustomPath`nPlease click 'Browse...' to select it again."
                }
            }
            $fileName = [System.IO.Path]::GetFileName($CustomPath)
            return [PSCustomObject]@{
                CanLaunch     = $true
                ReadyState    = "Ready"
                Kind          = "CustomFile"
                LaunchTarget  = $CustomPath
                PlatformLabel = Select-Text -Zh "自訂捷徑或執行檔" -En "Custom Shortcut / Executable"
                TargetDisplay = $CustomPath
                HintText      = Select-Text -Zh "已選擇：$fileName" -En "Selected: $fileName"
                ConfirmNote   = ""
            }
        }

        default {
            if ($xboxGame.Found) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "ShellApp"
                    LaunchTarget  = $xboxGame.ShellTarget
                    PlatformLabel = "Xbox / Microsoft Store"
                    TargetDisplay = $xboxGame.PackageName
                    HintText      = Select-Text -Zh "自動偵測：Microsoft Store 版（$($xboxGame.PackageName)）" -En "Auto-detected: Microsoft Store ($($xboxGame.PackageName))"
                    ConfirmNote   = ""
                }
            }
            if ($steamGameInstalled) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "SteamUri"
                    LaunchTarget  = $cfg.Fh6SteamUri
                    PlatformLabel = "Steam"
                    TargetDisplay = $cfg.Fh6SteamUri
                    HintText      = Select-Text -Zh "自動偵測：已安裝 Steam 版 Forza Horizon 6" -En "Auto-detected: Steam Forza Horizon 6 installed"
                    ConfirmNote   = ""
                }
            }
            if ($customValid) {
                $fileName = [System.IO.Path]::GetFileName($CustomPath)
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "CustomFile"
                    LaunchTarget  = $CustomPath
                    PlatformLabel = Select-Text -Zh "自訂捷徑或執行檔" -En "Custom Shortcut / Executable"
                    TargetDisplay = $CustomPath
                    HintText      = Select-Text -Zh "自動偵測：使用已設定的自訂檔案（$fileName）" -En "Auto-detected: Using saved custom target ($fileName)"
                    ConfirmNote   = ""
                }
            }
            if ($steamClientReady -and (-not $xboxAppReady)) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "SteamUri"
                    LaunchTarget  = $cfg.Fh6SteamUri
                    PlatformLabel = "Steam"
                    TargetDisplay = $cfg.Fh6SteamUri
                    HintText      = Select-Text -Zh "自動偵測：Steam 客戶端（若使用其他平台請於選單切換）" -En "Auto-detected: Steam client (switch dropdown for other platforms)"
                    ConfirmNote   = ""
                }
            }
            if ($xboxAppReady -and (-not $steamClientReady)) {
                return [PSCustomObject]@{
                    CanLaunch     = $true
                    ReadyState    = "Ready"
                    Kind          = "XboxApp"
                    LaunchTarget  = "xbox://"
                    PlatformLabel = Select-Text -Zh "Xbox 應用程式" -En "Xbox App"
                    TargetDisplay = "xbox://"
                    HintText      = Select-Text -Zh "自動偵測：Xbox 應用程式（若使用其他平台請於選單切換）" -En "Auto-detected: Xbox App (switch dropdown for other platforms)"
                    ConfirmNote   = Select-Text `
                        -Zh "未直接偵測到遊戲套件，按下「確定」將開啟 Xbox 應用程式供您啟動遊戲。" `
                        -En "Game package not detected directly; pressing 'OK' will open the Xbox App."
                }
            }
            if ($steamClientReady -and $xboxAppReady) {
                return [PSCustomObject]@{
                    CanLaunch     = $false
                    ReadyState    = "NeedsAction"
                    Kind          = "AmbiguousPlatform"
                    PlatformLabel = ""
                    TargetDisplay = ""
                    HintText      = Select-Text -Zh "本機同時安裝 Steam 與 Xbox，請於左側選單指定您的遊戲平台" -En "Both Steam and Xbox detected; please pick your game platform in the dropdown"
                    ErrorMessage  = Select-Text `
                        -Zh "系統同時偵測到 Steam 與 Xbox 應用程式，且尚未找到 Forza Horizon 6 安裝資訊清單。`n請先在「啟動平台」下拉選單指定您購買或遊玩的平台（Steam、Xbox / Microsoft Store 或自訂捷徑），再點擊啟動。" `
                        -En "Both Steam and Xbox App are installed, and no Forza Horizon 6 install manifest was auto-detected yet.`nPlease choose your platform (Steam, Xbox / Microsoft Store, or Custom shortcut) in the Platform dropdown first."
                }
            }

            return [PSCustomObject]@{
                CanLaunch     = $false
                ReadyState    = "Missing"
                Kind          = "NoPlatformFound"
                PlatformLabel = ""
                TargetDisplay = ""
                HintText      = Select-Text -Zh "未自動偵測到平台，請改選「自訂捷徑或執行檔」指定遊戲位置" -En "No platform auto-detected; select 'Custom shortcut or executable' to pick your game"
                ErrorMessage  = Select-Text `
                    -Zh "未能自動偵測到 Steam 或 Xbox 平台。請在「啟動平台」選單切換至「自訂捷徑或執行檔（其他平台）」並指定遊戲檔案或捷徑。" `
                    -En "Could not auto-detect Steam or Xbox. Please select 'Custom shortcut or executable' in the Platform dropdown and choose your game executable or shortcut."
            }
        }
    }
}

function Invoke-PlatformLaunchPlan {
    param([Parameter(Mandatory = $true)]$Plan)

    switch ($Plan.Kind) {
        "SteamUri" {
            Start-Process -FilePath $Plan.LaunchTarget -ErrorAction Stop
        }
        "ShellApp" {
            Start-Process -FilePath "explorer.exe" -ArgumentList $Plan.LaunchTarget -ErrorAction Stop
        }
        "XboxApp" {
            Start-Process -FilePath $Plan.LaunchTarget -ErrorAction Stop
        }
        "CustomFile" {
            $ext = [System.IO.Path]::GetExtension($Plan.LaunchTarget).ToLowerInvariant()
            $parentDir = [System.IO.Path]::GetDirectoryName($Plan.LaunchTarget)
            if ($ext -eq ".exe" -and $parentDir -and (Test-Path -LiteralPath $parentDir)) {
                Start-Process -FilePath $Plan.LaunchTarget -WorkingDirectory $parentDir -ErrorAction Stop
            } else {
                Start-Process -FilePath $Plan.LaunchTarget -ErrorAction Stop
            }
        }
        default {
            throw (Select-Text -Zh "未知的啟動方式：$($Plan.Kind)" -En "Unknown launch method: $($Plan.Kind)")
        }
    }
}

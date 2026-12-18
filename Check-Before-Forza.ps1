# ==============================================================================
# [中文] Forza Horizon 6 啟動前環境清潔與 Xbox 環境檢查工具 (WPF 深色版)
# [EN]   Forza Horizon 6 Pre-Launch Environment & Xbox Health Checker (Dark WPF)
# ------------------------------------------------------------------------------
# [中文] 僅進行合法的本機環境防呆與相容性檢查，通過後透過 Steam 協定啟動遊戲，
#        並整合官方 Xbox 遊戲服務檢測與修復指引 (https://aka.ms/GamingRepairTool)。
# [EN]   Performs legitimate local pre-flight cleanliness and Xbox environment
#        checks before launching via Steam URI, with official Gaming Services
#        repair tool integration (https://aka.ms/GamingRepairTool).
# ==============================================================================

[CmdletBinding()]
param(
    [switch]$CheckOnly,
    [switch]$NoAutoLaunch,
    [switch]$KeepConsole,
    [switch]$SkipXboxCheck,
    [int]$AutoCloseGuiSeconds = 0
)

# [中文] 設定主控台編碼為 UTF-8，確保雙語繁體中文與英文輸出不出現亂碼
# [EN]   Configure console output encoding to UTF-8 to avoid mojibake
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
} catch {
    # [中文] 若處於無主控台環境（如背景工作階段）則略過
    # [EN]   Skip if running without an attached console host
}

# [中文] 載入 WPF 與 WinForms 介面元件（僅於 GUI 模式或需要視窗時使用）
# [EN]   Load WPF and Windows Forms assemblies for dark-mode UI and dialogs
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# [中文] 註冊 Win32 API，用於安全隱藏／還原背景主控台與啟用 Windows 11 深色標題列
# [EN]   Register Win32 APIs for safe console hide/restore and Windows 11 dark title bar
if (-not ("Win32GuiHelper" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class Win32GuiHelper {
    [DllImport("kernel32.dll")]
    public static extern IntPtr GetConsoleWindow();

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
}
"@
}

# ==============================================================================
# [中文] 設定區：Steam 啟動協定、倒數秒數、Xbox 修復連結與記錄檔路徑
# [EN]   Configuration: Steam Launch URI, Countdown, Xbox Repair URL, and Logs
# ==============================================================================
$script:Fh6LaunchUri = "steam://rungameid/2483190"
$script:DefaultCountdown = 3
$script:GamingRepairToolUrl = "https://aka.ms/GamingRepairTool"
$script:GamingRepairSupportUrl = "https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool"
$script:ExitCode = 0

# [中文] 相對於專案根目錄的 Logs 資料夾與每日執行／錯誤記錄檔
# [EN]   Project-relative Logs directory and daily session / error log paths
$script:LogDir = Join-Path $PSScriptRoot "Logs"
if (-not (Test-Path -LiteralPath $script:LogDir)) {
    try {
        [void](New-Item -ItemType Directory -Path $script:LogDir -Force)
    } catch {
        # [中文] 若無法建立 Logs 目錄，後續寫入將略過檔案記錄並保留主控台輸出
        # [EN]   If Logs folder cannot be created, file logging will degrade gracefully
    }
}
$script:SessionLogPath = Join-Path $script:LogDir ("Forza-Preflight_{0}.log" -f (Get-Date -Format "yyyy-MM-dd"))
$script:LogPath = Join-Path $script:LogDir "Check-Before-Forza-Error.log"

# ==============================================================================
# [中文] 風險偵測規則清單（完整保留原始五組偵測關鍵字）
# [EN]   Risk Detection Rule Lists (All 5 Original Keyword Arrays Preserved)
# ==============================================================================

# 1. [中文] 需要阻擋的工具、修改器、除錯器、模組管理器與自動化腳本關鍵字
#    [EN]   Blocked tools, trainers, debuggers, mod managers, and automation keywords
$script:BlockedProcessKeywords = @(
    "cheatengine", "cheat engine", "wemod", "cptntrainer",
    "trainer", "injector", "modmenu", "fling", "plitch", "aurora",
    "x64dbg", "x32dbg", "processhacker", "systeminformer",
    "reclass", "artmoney", "frostymodmanager", "openiv",
    "savegarage", "rampage", "vgamepad", "autohotkey"
)

# 2. [中文] 可能掛載 .asi 或 .dll 模組的宿主遊戲主程式名稱（不含副檔名）
#    [EN]   Host game executable names (without extension) that may load .asi/.dll mods
$script:ModHostGameNames = @(
    "gta5", "gta6", "playgtav", "rdr2", "reddeadredemption2",
    "needforspeedunbound", "needforspeedheat"
)

# 3. [中文] 載入在程序內的模組檔名關鍵字
#    [EN]   Blocked module filename keywords loaded inside running processes
$script:BlockedModuleKeywords = @(
    "kerosene", "menyoo", "vicehook", "scripthook", "cptntrainer", "rampage"
)

# 4. [中文] 背景服務關鍵字
#    [EN]   Blocked background service keywords
$script:BlockedServiceKeywords = @(
    "wemod", "cheat", "trainer", "plitch", "aurora", "dbk"
)

# 5. [中文] 核心驅動殘留關鍵字（命中此項必須重新開機）
#    [EN]   Blocked kernel driver keywords (reboot required if matched)
$script:BlockedDriverKeywords = @(
    "dbk64", "dbk32", "cedriver", "cheatengine"
)

# ==============================================================================
# [中文] 取得腳本自身與上兩層父程序 PID，避免因資料夾命名或啟動器命令列造成誤報
# [EN]   Collect self and up to 2 ancestor PIDs to prevent false positives from
#        launcher command lines or folder names
# ==============================================================================
$script:SelfPids = New-Object System.Collections.Generic.List[int]
[void]$script:SelfPids.Add([int]$PID)
try {
    $probePid = [int]$PID
    for ($depth = 0; $depth -lt 2; $depth++) {
        $procInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $probePid" -ErrorAction SilentlyContinue
        if ($procInfo -and $procInfo.ParentProcessId -and ([int]$procInfo.ParentProcessId -gt 0)) {
            $parentId = [int]$procInfo.ParentProcessId
            if (-not $script:SelfPids.Contains($parentId)) {
                [void]$script:SelfPids.Add($parentId)
            }
            $probePid = $parentId
        } else {
            break
        }
    }
} catch {
    # [中文] 查詢父程序失敗時至少保留自身 PID
    # [EN]   Keep at least self PID if parent process query fails
}

# ==============================================================================
# [中文] 雙語主控台輸出與 Logs 記錄函式
# [EN]   Bilingual Console Output and File Logging Helper
# ==============================================================================
function Write-BilingualLog {
    param(
        [Parameter(Mandatory = $true)][string]$Zh,
        [Parameter(Mandatory = $true)][string]$En,
        [ValidateSet("INFO", "WARN", "ERROR", "SUCCESS")][string]$Level = "INFO",
        [switch]$NoConsole
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $zhLine = "[中文] $Zh"
    $enLine = "[EN] $En"

    if (-not $NoConsole) {
        if ($Level -eq "ERROR") {
            Write-Host $zhLine -ForegroundColor Red
            Write-Host $enLine -ForegroundColor Red
        } elseif ($Level -eq "WARN") {
            Write-Host $zhLine -ForegroundColor Yellow
            Write-Host $enLine -ForegroundColor Yellow
        } elseif ($Level -eq "SUCCESS") {
            Write-Host $zhLine -ForegroundColor Green
            Write-Host $enLine -ForegroundColor Green
        } else {
            Write-Host $zhLine
            Write-Host $enLine
        }
    }

    if (Test-Path -LiteralPath $script:LogDir) {
        try {
            $logLines = @(
                "[$timestamp][$Level] $zhLine",
                "[$timestamp][$Level] $enLine"
            )
            $logLines | Out-File -FilePath $script:SessionLogPath -Append -Encoding utf8
            if ($Level -eq "ERROR") {
                $logLines | Out-File -FilePath $script:LogPath -Append -Encoding utf8
            }
        } catch {
            # [中文] 記錄檔寫入失敗時不中斷主流程
            # [EN]   Do not crash main workflow if log file write fails
        }
    }
}

# ==============================================================================
# [中文] 嚴重錯誤記錄與提示視窗函式
# [EN]   Fatal Error Logging and Notification Handler
# ==============================================================================
function Show-FatalError {
    param([string]$Message)

    Write-BilingualLog `
        -Zh "腳本執行發生錯誤：$Message（詳細記錄：$($script:LogPath)）" `
        -En "Script error occurred: $Message (Details logged to: $($script:LogPath))" `
        -Level "ERROR"

    if (-not $CheckOnly) {
        [void][System.Windows.Forms.MessageBox]::Show(
            "[中文] 腳本發生錯誤，詳細記錄已寫入：`n$($script:LogPath)`n`n錯誤內容：`n$Message`n`n[EN] A script error occurred. Details logged to:`n$($script:LogPath)`n`nError:`n$Message",
            "Forza 啟動前檢查發生錯誤 / Pre-Launch Check Error",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
    }
}

# ==============================================================================
# [中文] 步驟五：Xbox 環境檢測函式（唯讀檢測服務與 UWP/Appx 元件，無需系統管理員權限）
# [EN]   Stage 5: Xbox Environment Check (Read-Only Service & Appx Inspection)
# ==============================================================================
function Invoke-XboxEnvironmentCheck {
    $components = New-Object System.Collections.Generic.List[PSObject]
    $warningItems = New-Object System.Collections.Generic.List[PSObject]

    # [中文] 5A. 檢查關鍵 Xbox 與 Gaming Services 背景服務
    #     注意：XblAuthManager、XblGameSave、XboxNetApiSvc 與 GamingServicesNet 預設為「手動 (Manual)」，
    #     平時呈現 Stopped 屬正常現象；僅於服務缺失或被「停用 (Disabled)」時才標記異常。
    #     GamingServices 則通常為自動啟動並應處於 Running 狀態。
    # [EN]   5A. Inspect essential Xbox & Gaming Services Windows services.
    #     Note: Demand-start (Manual) services stopped while idle are healthy;
    #     only missing or Disabled services are flagged (except GamingServices which should run).
    $serviceSpecs = @(
        @{ Name = "GamingServices";    RequireRunning = $true;  ZhDesc = "Xbox 遊戲服務核心";        EnDesc = "Gaming Services Core" },
        @{ Name = "GamingServicesNet"; RequireRunning = $false; ZhDesc = "遊戲服務網路支援";        EnDesc = "Gaming Services Network" },
        @{ Name = "XblAuthManager";    RequireRunning = $false; ZhDesc = "Xbox Live 驗證管理員";    EnDesc = "Xbox Live Auth Manager" },
        @{ Name = "XblGameSave";       RequireRunning = $false; ZhDesc = "Xbox Live 雲端遊戲存檔";  EnDesc = "Xbox Live Game Save" },
        @{ Name = "XboxNetApiSvc";     RequireRunning = $false; ZhDesc = "Xbox Live 網路服務";      EnDesc = "Xbox Live Networking Service" }
    )

    foreach ($spec in $serviceSpecs) {
        $svc = Get-Service -Name $spec.Name -ErrorAction SilentlyContinue
        if (-not $svc) {
            $detailText = "[中文] 找不到「$($spec.ZhDesc)」服務，可能影響 Xbox 登入或遊戲啟動 | [EN] Missing service ($($spec.EnDesc)); may block Xbox sign-in or launch"
            $components.Add([PSCustomObject]@{
                State         = "Warning"
                StatusLabel   = "異常 / Missing"
                ComponentType = "Windows 服務 / Service"
                Name          = $spec.Name
                Detail        = $detailText
            })
            $warningItems.Add([PSCustomObject]@{
                Level      = "警告 / Warning"
                Category   = "Xbox"
                TypeLabel  = "Xbox 服務異常 / Xbox Service"
                TargetName = $spec.Name
                ProcessId  = 0
                Detail     = $detailText
            })
            continue
        }

        $startType = "$($svc.StartType)"
        $status = "$($svc.Status)"
        if ($startType -eq "Disabled") {
            $detailText = "[中文] 服務「$($spec.ZhDesc)」已被停用 (Disabled)，請啟用或使用官方工具修復 | [EN] Service ($($spec.EnDesc)) is Disabled; enable or run Repair Tool"
            $components.Add([PSCustomObject]@{
                State         = "Warning"
                StatusLabel   = "已停用 / Disabled"
                ComponentType = "Windows 服務 / Service"
                Name          = $spec.Name
                Detail        = $detailText
            })
            $warningItems.Add([PSCustomObject]@{
                Level      = "警告 / Warning"
                Category   = "Xbox"
                TypeLabel  = "Xbox 服務停用 / Xbox Disabled"
                TargetName = $spec.Name
                ProcessId  = 0
                Detail     = $detailText
            })
        } elseif ($spec.RequireRunning -and $status -ne "Running") {
            $detailText = "[中文] 「$($spec.ZhDesc)」目前未執行 ($status / $startType)，建議修復遊戲服務 | [EN] $($spec.EnDesc) is not running ($status / $startType); repair recommended"
            $components.Add([PSCustomObject]@{
                State         = "Warning"
                StatusLabel   = "未執行 / Stopped"
                ComponentType = "Windows 服務 / Service"
                Name          = $spec.Name
                Detail        = $detailText
            })
            $warningItems.Add([PSCustomObject]@{
                Level      = "警告 / Warning"
                Category   = "Xbox"
                TypeLabel  = "Xbox 服務未執行 / Not Running"
                TargetName = $spec.Name
                ProcessId  = 0
                Detail     = $detailText
            })
        } else {
            $components.Add([PSCustomObject]@{
                State         = "OK"
                StatusLabel   = "正常 / OK"
                ComponentType = "Windows 服務 / Service"
                Name          = $spec.Name
                Detail        = "[中文] $($spec.ZhDesc) 狀態：$status（啟動類型：$startType） | [EN] $($spec.EnDesc): $status (StartType: $startType)"
            })
        }
    }

    # [中文] 5B. 檢查 Xbox 與 Gaming Services UWP/Appx 執行階段套件
    # [EN]   5B. Inspect Xbox & Gaming Services Appx runtime packages
    $packageSpecs = @(
        @{ Name = "Microsoft.GamingServices";     Essential = $true;  ZhDesc = "遊戲服務元件";      EnDesc = "Gaming Services Runtime" },
        @{ Name = "Microsoft.XboxIdentityProvider"; Essential = $true; ZhDesc = "Xbox 身分識別提供者"; EnDesc = "Xbox Identity Provider" },
        @{ Name = "Microsoft.Xbox.TCUI";          Essential = $true;  ZhDesc = "Xbox Live 遊戲介面"; EnDesc = "Xbox Live In-Game UI" },
        @{ Name = "Microsoft.GamingApp";          Essential = $false; ZhDesc = "Xbox PC 應用程式";   EnDesc = "Xbox PC App (Optional)" },
        @{ Name = "Microsoft.XboxGamingOverlay";  Essential = $false; ZhDesc = "Xbox Game Bar";      EnDesc = "Xbox Game Bar (Optional)" }
    )

    foreach ($pkgSpec in $packageSpecs) {
        $pkgs = @(Get-AppxPackage -Name $pkgSpec.Name -ErrorAction SilentlyContinue)
        if ($pkgs.Count -eq 0) {
            if ($pkgSpec.Essential) {
                $detailText = "[中文] 缺少必要套件「$($pkgSpec.ZhDesc)」，可能導致無法登入 Xbox Live | [EN] Missing essential package ($($pkgSpec.EnDesc)); may block Xbox sign-in"
                $components.Add([PSCustomObject]@{
                    State         = "Warning"
                    StatusLabel   = "缺失 / Missing"
                    ComponentType = "Appx 套件 / Package"
                    Name          = $pkgSpec.Name
                    Detail        = $detailText
                })
                $warningItems.Add([PSCustomObject]@{
                    Level      = "警告 / Warning"
                    Category   = "Xbox"
                    TypeLabel  = "Xbox 套件缺失 / Missing Pkg"
                    TargetName = $pkgSpec.Name
                    ProcessId  = 0
                    Detail     = $detailText
                })
            } else {
                $components.Add([PSCustomObject]@{
                    State         = "Optional"
                    StatusLabel   = "選用未裝 / Optional"
                    ComponentType = "Appx 套件 / Package"
                    Name          = $pkgSpec.Name
                    Detail        = "[中文] $($pkgSpec.ZhDesc) 未安裝（Steam 版非強制，但修復時可透過此 App 執行） | [EN] $($pkgSpec.EnDesc) not installed (optional for Steam)"
                })
            }
            continue
        }

        $primaryPkg = $pkgs[0]
        $pkgStatus = "$($primaryPkg.Status)"
        if ($pkgStatus -ne "Ok") {
            $detailText = "[中文] 套件「$($pkgSpec.ZhDesc)」狀態異常 ($pkgStatus / v$($primaryPkg.Version)) | [EN] Package ($($pkgSpec.EnDesc)) unhealthy status: $pkgStatus (v$($primaryPkg.Version))"
            $components.Add([PSCustomObject]@{
                State         = "Warning"
                StatusLabel   = "異常 / $pkgStatus"
                ComponentType = "Appx 套件 / Package"
                Name          = $pkgSpec.Name
                Detail        = $detailText
            })
            $warningItems.Add([PSCustomObject]@{
                Level      = "警告 / Warning"
                Category   = "Xbox"
                TypeLabel  = "Xbox 套件異常 / Pkg Issue"
                TargetName = $pkgSpec.Name
                ProcessId  = 0
                Detail     = $detailText
            })
        } else {
            $components.Add([PSCustomObject]@{
                State         = "OK"
                StatusLabel   = "正常 / OK"
                ComponentType = "Appx 套件 / Package"
                Name          = $pkgSpec.Name
                Detail        = "[中文] $($pkgSpec.ZhDesc) 版本：$($primaryPkg.Version)（狀態：Ok） | [EN] $($pkgSpec.EnDesc) v$($primaryPkg.Version) (Status: Ok)"
            })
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

# ==============================================================================
# [中文] 核心環境掃描函式（五步驟：驅動、程序、模組、背景服務、Xbox 環境）
# [EN]   Core Environment Scan Function (5 Stages: Drivers, Processes, Modules, Services, Xbox)
# ==============================================================================
function Invoke-EnvironmentScan {
    param([bool]$SkipXbox = $false)
    $items = New-Object System.Collections.Generic.List[PSObject]
    $seenKeys = @{}

    # [中文] 動態取得 Windows 系統目錄前綴（避免硬編碼 C:\Windows）
    # [EN]   Dynamically resolve Windows SystemRoot prefix (avoid hardcoded C:\Windows)
    $sysRootPattern = if ($env:SystemRoot) { "$($env:SystemRoot.ToLower())\*" } else { "c:\windows\*" }

    # [中文] 步驟一：檢查執行中的核心驅動（跨語系穩定寫法）
    # [EN]   Stage 1: Check running kernel drivers
    $runningDrivers = @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue | Where-Object { $_.State -eq "Running" })
    foreach ($drv in $runningDrivers) {
        $drvText = "$($drv.Name) $($drv.DisplayName) $($drv.PathName)".ToLower()
        foreach ($kw in $script:BlockedDriverKeywords) {
            if ($drvText -like "*$kw*") {
                $key = "DRV_$($drv.Name)"
                if (-not $seenKeys.ContainsKey($key)) {
                    $seenKeys[$key] = $true
                    $items.Add([PSCustomObject]@{
                        Level      = "嚴重 / Critical"
                        Category   = "Driver"
                        TypeLabel  = "核心驅動殘留 / Kernel Driver"
                        TargetName = $drv.Name
                        ProcessId  = 0
                        Detail     = "[中文] 命中關鍵字：$kw（關閉程式無效，請直接重新開機） | [EN] Matched: $kw (Closing apps won't unload driver; reboot PC)"
                    })
                }
                break
            }
        }
    }

    # [中文] 步驟二：檢查執行中的所有程序（含背景、系統匣、路徑、命令列與視窗標題）
    # [EN]   Stage 2: Check all running processes (path, command line, and window title)
    $cimProcs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Select-Object ProcessId, Name, ExecutablePath, CommandLine)
    $titleMap = @{}
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
        $titleMap[$_.Id] = $_.MainWindowTitle
    }

    foreach ($p in $cimProcs) {
        if ($script:SelfPids.Contains([int]$p.ProcessId)) { continue }

        $procNameNoExt = [System.IO.Path]::GetFileNameWithoutExtension($p.Name).ToLower()
        $title = if ($titleMap.ContainsKey($p.ProcessId)) { $titleMap[$p.ProcessId] } else { "" }
        $combined = "$($p.Name) $($p.ExecutablePath) $($p.CommandLine) $title".ToLower()

        $matched = $false
        foreach ($kw in $script:BlockedProcessKeywords) {
            if ($combined -like "*$kw*") {
                $key = "PID_$($p.ProcessId)"
                if (-not $seenKeys.ContainsKey($key)) {
                    $seenKeys[$key] = $true
                    $items.Add([PSCustomObject]@{
                        Level      = "阻擋 / Blocked"
                        Category   = "Process"
                        TypeLabel  = "工具或腳本程序 / Tool or Script"
                        TargetName = "$($p.Name) (PID: $($p.ProcessId))"
                        ProcessId  = [int]$p.ProcessId
                        Detail     = "[中文] 命中關鍵字：$kw | [EN] Matched keyword: $kw"
                    })
                }
                $matched = $true
                break
            }
        }
        if ($matched) { continue }

        foreach ($hostGame in $script:ModHostGameNames) {
            if ($procNameNoExt -eq $hostGame) {
                $key = "PID_$($p.ProcessId)"
                if (-not $seenKeys.ContainsKey($key)) {
                    $seenKeys[$key] = $true
                    $items.Add([PSCustomObject]@{
                        Level      = "阻擋 / Blocked"
                        Category   = "ModHost"
                        TypeLabel  = "模組宿主遊戲 / Mod Host Game"
                        TargetName = "$($p.Name) (PID: $($p.ProcessId))"
                        ProcessId  = [int]$p.ProcessId
                        Detail     = "[中文] 可能載入外部模組，請先完全關閉遊戲 | [EN] May host external mods; close game completely"
                    })
                }
                break
            }
        }
    }

    # [中文] 步驟三：檢查程序內部已載入的 .asi 與非系統目錄代理 .dll 模組
    # [EN]   Stage 3: Check loaded .asi modules and non-system proxy DLLs inside processes
    $userProcs = Get-Process -ErrorAction SilentlyContinue
    foreach ($up in $userProcs) {
        if ($script:SelfPids.Contains([int]$up.Id)) { continue }
        $key = "PID_$($up.Id)"
        if ($seenKeys.ContainsKey($key)) { continue }

        try {
            $modules = $up.Modules
        } catch {
            continue
        }

        foreach ($mod in $modules) {
            $modName = $mod.ModuleName.ToLower()
            $modPath = if ($mod.FileName) { $mod.FileName.ToLower() } else { "" }

            if ($modName -match "\.asi$") {
                $seenKeys[$key] = $true
                $items.Add([PSCustomObject]@{
                    Level      = "阻擋 / Blocked"
                    Category   = "Module"
                    TypeLabel  = "已載入 ASI 模組 / Loaded ASI"
                    TargetName = "$($up.ProcessName) (PID: $($up.Id))"
                    ProcessId  = [int]$up.Id
                    Detail     = "[中文] 載入檔案：$($mod.ModuleName) | [EN] Loaded file: $($mod.ModuleName)"
                })
                break
            }

            if ($modName -eq "dinput8.dll" -and $modPath -notlike $sysRootPattern) {
                $seenKeys[$key] = $true
                $items.Add([PSCustomObject]@{
                    Level      = "阻擋 / Blocked"
                    Category   = "Module"
                    TypeLabel  = "非系統代理 DLL / Proxy DLL"
                    TargetName = "$($up.ProcessName) (PID: $($up.Id))"
                    ProcessId  = [int]$up.Id
                    Detail     = "[中文] 路徑：$($mod.FileName) | [EN] Path: $($mod.FileName)"
                })
                break
            }

            $modHit = $false
            foreach ($mkw in $script:BlockedModuleKeywords) {
                if ($modName -like "*$mkw*") {
                    $seenKeys[$key] = $true
                    $items.Add([PSCustomObject]@{
                        Level      = "阻擋 / Blocked"
                        Category   = "Module"
                        TypeLabel  = "已載入模組 DLL / Loaded Mod DLL"
                        TargetName = "$($up.ProcessName) (PID: $($up.Id))"
                        ProcessId  = [int]$up.Id
                        Detail     = "[中文] 載入檔案：$($mod.ModuleName) | [EN] Loaded file: $($mod.ModuleName)"
                    })
                    $modHit = $true
                    break
                }
            }
            if ($modHit) { break }
        }
    }

    # [中文] 步驟四：檢查執行中的背景服務
    # [EN]   Stage 4: Check running background services
    $runningServices = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.State -eq "Running" })
    foreach ($svc in $runningServices) {
        $svcText = "$($svc.Name) $($svc.DisplayName) $($svc.PathName)".ToLower()
        foreach ($kw in $script:BlockedServiceKeywords) {
            if ($svcText -like "*$kw*") {
                $key = "SVC_$($svc.Name)"
                if (-not $seenKeys.ContainsKey($key)) {
                    $seenKeys[$key] = $true
                    $items.Add([PSCustomObject]@{
                        Level      = "阻擋 / Blocked"
                        Category   = "Service"
                        TypeLabel  = "背景服務 / Service"
                        TargetName = $svc.Name
                        ProcessId  = 0
                        Detail     = "[中文] $($svc.DisplayName)（請於服務管理員停止） | [EN] $($svc.DisplayName) (Stop via services.msc)"
                    })
                }
                break
            }
        }
    }

    # [中文] 步驟五：檢查 Xbox Live 與遊戲服務執行環境（支援略過）
    # [EN]   Stage 5: Check Xbox Live & Gaming Services environment (skippable)
    if ($SkipXbox) {
        $xboxReport = [PSCustomObject]@{
            IsSkipped    = $true
            Components   = @()
            WarningItems = @()
            WarningCount = 0
            IsHealthy    = $true
        }
    } else {
        $xboxReport = Invoke-XboxEnvironmentCheck
        foreach ($xWarn in $xboxReport.WarningItems) {
            $items.Add($xWarn)
        }
    }

    return [PSCustomObject]@{
        Items         = $items
        CriticalCount = @($items | Where-Object { $_.Category -eq "Driver" }).Count
        BlockCount    = @($items | Where-Object { $_.Category -notin @("Driver", "Xbox") }).Count
        XboxWarnCount = @($items | Where-Object { $_.Category -eq "Xbox" }).Count
        XboxSkipped   = [bool]$SkipXbox
        XboxReport    = $xboxReport
        ProcessCount  = $cimProcs.Count
        ServiceCount  = $runningServices.Count
        DriverCount   = $runningDrivers.Count
    }
}

# ==============================================================================
# [中文] 嘗試關閉單一程序（先請求正常關閉視窗，逾時再強制結束）
# [EN]   Attempt to close a target process gracefully, then force-stop on timeout
# ==============================================================================
function Close-TargetProcess {
    param([int]$TargetPid)
    $proc = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if (-not $proc) { return $true }

    try {
        if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
            [void]$proc.CloseMainWindow()
            if ($proc.WaitForExit(1500)) {
                return $true
            }
        }
        Stop-Process -Id $TargetPid -Force -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

# ==============================================================================
# [中文] Xbox 環境檢測與官方修復工具 (https://aka.ms/GamingRepairTool) 對話視窗
# [EN]   Xbox Environment Diagnostics & Official Repair Tool Modal Dialog
# ==============================================================================
function Show-XboxRepairDialog {
    param(
        [Parameter(Mandatory = $true)]$OwnerWindow,
        [Parameter(Mandatory = $true)]$InitialScanResult,
        [Parameter(Mandatory = $true)][scriptblock]$OnRescanRequested,
        [scriptblock]$OnSkipXboxRequested
    )

    $xboxXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Xbox 環境檢測與修復 / Xbox Environment Diagnostics &amp; Repair"
        Width="860" Height="560" MinWidth="760" MinHeight="480"
        WindowStartupLocation="CenterOwner"
        Background="#141417" Foreground="#F4F4F5"
        FontFamily="Microsoft JhengHei UI, Segoe UI">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="Background" Value="#27272A"/>
            <Setter Property="BorderBrush" Value="#3F3F46"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,8"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="BtnBorder"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.75"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.38"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style TargetType="GridViewColumnHeader">
            <Setter Property="Background" Value="#222228"/>
            <Setter Property="Foreground" Value="#D4D4D8"/>
            <Setter Property="BorderBrush" Value="#32323A"/>
            <Setter Property="BorderThickness" Value="0,0,1,1"/>
            <Setter Property="Padding" Value="8,6"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
        </Style>
        <Style TargetType="ListViewItem">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#E4E4E7"/>
            <Setter Property="Padding" Value="4,5"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
            <Setter Property="BorderBrush" Value="#26262E"/>
        </Style>
    </Window.Resources>

    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <Border x:Name="XboxDlgBanner" Grid.Row="0" Background="#1F2937" BorderBrush="#374151" BorderThickness="1" CornerRadius="8" Padding="14,12">
            <StackPanel>
                <TextBlock x:Name="TxtXboxDlgTitle" Text="Xbox 環境診斷結果 / Xbox Environment Diagnostics" FontSize="15" FontWeight="Bold" Foreground="#F9FAFB"/>
                <TextBlock x:Name="TxtXboxDlgSub" Text="" FontSize="12" Foreground="#D1D5DB" Margin="0,4,0,0" TextWrapping="Wrap"/>
            </StackPanel>
        </Border>

        <Border Grid.Row="1" Background="#1B1B20" BorderBrush="#2E2E36" BorderThickness="1" CornerRadius="8" Padding="2" Margin="0,12,0,10">
            <ListView x:Name="LstXboxComponents" Background="Transparent" BorderThickness="0" Foreground="#F4F4F5">
                <ListView.View>
                    <GridView>
                        <GridViewColumn Header="狀態 / Status" Width="115" DisplayMemberBinding="{Binding StatusLabel}"/>
                        <GridViewColumn Header="類型 / Type" Width="140" DisplayMemberBinding="{Binding ComponentType}"/>
                        <GridViewColumn Header="元件名稱 / Component" Width="205" DisplayMemberBinding="{Binding Name}"/>
                        <GridViewColumn Header="診斷說明 / Details" Width="350" DisplayMemberBinding="{Binding Detail}"/>
                    </GridView>
                </ListView.View>
            </ListView>
        </Border>

        <Border Grid.Row="2" Background="#18181D" BorderBrush="#2E2E36" BorderThickness="1" CornerRadius="6" Padding="12,10" Margin="0,0,0,12">
            <StackPanel>
                <TextBlock Text="[中文] 微軟官方修復工具：https://aka.ms/GamingRepairTool | 說明文件：https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool" FontSize="11.5" Foreground="#D4D4D8" TextWrapping="Wrap"/>
                <TextBlock Text="[EN] Official Repair Tool: https://aka.ms/GamingRepairTool | Support Guide: https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool" FontSize="11.5" Foreground="#A1A1AA" Margin="0,3,0,0" TextWrapping="Wrap"/>
            </StackPanel>
        </Border>

        <Grid Grid.Row="3">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>

            <Button x:Name="BtnDownloadRunRepair" Grid.Column="0" Content="下載並執行修復工具 / Download &amp; Run Tool" Background="#0E7490" BorderBrush="#0891B2" Margin="0,0,8,0"/>
            <Button x:Name="BtnOpenRepairUrl" Grid.Column="1" Content="開啟官網連結 / Open URL" Background="#27272A" BorderBrush="#3F3F46" Margin="0,0,8,0"/>
            <Button x:Name="BtnOpenXboxApp" Grid.Column="2" Content="開啟 Xbox App / Open Xbox App" Background="#27272A" BorderBrush="#3F3F46" Margin="0,0,8,0"/>
            <Button x:Name="BtnXboxSkip" Grid.Column="4" Content="略過檢測 / Skip Check" Background="#3F3F46" BorderBrush="#52525B" Margin="0,0,8,0"/>
            <Button x:Name="BtnXboxRecheck" Grid.Column="5" Content="重新檢測 / Re-check" Background="#27272A" BorderBrush="#3F3F46" Margin="0,0,8,0"/>
            <Button x:Name="BtnXboxClose" Grid.Column="6" Content="關閉 / Close" Background="#3F3F46" BorderBrush="#52525B"/>
        </Grid>
    </Grid>
</Window>
'@

    $dlg = [System.Windows.Markup.XamlReader]::Parse($xboxXaml)
    $dlg.Owner = $OwnerWindow
    $dlg.Add_SourceInitialized({
        try {
            $helper = New-Object System.Windows.Interop.WindowInteropHelper($dlg)
            $darkMode = 1
            [void][Win32GuiHelper]::DwmSetWindowAttribute($helper.Handle, 20, [ref]$darkMode, 4)
        } catch {}
    })

    $xboxDlgBanner        = $dlg.FindName("XboxDlgBanner")
    $txtXboxDlgTitle      = $dlg.FindName("TxtXboxDlgTitle")
    $txtXboxDlgSub        = $dlg.FindName("TxtXboxDlgSub")
    $lstXboxComponents    = $dlg.FindName("LstXboxComponents")
    $btnDownloadRunRepair = $dlg.FindName("BtnDownloadRunRepair")
    $btnOpenRepairUrl     = $dlg.FindName("BtnOpenRepairUrl")
    $btnOpenXboxApp       = $dlg.FindName("BtnOpenXboxApp")
    $btnXboxSkip          = $dlg.FindName("BtnXboxSkip")
    $btnXboxRecheck       = $dlg.FindName("BtnXboxRecheck")
    $btnXboxClose         = $dlg.FindName("BtnXboxClose")

    $bindXboxReport = {
        param($report)
        $lstXboxComponents.ItemsSource = $null
        $lstXboxComponents.ItemsSource = $report.Components
        if ($report.IsSkipped) {
            $xboxDlgBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#18181B")
            $xboxDlgBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#52525B")
            $txtXboxDlgTitle.Text = "[中文] 目前已略過 Xbox 環境自動檢測 | [EN] Xbox Auto-Check Skipped"
            $txtXboxDlgSub.Text = "[中文] 點擊「重新檢測」可立即執行單次 Xbox 診斷；若仍需修復也可直接使用下方官方工具。`n[EN] Click 'Re-check' to run diagnostics now, or use the official repair tools below anytime."
        } elseif ($report.IsHealthy) {
            $xboxDlgBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#052E16")
            $xboxDlgBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#16A34A")
            $txtXboxDlgTitle.Text = "[中文] Xbox 與遊戲服務環境正常 | [EN] Xbox & Gaming Services Healthy"
            $txtXboxDlgSub.Text = "[中文] 所有必要 Xbox 服務與元件均正常。若遊戲仍發生登入或存檔同步異常，仍可使用下方官方工具修復。`n[EN] All essential Xbox services and packages are healthy. You may still run the official repair tool below if sign-in/sync issues occur."
        } else {
            $xboxDlgBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#422006")
            $xboxDlgBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#D97706")
            $txtXboxDlgTitle.Text = "[中文] 偵測到 $($report.WarningCount) 項 Xbox 環境異常 | [EN] $($report.WarningCount) Xbox Environment Warning(s) Detected"
            $txtXboxDlgSub.Text = "[中文] 建議點擊下方「下載並執行修復工具」或開啟官方頁面修復 Gaming Services 與 Xbox 元件。`n[EN] Click 'Download & Run Tool' or open the official URL below to repair Gaming Services and Xbox components."
        }
    }

    & $bindXboxReport $InitialScanResult.XboxReport

    $btnDownloadRunRepair.Add_Click({
        $confirm = [System.Windows.Forms.MessageBox]::Show(
            "[中文] 即將從微軟官方網址下載 GamingRepairTool.exe：`n$($script:GamingRepairToolUrl)`n`n下載後將驗證 Microsoft 數位簽章，並啟動官方修復工具（會跳出 Windows UAC 權限確認）。確定要繼續嗎？`n`n[EN] This will download GamingRepairTool.exe from Microsoft:`n$($script:GamingRepairToolUrl)`n`nThe Microsoft Authenticode signature will be verified before launching (Windows UAC prompt will appear). Continue?",
            "下載並執行官方修復工具 / Download & Run GamingRepairTool",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $btnDownloadRunRepair.IsEnabled = $false
        $tempExe = Join-Path ([System.IO.Path]::GetTempPath()) "GamingRepairTool.exe"
        try {
            Write-BilingualLog `
                -Zh "使用者請求下載微軟官方 Gaming Services 修復工具：$($script:GamingRepairToolUrl)" `
                -En "User initiated download of official Gaming Services Repair Tool: $($script:GamingRepairToolUrl)" `
                -Level "INFO"

            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $script:GamingRepairToolUrl -OutFile $tempExe -UseBasicParsing -ErrorAction Stop

            $sig = Get-AuthenticodeSignature -FilePath $tempExe -ErrorAction Stop
            if ($sig.Status -ne "Valid" -or ($sig.SignerCertificate.Subject -notmatch "Microsoft")) {
                if (Test-Path -LiteralPath $tempExe) {
                    Remove-Item -LiteralPath $tempExe -Force -ErrorAction SilentlyContinue
                }
                throw "Authenticode signature verification failed (Status: $($sig.Status))."
            }

            Write-BilingualLog `
                -Zh "已驗證 Microsoft 數位簽章，正在啟動 GamingRepairTool.exe..." `
                -En "Microsoft digital signature verified. Launching GamingRepairTool.exe..." `
                -Level "SUCCESS"

            Start-Process -FilePath $tempExe -ErrorAction Stop
        } catch {
            $errMsg = $_.Exception.Message
            Write-BilingualLog `
                -Zh "下載或啟動 GamingRepairTool 失敗：$errMsg" `
                -En "Failed to download or launch GamingRepairTool: $errMsg" `
                -Level "ERROR"

            $openFallback = [System.Windows.Forms.MessageBox]::Show(
                "[中文] 自動下載或啟動失敗：$errMsg`n是否改用瀏覽器開啟 $($script:GamingRepairToolUrl)？`n`n[EN] Automatic download/launch failed: $errMsg`nOpen $($script:GamingRepairToolUrl) in your browser instead?",
                "修復工具下載失敗 / Download Failed",
                [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            )
            if ($openFallback -eq [System.Windows.Forms.DialogResult]::Yes) {
                Start-Process $script:GamingRepairToolUrl -ErrorAction SilentlyContinue
            }
        } finally {
            $btnDownloadRunRepair.IsEnabled = $true
        }
    })

    $btnOpenRepairUrl.Add_Click({
        try {
            Write-BilingualLog `
                -Zh "使用者於瀏覽器開啟官方修復連結：$($script:GamingRepairToolUrl)" `
                -En "User opened official repair URL in browser: $($script:GamingRepairToolUrl)" `
                -Level "INFO"
            Start-Process $script:GamingRepairToolUrl -ErrorAction Stop
        } catch {
            Show-FatalError "Cannot open URL $($script:GamingRepairToolUrl): $($_.Exception.Message)"
        }
    })

    $btnOpenXboxApp.Add_Click({
        $xboxPkg = Get-AppxPackage -Name "Microsoft.GamingApp" -ErrorAction SilentlyContinue
        if (-not $xboxPkg) {
            [void][System.Windows.Forms.MessageBox]::Show(
                "[中文] 系統尚未安裝 Xbox PC 應用程式 (Microsoft.GamingApp)，請改用「下載並執行修復工具」或「開啟官網連結」。`n`n[EN] Xbox PC App (Microsoft.GamingApp) is not installed. Please use 'Download & Run Tool' or 'Open URL' instead.",
                "未安裝 Xbox App / Xbox App Not Found",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
            return
        }

        try {
            Write-BilingualLog `
                -Zh "正在開啟 Xbox 應用程式供使用者執行內建修復工具..." `
                -En "Opening Xbox App for built-in Gaming Services Repair Tool..." `
                -Level "INFO"
            Start-Process "xbox://" -ErrorAction Stop
            [void][System.Windows.Forms.MessageBox]::Show(
                "[中文] Xbox 應用程式已開啟，請依序點擊：`n個人資料相片 -> 支援 (Support) -> 遊戲服務修復工具 (Gaming Services Repair Tool) -> 開始疑難排解。`n`n[EN] Xbox App opened. Navigate to:`nProfile icon -> Support -> Gaming Services Repair Tool -> Start Troubleshooting.",
                "Xbox App 修復指引 / Xbox App Repair Steps",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
        } catch {
            Show-FatalError "Cannot launch Xbox App: $($_.Exception.Message)"
        }
    })

    $btnXboxSkip.Add_Click({
        if ($OnSkipXboxRequested) {
            & $OnSkipXboxRequested
        }
        $dlg.Close()
    })

    $btnXboxRecheck.Add_Click({
        $updatedScan = & $OnRescanRequested
        if ($updatedScan -and $updatedScan.XboxReport) {
            & $bindXboxReport $updatedScan.XboxReport
        }
    })

    $btnXboxClose.Add_Click({
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
}

# ==============================================================================
# [中文] 主執行流程（支援 -CheckOnly 命令列模式與預設 WPF 深色互動介面模式）
# [EN]   Main Execution Flow (Supports -CheckOnly CLI Mode & Default WPF Dark GUI)
# ==============================================================================
$consoleHandle = [IntPtr]::Zero
$consoleWasHidden = $false

try {
    Write-BilingualLog `
        -Zh "正在啟動 Forza Horizon 6 環境與 Xbox 狀態檢查..." `
        -En "Starting Forza Horizon 6 pre-launch & Xbox environment check..." `
        -Level "INFO"

    # --------------------------------------------------------------------------
    # [中文] 模式 A：純命令列檢查模式 (-CheckOnly)
    # [EN]   Mode A: Headless CLI Check Mode (-CheckOnly)
    # --------------------------------------------------------------------------
    if ($CheckOnly) {
        $scan = Invoke-EnvironmentScan -SkipXbox ([bool]$SkipXboxCheck)
        $xboxStatsZh = if ($scan.XboxSkipped) { "Xbox 檢測已略過" } else { "Xbox 異常 $($scan.XboxWarnCount) 項" }
        $xboxStatsEn = if ($scan.XboxSkipped) { "Xbox check skipped" } else { "$($scan.XboxWarnCount) Xbox warning(s)" }
        Write-BilingualLog `
            -Zh "掃描統計：$($scan.ProcessCount) 個程序 / $($scan.ServiceCount) 項背景服務 / $($scan.DriverCount) 個執行中驅動 / $xboxStatsZh" `
            -En "Scan summary: $($scan.ProcessCount) processes / $($scan.ServiceCount) services / $($scan.DriverCount) running drivers / $xboxStatsEn" `
            -Level "INFO"

        if ($scan.DriverCount -eq 0) {
            Write-BilingualLog `
                -Zh "警告：無法讀取驅動清單，建議重新開機或以系統管理員權限執行。" `
                -En "Warning: Unable to read running drivers; consider rebooting or running as administrator." `
                -Level "WARN"
        }

        if ($scan.XboxSkipped) {
            Write-BilingualLog `
                -Zh "Xbox 環境檢查：已依參數 (-SkipXboxCheck) 略過 Xbox 與 Gaming Services 檢測（防作弊環境檢查仍完整執行）。" `
                -En "Xbox environment check: Skipped Xbox & Gaming Services check via -SkipXboxCheck (anti-cheat checks still executed in full)." `
                -Level "INFO"
        } elseif ($scan.XboxReport.IsHealthy) {
            Write-BilingualLog `
                -Zh "Xbox 環境檢查：所有必要 Xbox Live 服務與遊戲服務元件狀態正常。" `
                -En "Xbox environment check: All essential Xbox Live services and Gaming Services packages are healthy." `
                -Level "SUCCESS"
        } else {
            Write-BilingualLog `
                -Zh "Xbox 環境警告：偵測到 $($scan.XboxWarnCount) 項異常，建議使用官方工具修復：$($script:GamingRepairToolUrl)" `
                -En "Xbox environment warning: $($scan.XboxWarnCount) issue(s) found. Repair using official tool: $($script:GamingRepairToolUrl)" `
                -Level "WARN"
        }

        foreach ($item in $scan.Items) {
            $itemLevel = if ($item.Category -eq "Xbox") { "WARN" } else { "ERROR" }
            Write-BilingualLog `
                -Zh "[$($item.Level)] $($item.TypeLabel) | 項目：$($item.TargetName) | $($item.Detail)" `
                -En "[$($item.Level)] $($item.TypeLabel) | Target: $($item.TargetName) | $($item.Detail)" `
                -Level $itemLevel
        }

        if ($scan.CriticalCount -gt 0 -or $scan.BlockCount -gt 0) {
            Write-BilingualLog `
                -Zh "檢查未通過：偵測到 $($scan.CriticalCount) 項核心驅動殘留與 $($scan.BlockCount) 項風險項目，已鎖定啟動。" `
                -En "Check FAILED: Detected $($scan.CriticalCount) kernel driver(s) and $($scan.BlockCount) blocking item(s). Game launch blocked." `
                -Level "ERROR"
            $script:ExitCode = 2
        } else {
            Write-BilingualLog `
                -Zh "檢查通過：防作弊相容環境乾淨無風險。" `
                -En "Check PASSED: System environment is clean and ready for Forza Horizon 6." `
                -Level "SUCCESS"
            $script:ExitCode = 0
        }
        exit $script:ExitCode
    }

    # --------------------------------------------------------------------------
    # [中文] 模式 B：WPF 深色互動介面模式（預設模式）
    # [EN]   Mode B: Interactive Dark-Mode WPF GUI Mode (Default)
    # --------------------------------------------------------------------------
    if (-not $KeepConsole) {
        $consoleHandle = [Win32GuiHelper]::GetConsoleWindow()
        if ($consoleHandle -ne [IntPtr]::Zero -and [Win32GuiHelper]::IsWindowVisible($consoleHandle)) {
            [void][Win32GuiHelper]::ShowWindow($consoleHandle, 0)
            $consoleWasHidden = $true
        }
    }

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Forza Horizon 6 啟動前環境與 Xbox 檢查 / Pre-Launch &amp; Xbox Checker"
        Width="980" Height="680" MinWidth="860" MinHeight="580"
        WindowStartupLocation="CenterScreen"
        Background="#141417" Foreground="#F4F4F5"
        FontFamily="Microsoft JhengHei UI, Segoe UI">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="Background" Value="#27272A"/>
            <Setter Property="BorderBrush" Value="#3F3F46"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="13,8"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="BtnBorder"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6"
                                Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.75"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="BtnBorder" Property="Opacity" Value="0.38"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="GridViewColumnHeader">
            <Setter Property="Background" Value="#222228"/>
            <Setter Property="Foreground" Value="#D4D4D8"/>
            <Setter Property="BorderBrush" Value="#32323A"/>
            <Setter Property="BorderThickness" Value="0,0,1,1"/>
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
        </Style>

        <Style TargetType="ListViewItem">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#E4E4E7"/>
            <Setter Property="Padding" Value="4,6"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
            <Setter Property="BorderBrush" Value="#26262E"/>
            <Style.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="#25252D"/>
                </Trigger>
                <Trigger Property="IsSelected" Value="True">
                    <Setter Property="Background" Value="#343442"/>
                </Trigger>
            </Style.Triggers>
        </Style>
    </Window.Resources>

    <Grid Margin="20">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <!-- [中文] 頂部狀態橫幅 / [EN] Top Status Banner -->
        <Border x:Name="StatusBanner" Grid.Row="0" Background="#1F2937" BorderBrush="#374151" BorderThickness="1" CornerRadius="8" Padding="16,14">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                    <TextBlock x:Name="TxtStatusTitle" Text="[中文] 正在準備環境檢查... | [EN] Preparing environment check..." FontSize="15.5" FontWeight="Bold" Foreground="#F9FAFB" TextWrapping="Wrap"/>
                    <TextBlock x:Name="TxtStatusSub" Text="[中文] 請稍候，正在掃描程序、模組、服務、核心驅動與 Xbox 環境。&#x0a;[EN] Please wait, scanning processes, modules, services, kernel drivers, and Xbox environment." FontSize="12" Foreground="#D1D5DB" Margin="0,5,0,0" TextWrapping="Wrap"/>
                </StackPanel>
                <Button x:Name="BtnCancelCountdown" Grid.Column="1" Content="取消自動啟動 / Cancel Auto-Launch" Background="#3F3F46" BorderBrush="#52525B" VerticalAlignment="Center" Visibility="Collapsed" Margin="12,0,0,0"/>
            </Grid>
        </Border>

        <!-- [中文] 掃描統計列 / [EN] Scan Statistics Row -->
        <Grid Grid.Row="1" Margin="2,10,2,8">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <TextBlock x:Name="TxtScanStats" Grid.Column="0" Text="[中文] 掃描統計：等待掃描中 | [EN] Scan stats: Waiting..." FontSize="11.5" Foreground="#A1A1AA" VerticalAlignment="Center" TextWrapping="Wrap"/>
            <CheckBox x:Name="ChkAutoLaunch" Grid.Column="1" Content="環境乾淨時自動倒數啟動 / Auto-launch when clean" IsChecked="True" Foreground="#D4D4D8" FontSize="12" VerticalAlignment="Center" Margin="10,0,0,0"/>
        </Grid>

        <!-- [中文] Xbox 環境狀態列 / [EN] Xbox Environment Status Card -->
        <Border x:Name="XboxBanner" Grid.Row="2" Background="#1C1C22" BorderBrush="#32323A" BorderThickness="1" CornerRadius="8" Padding="14,10" Margin="0,0,0,10">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                    <TextBlock x:Name="TxtXboxTitle" Text="[中文] Xbox 環境檢查：等待掃描中... | [EN] Xbox Environment: Waiting..." FontSize="13" FontWeight="SemiBold" Foreground="#E4E4E7" TextWrapping="Wrap"/>
                    <TextBlock x:Name="TxtXboxSub" Text="[中文] 將檢查 Gaming Services 與 Xbox Live 服務及套件，並提供官方修復工具連結。 | [EN] Checks Gaming Services &amp; Xbox Live components with official repair tool support." FontSize="11.5" Foreground="#A1A1AA" Margin="0,3,0,0" TextWrapping="Wrap"/>
                </StackPanel>
                <CheckBox x:Name="ChkSkipXbox" Grid.Column="1" Content="略過 Xbox 檢測 / Skip Xbox Check" Foreground="#D4D4D8" FontSize="12" VerticalAlignment="Center" Margin="12,0,4,0"/>
                <Button x:Name="BtnXboxRepair" Grid.Column="2" Content="Xbox 檢測與修復 / Xbox Repair" Background="#0E7490" BorderBrush="#0891B2" VerticalAlignment="Center" Margin="10,0,0,0"/>
            </Grid>
        </Border>

        <!-- [中文] 偵測項目清單 / [EN] Detected Items List -->
        <Border Grid.Row="3" Background="#1B1B20" BorderBrush="#2E2E36" BorderThickness="1" CornerRadius="8" Padding="2">
            <ListView x:Name="LstIssues" Background="Transparent" BorderThickness="0" Foreground="#F4F4F5" SelectionMode="Single">
                <ListView.View>
                    <GridView>
                        <GridViewColumn Header="等級 / Level" Width="115" DisplayMemberBinding="{Binding Level}"/>
                        <GridViewColumn Header="風險類型 / Category" Width="195" DisplayMemberBinding="{Binding TypeLabel}"/>
                        <GridViewColumn Header="程序或項目名稱 / Target" Width="215" DisplayMemberBinding="{Binding TargetName}"/>
                        <GridViewColumn Header="詳細說明 / Details" Width="390" DisplayMemberBinding="{Binding Detail}"/>
                    </GridView>
                </ListView.View>
            </ListView>
        </Border>

        <!-- [中文] 底部提示 / [EN] Bottom Hint -->
        <TextBlock x:Name="TxtHint" Grid.Row="4" Text="[中文] 提示：系統匣常駐工具（如 WeMod）請於右下角完全結束；核心驅動殘留需重開機；Xbox 異常可點擊「Xbox 檢測與修復」使用 aka.ms/GamingRepairTool。&#x0a;[EN] Tip: Exit tray apps (e.g., WeMod) completely; kernel drivers require a reboot; for Xbox issues click 'Xbox Repair' for aka.ms/GamingRepairTool." FontSize="11.5" Foreground="#A1A1AA" Margin="2,10,2,12" TextWrapping="Wrap"/>

        <!-- [中文] 操作按鈕列 / [EN] Action Buttons Row -->
        <Grid Grid.Row="5">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>

            <Button x:Name="BtnCloseSelected" Grid.Column="0" Content="關閉選取項目 / Close Selected" Background="#7F1D1D" BorderBrush="#991B1B" Margin="0,0,8,0" IsEnabled="False"/>
            <Button x:Name="BtnCloseAll" Grid.Column="1" Content="一鍵關閉風險程序 / Close All Risks" Background="#991B1B" BorderBrush="#B91C1C" Margin="0,0,8,0" IsEnabled="False"/>

            <Button x:Name="BtnRescan" Grid.Column="3" Content="重新掃描 / Rescan" Background="#27272A" BorderBrush="#3F3F46" Margin="0,0,8,0"/>
            <Button x:Name="BtnLaunch" Grid.Column="4" Content="啟動 Forza Horizon 6 / Launch Game" Background="#15803D" BorderBrush="#16A34A" FontWeight="SemiBold" IsEnabled="False"/>
        </Grid>
    </Grid>
</Window>
'@

    $window = [System.Windows.Markup.XamlReader]::Parse($xaml)

    # [中文] 啟用 Windows 11 原生深色標題列
    # [EN]   Enable Windows 11 native dark title bar
    $window.Add_SourceInitialized({
        try {
            $helper = New-Object System.Windows.Interop.WindowInteropHelper($window)
            $darkMode = 1
            [void][Win32GuiHelper]::DwmSetWindowAttribute($helper.Handle, 20, [ref]$darkMode, 4)
        } catch {
            # [中文] 不支援深色標題列時略過
            # [EN]   Skip if OS does not support DWM dark mode attribute
        }
    })

    # [中文] 綁定介面控制項
    # [EN]   Bind WPF UI controls
    $statusBanner       = $window.FindName("StatusBanner")
    $txtStatusTitle     = $window.FindName("TxtStatusTitle")
    $txtStatusSub       = $window.FindName("TxtStatusSub")
    $btnCancelCountdown = $window.FindName("BtnCancelCountdown")
    $txtScanStats       = $window.FindName("TxtScanStats")
    $chkAutoLaunch      = $window.FindName("ChkAutoLaunch")
    $xboxBanner         = $window.FindName("XboxBanner")
    $txtXboxTitle       = $window.FindName("TxtXboxTitle")
    $txtXboxSub         = $window.FindName("TxtXboxSub")
    $chkSkipXbox        = $window.FindName("ChkSkipXbox")
    $btnXboxRepair      = $window.FindName("BtnXboxRepair")
    $lstIssues          = $window.FindName("LstIssues")
    $btnCloseSelected   = $window.FindName("BtnCloseSelected")
    $btnCloseAll        = $window.FindName("BtnCloseAll")
    $btnRescan          = $window.FindName("BtnRescan")
    $btnLaunch          = $window.FindName("BtnLaunch")

    if ($NoAutoLaunch) {
        $chkAutoLaunch.IsChecked = $false
    }
    if ($SkipXboxCheck) {
        $chkSkipXbox.IsChecked = $true
    }

    $script:UiReady = $false
    $script:CurrentScanResult = $null
    $script:CountdownLeft = $script:DefaultCountdown
    $script:GameLaunched = $false

    # [中文] 建立自動啟動倒數計時器
    # [EN]   Create auto-launch countdown DispatcherTimer
    $script:LaunchTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:LaunchTimer.Interval = [TimeSpan]::FromSeconds(1)

    function Stop-AutoLaunchCountdown {
        if ($script:LaunchTimer.IsEnabled) {
            $script:LaunchTimer.Stop()
        }
        $btnCancelCountdown.Visibility = [System.Windows.Visibility]::Collapsed
    }

    function Start-ForzaGame {
        Stop-AutoLaunchCountdown
        try {
            Write-BilingualLog `
                -Zh "所有環境檢查通過，正在透過 Steam 協定啟動 Forza Horizon 6：$($script:Fh6LaunchUri)" `
                -En "Checks passed. Launching Forza Horizon 6 via Steam URI: $($script:Fh6LaunchUri)" `
                -Level "SUCCESS"
            Start-Process $script:Fh6LaunchUri -ErrorAction Stop
            $script:GameLaunched = $true
            $script:ExitCode = 0
            $window.Close()
        } catch {
            $script:ExitCode = 1
            Show-FatalError "無法透過 Steam 啟動遊戲 / Cannot launch game via Steam: $($_.Exception.Message)"
        }
    }

    $script:LaunchTimer.Add_Tick({
        $script:CountdownLeft--
        if ($script:CountdownLeft -le 0) {
            Start-ForzaGame
        } else {
            $txtStatusSub.Text = "[中文] 環境乾淨無風險，將於 $($script:CountdownLeft) 秒後自動啟動 Forza Horizon 6...`n[EN] Environment is clean. Launching Forza Horizon 6 in $($script:CountdownLeft)s..."
        }
    })

    # [中文] 執行掃描並更新介面狀態
    # [EN]   Run scan and update WPF UI banners, Xbox status card, and list
    function Update-ScanUI {
        param([bool]$AllowAutoCountdown = $true)

        Stop-AutoLaunchCountdown
        $btnRescan.IsEnabled = $false
        $btnLaunch.IsEnabled = $false
        $btnCloseSelected.IsEnabled = $false
        $btnCloseAll.IsEnabled = $false
        $txtStatusTitle.Text = "[中文] 正在掃描系統環境... | [EN] Scanning system environment..."
        $txtStatusSub.Text = "[中文] 正在檢查程序、模組、背景服務、核心驅動與 Xbox 環境，請稍候。`n[EN] Checking processes, modules, services, kernel drivers, and Xbox environment..."
        [System.Windows.Forms.Application]::DoEvents()

        $skipXboxNow = [bool]$chkSkipXbox.IsChecked
        $scan = Invoke-EnvironmentScan -SkipXbox $skipXboxNow
        $script:CurrentScanResult = $scan

        $lstIssues.ItemsSource = $null
        $lstIssues.ItemsSource = $scan.Items

        $statsText = "[中文] 已掃描：$($scan.ProcessCount) 個程序 / $($scan.ServiceCount) 項背景服務 / $($scan.DriverCount) 個執行中驅動 | [EN] Scanned: $($scan.ProcessCount) processes / $($scan.ServiceCount) services / $($scan.DriverCount) drivers"
        if ($scan.DriverCount -eq 0) {
            $statsText += "`n[中文] 警告：無法讀取驅動清單，建議重開機或以系統管理員執行 | [EN] Warning: Driver list unavailable; consider reboot or admin rights"
        }
        $txtScanStats.Text = $statsText

        $xboxLogZh = if ($scan.XboxSkipped) { "Xbox狀態=已略過" } else { "Xbox警告=$($scan.XboxWarnCount)" }
        $xboxLogEn = if ($scan.XboxSkipped) { "xbox=skipped" } else { "xboxWarnings=$($scan.XboxWarnCount)" }
        Write-BilingualLog `
            -Zh "GUI 掃描完成：$($scan.ProcessCount) 程序 / $($scan.ServiceCount) 服務 / $($scan.DriverCount) 驅動；核心驅動=$($scan.CriticalCount)，阻擋項目=$($scan.BlockCount)，$xboxLogZh" `
            -En "GUI scan done: $($scan.ProcessCount) procs / $($scan.ServiceCount) svcs / $($scan.DriverCount) drivers; critical=$($scan.CriticalCount), blocked=$($scan.BlockCount), $xboxLogEn" `
            -Level "INFO"

        # [中文] 更新 Xbox 環境狀態卡
        # [EN]   Update Xbox Environment status card
        if ($scan.XboxSkipped) {
            $xboxBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#18181B")
            $xboxBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#3F3F46")
            $txtXboxTitle.Text = "[中文] Xbox 環境檢查：已略過（未執行 Gaming Services 與 Xbox 元件掃描） | [EN] Xbox Environment: Check Skipped"
            $txtXboxSub.Text = "[中文] 取消勾選「略過 Xbox 檢測」即可恢復檢測；仍可點擊右側按鈕手動開啟官方修復工具 (aka.ms/GamingRepairTool)。 | [EN] Uncheck 'Skip Xbox Check' to resume, or click right button anytime for aka.ms/GamingRepairTool."
        } elseif ($scan.XboxReport.IsHealthy) {
            $xboxBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#052E16")
            $xboxBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#16A34A")
            $txtXboxTitle.Text = "[中文] Xbox 環境檢查：正常（Gaming Services 與 Xbox Live 元件皆就緒） | [EN] Xbox Environment: Healthy"
            $txtXboxSub.Text = "[中文] 如需手動診斷或修復，可點擊右側開啟修復中心 (aka.ms/GamingRepairTool)。 | [EN] Click right button anytime for Xbox diagnostics or aka.ms/GamingRepairTool."
        } else {
            $xboxBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#422006")
            $xboxBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#D97706")
            $txtXboxTitle.Text = "[中文] Xbox 環境檢查：偵測到 $($scan.XboxWarnCount) 項異常（可能影響登入或雲端存檔） | [EN] Xbox Environment: $($scan.XboxWarnCount) Warning(s)"
            $txtXboxSub.Text = "[中文] 建議點擊右側「Xbox 檢測與修復」執行微軟官方工具 https://aka.ms/GamingRepairTool。 | [EN] Click 'Xbox Repair' to diagnose or run https://aka.ms/GamingRepairTool."
        }

        $closableProcs = @($scan.Items | Where-Object { $_.ProcessId -gt 0 })
        $btnCloseAll.IsEnabled = ($closableProcs.Count -gt 0)
        $btnRescan.IsEnabled = $true

        if ($scan.CriticalCount -gt 0) {
            $script:ExitCode = 2
            $statusBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#3B0764")
            $statusBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#9333EA")
            $txtStatusTitle.Text = "[中文] 嚴重阻擋：偵測到殘留的核心驅動（已鎖定啟動） | [EN] CRITICAL BLOCK: Kernel Driver Detected"
            $txtStatusSub.Text = "[中文] 單純關閉工具無法卸載核心驅動，請儲存工作並直接重新開機後再執行本檢查。`n[EN] Closing tools will not unload kernel drivers. Please save your work and reboot Windows first."
            $btnLaunch.IsEnabled = $false
        } elseif ($scan.BlockCount -gt 0) {
            $script:ExitCode = 2
            $statusBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#450A0A")
            $statusBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#DC2626")
            $txtStatusTitle.Text = "[中文] 檢查未通過：偵測到 $($scan.BlockCount) 個風險項目（已鎖定啟動） | [EN] CHECK FAILED: $($scan.BlockCount) Blocking Risk(s) Found"
            $txtStatusSub.Text = "[中文] 請點選下方按鈕關閉風險程序，或手動結束服務後再按「重新掃描」。`n[EN] Close the flagged processes below or stop background services, then click Rescan."
            $btnLaunch.IsEnabled = $false
        } else {
            $script:ExitCode = 0
            $btnLaunch.IsEnabled = $true

            if ($scan.XboxWarnCount -gt 0) {
                $statusBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#422006")
                $statusBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#D97706")
                $txtStatusTitle.Text = "[中文] 防作弊檢查通過，但偵測到 Xbox 環境異常（已暫停自動啟動） | [EN] Anti-Cheat Clean, Xbox Warning Detected"
                $txtStatusSub.Text = "[中文] 建議先點擊「Xbox 檢測與修復」修復元件，或直接點擊右下角按鈕手動啟動遊戲。`n[EN] Repair Xbox components via 'Xbox Repair', or launch manually using the button below."
            } else {
                $statusBanner.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#052E16")
                $statusBanner.BorderBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#16A34A")
                if ($scan.XboxSkipped) {
                    $txtStatusTitle.Text = "[中文] 防作弊檢查通過（已略過 Xbox 檢測） | [EN] Anti-Cheat Checks Passed (Xbox Skipped)"
                } else {
                    $txtStatusTitle.Text = "[中文] 全部檢查通過：系統與 Xbox 環境皆正常 | [EN] ALL CHECKS PASSED: Environment Clean"
                }

                if ($AllowAutoCountdown -and $chkAutoLaunch.IsChecked) {
                    $script:CountdownLeft = $script:DefaultCountdown
                    $txtStatusSub.Text = "[中文] 環境乾淨無風險，將於 $($script:CountdownLeft) 秒後自動啟動 Forza Horizon 6...`n[EN] Environment is clean. Launching Forza Horizon 6 in $($script:CountdownLeft)s..."
                    $btnCancelCountdown.Visibility = [System.Windows.Visibility]::Visible
                    $script:LaunchTimer.Start()
                } else {
                    $txtStatusSub.Text = "[中文] 可隨時點擊右下角「啟動 Forza Horizon 6 / Launch Game」進入遊戲。`n[EN] Click 'Launch Game' at the bottom right whenever you are ready."
                }
            }
        }
        return $scan
    }

    # [中文] 清單選取狀態變更時，控制「關閉選取項目」按鈕啟用
    # [EN]   Enable 'Close Selected' button when an issue row is selected
    $lstIssues.Add_SelectionChanged({
        $selected = $lstIssues.SelectedItem
        $btnCloseSelected.IsEnabled = ($null -ne $selected)
    })

    # [中文] 取消自動啟動倒數
    # [EN]   Cancel auto-launch countdown
    $btnCancelCountdown.Add_Click({
        Stop-AutoLaunchCountdown
        $txtStatusSub.Text = "[中文] 已取消自動啟動，可手動點擊右下角按鈕啟動遊戲。`n[EN] Auto-launch cancelled. Click 'Launch Game' manually when ready."
    })

    $chkAutoLaunch.Add_Unchecked({
        Stop-AutoLaunchCountdown
        if ($script:CurrentScanResult -and $script:CurrentScanResult.CriticalCount -eq 0 -and $script:CurrentScanResult.BlockCount -eq 0 -and $script:CurrentScanResult.XboxWarnCount -eq 0) {
            $txtStatusSub.Text = "[中文] 已關閉自動倒數，請手動點擊按鈕啟動遊戲。`n[EN] Auto-launch disabled. Click 'Launch Game' manually."
        }
    })

    # [中文] 切換「略過 Xbox 檢測」核取方塊
    # [EN]   Toggle 'Skip Xbox Check' checkbox
    $chkSkipXbox.Add_Click({
        if (-not $script:UiReady) { return }
        if ($chkSkipXbox.IsChecked) {
            Write-BilingualLog `
                -Zh "使用者已勾選「略過 Xbox 檢測」（將略過 Gaming Services 與 Xbox 環境檢查）。" `
                -En "User enabled 'Skip Xbox Check' (Gaming Services & Xbox check will be skipped)." `
                -Level "INFO"
        } else {
            Write-BilingualLog `
                -Zh "使用者已取消「略過 Xbox 檢測」，恢復完整 Xbox 環境檢查。" `
                -En "User disabled 'Skip Xbox Check'; resuming full Xbox environment check." `
                -Level "INFO"
        }
        [void](Update-ScanUI -AllowAutoCountdown $false)
    })

    # [中文] 開啟 Xbox 檢測與修復視窗
    # [EN]   Open Xbox Diagnostics & Repair dialog
    $btnXboxRepair.Add_Click({
        Stop-AutoLaunchCountdown
        if (-not $script:CurrentScanResult) { return }
        Show-XboxRepairDialog -OwnerWindow $window -InitialScanResult $script:CurrentScanResult -OnRescanRequested {
            if ($chkSkipXbox.IsChecked) {
                $chkSkipXbox.IsChecked = $false
            }
            return (Update-ScanUI -AllowAutoCountdown $false)
        } -OnSkipXboxRequested {
            $chkSkipXbox.IsChecked = $true
            [void](Update-ScanUI -AllowAutoCountdown $false)
        }
    })

    # [中文] 關閉選取項目按鈕
    # [EN]   Close selected item button handler
    $btnCloseSelected.Add_Click({
        $selected = $lstIssues.SelectedItem
        if (-not $selected) { return }

        if ($selected.Category -eq "Xbox") {
            Stop-AutoLaunchCountdown
            Show-XboxRepairDialog -OwnerWindow $window -InitialScanResult $script:CurrentScanResult -OnRescanRequested {
                if ($chkSkipXbox.IsChecked) {
                    $chkSkipXbox.IsChecked = $false
                }
                return (Update-ScanUI -AllowAutoCountdown $false)
            } -OnSkipXboxRequested {
                $chkSkipXbox.IsChecked = $true
                [void](Update-ScanUI -AllowAutoCountdown $false)
            }
            return
        }

        if ($selected.Category -eq "Driver") {
            [void][System.Windows.Forms.MessageBox]::Show(
                "[中文] 「$($selected.TargetName)」屬於核心驅動，無法透過關閉程式移除，請直接重新開機。`n`n[EN] '$($selected.TargetName)' is a kernel driver and cannot be closed as an app. Please reboot Windows.",
                "需要重新開機 / Reboot Required",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            )
            return
        }

        if ($selected.Category -eq "Service") {
            [void][System.Windows.Forms.MessageBox]::Show(
                "[中文] 「$($selected.TargetName)」屬於背景服務，請開啟工作管理員或「服務 (services.msc)」將其停止後再重新掃描。`n`n[EN] '$($selected.TargetName)' is a background service. Please stop it via Task Manager or services.msc, then rescan.",
                "請手動停止背景服務 / Stop Service Manually",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            )
            return
        }

        $confirm = [System.Windows.Forms.MessageBox]::Show(
            "[中文] 確定要關閉以下程序嗎？`n$($selected.TargetName)`n（若有未儲存資料請先自行存檔）`n`n[EN] Are you sure you want to terminate this process?`n$($selected.TargetName)`n(Save any unsaved work first.)",
            "確認關閉程序 / Confirm Process Termination",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($confirm -eq [System.Windows.Forms.DialogResult]::Yes) {
            $ok = Close-TargetProcess -TargetPid $selected.ProcessId
            if (-not $ok) {
                [void][System.Windows.Forms.MessageBox]::Show(
                    "[中文] 無法關閉「$($selected.TargetName)」，可能是權限不足。請手動從系統匣或工作管理員結束。`n`n[EN] Failed to close '$($selected.TargetName)' (insufficient permissions). Please exit it manually from the system tray or Task Manager.",
                    "關閉失敗 / Failed to Close",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Warning
                )
            }
            Start-Sleep -Milliseconds 400
            [void](Update-ScanUI -AllowAutoCountdown $false)
        }
    })

    # [中文] 一鍵關閉所有可關閉的風險程序
    # [EN]   Close all closable blocking processes in one click
    $btnCloseAll.Add_Click({
        if (-not $script:CurrentScanResult) { return }
        $targets = @($script:CurrentScanResult.Items | Where-Object { $_.ProcessId -gt 0 })
        if ($targets.Count -eq 0) { return }

        $nameList = ($targets | ForEach-Object { "- $($_.TargetName)" }) -join "`n"
        $confirm = [System.Windows.Forms.MessageBox]::Show(
            "[中文] 確定要關閉以下 $($targets.Count) 個程序嗎？`n`n$nameList`n`n[EN] Are you sure you want to terminate these $($targets.Count) process(es)?`n`n$nameList",
            "確認一鍵關閉 / Confirm Close All",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($confirm -eq [System.Windows.Forms.DialogResult]::Yes) {
            $failed = @()
            foreach ($t in $targets) {
                if (-not (Close-TargetProcess -TargetPid $t.ProcessId)) {
                    $failed += $t.TargetName
                }
            }
            if ($failed.Count -gt 0) {
                $failText = $failed -join "`n"
                [void][System.Windows.Forms.MessageBox]::Show(
                    "[中文] 以下項目因權限不足無法自動關閉，請手動結束：`n`n$failText`n`n[EN] The following item(s) could not be closed automatically (insufficient privileges). Please exit manually:`n`n$failText",
                    "部分項目關閉失敗 / Some Items Failed to Close",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Warning
                )
            }
            Start-Sleep -Milliseconds 500
            [void](Update-ScanUI -AllowAutoCountdown $false)
        }
    })

    # [中文] 重新掃描按鈕
    # [EN]   Rescan button handler
    $btnRescan.Add_Click({
        [void](Update-ScanUI -AllowAutoCountdown $false)
    })

    # [中文] 立即啟動遊戲按鈕
    # [EN]   Launch game button handler
    $btnLaunch.Add_Click({
        Start-ForzaGame
    })

    # [中文] 視窗繪製完成後自動執行第一次掃描（並支援自動化測試用的 -AutoCloseGuiSeconds）
    # [EN]   Run initial scan on ContentRendered (and optional -AutoCloseGuiSeconds timer)
    $window.Add_ContentRendered({
        $script:UiReady = $true
        [void](Update-ScanUI -AllowAutoCountdown (-not $NoAutoLaunch))

        if ($AutoCloseGuiSeconds -gt 0) {
            $autoCloseTimer = New-Object System.Windows.Threading.DispatcherTimer
            $autoCloseTimer.Interval = [TimeSpan]::FromSeconds($AutoCloseGuiSeconds)
            $autoCloseTimer.Add_Tick({
                param($sender, $e)
                $sender.Stop()
                Stop-AutoLaunchCountdown
                $window.Close()
            })
            $autoCloseTimer.Start()
        }
    })

    # [中文] 關閉視窗時停止計時器
    # [EN]   Stop timer when window is closing
    $window.Add_Closing({
        Stop-AutoLaunchCountdown
    })

    [void]$window.ShowDialog()
    exit $script:ExitCode
} catch {
    $script:ExitCode = 1
    Show-FatalError "$($_.Exception.Message)`n$($_.ScriptStackTrace)"
    exit 1
} finally {
    # [中文] 確保退出前還原隱藏的主控台視窗，讓 Launch.bat 能正常顯示結果並結束
    # [EN]   Restore hidden console window on exit so Launch.bat can display results cleanly
    if ($consoleWasHidden -and $consoleHandle -ne [IntPtr]::Zero) {
        [void][Win32GuiHelper]::ShowWindow($consoleHandle, 5)
    }
}

# ==============================================================================
# Automated Self-Test Suite for Forza-Preflight-Checker
# ==============================================================================

$ErrorActionPreference = "Stop"
$rootPath = Split-Path -Parent $PSScriptRoot
$srcRoot = Join-Path $rootPath "src"

$script:PassedCount = 0
$script:FailedCount = 0

function Assert-True {
    param(
        [Parameter(Mandatory = $true)][bool]$Condition,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Details = ""
    )
    if ($Condition) {
        $script:PassedCount++
        Write-Host "[PASS] $Name" -ForegroundColor Green
    } else {
        $script:FailedCount++
        $msg = if ($Details) { "[FAIL] $Name -- $Details" } else { "[FAIL] $Name" }
        Write-Host $msg -ForegroundColor Red
    }
}

Write-Host "=== Running Forza-Preflight-Checker Self-Test Suite ===" -ForegroundColor Cyan

# 1. File Encoding & Line-Ending Checks
$psFiles = @(Get-ChildItem -Path $rootPath -Recurse -Filter "*.ps1")
Assert-True -Condition ($psFiles.Count -ge 10) -Name "Discovered all PowerShell modules ($($psFiles.Count) files)"

foreach ($f in $psFiles) {
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    Assert-True -Condition $hasBom -Name "UTF-8 BOM present: $($f.Name)"

    $raw = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    $hasBareLf = [regex]::IsMatch($raw, '(?<!\r)\n')
    Assert-True -Condition (-not $hasBareLf) -Name "CRLF line endings: $($f.Name)"

    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$parseErrors)
    Assert-True -Condition ($parseErrors.Count -eq 0) -Name "Syntax valid: $($f.Name)" -Details (($parseErrors | ForEach-Object { $_.Message }) -join "; ")
}

$xamlFiles = @(Get-ChildItem -Path (Join-Path $srcRoot "UI\Xaml") -Filter "*.xaml")
foreach ($xf in $xamlFiles) {
    $raw = [System.IO.File]::ReadAllText($xf.FullName, [System.Text.Encoding]::UTF8)
    $hasBareLf = [regex]::IsMatch($raw, '(?<!\r)\n')
    Assert-True -Condition (-not $hasBareLf) -Name "CRLF line endings: $($xf.Name)"
}

$batPath = Join-Path $rootPath "Launch.bat"
$batBytes = [System.IO.File]::ReadAllBytes($batPath)
$nonAscii = @($batBytes | Where-Object { $_ -gt 127 })
Assert-True -Condition ($nonAscii.Count -eq 0) -Name "Launch.bat is pure 7-bit ASCII" -Details "Found $($nonAscii.Count) non-ASCII byte(s)"
$batRaw = [System.IO.File]::ReadAllText($batPath, [System.Text.Encoding]::ASCII)
Assert-True -Condition (-not [regex]::IsMatch($batRaw, '(?<!\r)\n')) -Name "Launch.bat uses CRLF line endings"

# 2. Load Modules & Check Config Integrity
. (Join-Path $srcRoot "Config\AppConfig.ps1")
. (Join-Path $srcRoot "Config\LocalizationStrings.ps1")
. (Join-Path $srcRoot "Core\Logging.ps1")
. (Join-Path $srcRoot "Core\Settings.ps1")
. (Join-Path $srcRoot "Core\ProcessManager.ps1")
. (Join-Path $srcRoot "Core\PlatformLauncher.ps1")
. (Join-Path $srcRoot "Core\ScanEngine.ps1")

$cfg = Get-PreflightAppConfig
Assert-True -Condition ($cfg.BlockedDriverKeywords.Count -eq 4) -Name "Config: 4 BlockedDriverKeywords"
Assert-True -Condition ($cfg.BlockedProcessKeywords.Count -eq 22) -Name "Config: 22 BlockedProcessKeywords"
Assert-True -Condition ($cfg.ModHostGameNames.Count -eq 7) -Name "Config: 7 ModHostGameNames"
Assert-True -Condition ($cfg.BlockedModuleKeywords.Count -eq 6) -Name "Config: 6 BlockedModuleKeywords"
Assert-True -Condition ($cfg.BlockedServiceKeywords.Count -eq 6) -Name "Config: 6 BlockedServiceKeywords"
Assert-True -Condition ($cfg.XboxServiceSpecs.Count -eq 5) -Name "Config: 5 XboxServiceSpecs"
Assert-True -Condition ($cfg.XboxPackageSpecs.Count -eq 5) -Name "Config: 5 XboxPackageSpecs"

# 3. Localization Completeness & Single-Language Hygiene
$cjkRegex = '[\u4e00-\u9fff]'
$locCount = $script:LocalizationTable.Count
Assert-True -Condition ($locCount -ge 40) -Name "Localization table populated ($locCount keys)"

$badLocKeys = @()
foreach ($key in $script:LocalizationTable.Keys) {
    $entry = $script:LocalizationTable[$key]
    if ([string]::IsNullOrWhiteSpace($entry.Zh) -or [string]::IsNullOrWhiteSpace($entry.En)) {
        $badLocKeys += "$key (empty)"
        continue
    }
    if ($entry.En -match $cjkRegex) {
        $badLocKeys += "$key (CJK in En)"
    }
    if ($entry.Zh -match '\[EN\]|Cancel|Rescan') {
        $badLocKeys += "$key (mixed marker in Zh)"
    }
}
Assert-True -Condition ($badLocKeys.Count -eq 0) -Name "Localization single-language hygiene check" -Details ($badLocKeys -join ", ")

# 4. XAML Parse & Named Control Verification (Requires STA)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
. (Join-Path $srcRoot "UI\Theme.ps1")

$invalidIconKeys = @($script:IconGeometries.Keys | Where-Object {
    try {
        [void][System.Windows.Media.Geometry]::Parse($script:IconGeometries[$_])
        $false
    } catch {
        $true
    }
})
Assert-True -Condition ($script:IconGeometries.Count -gt 0 -and $invalidIconKeys.Count -eq 0) -Name "All Lucide icon geometries parse" -Details ($invalidIconKeys -join ", ")

$mainWin = Import-WpfWindowXaml -XamlFileName "MainWindow.xaml"
$expectedMainNames = @("StatusBanner", "StageStepperGrid", "LstIssues", "TabFilterAll", "TabFilterBlocking", "TabFilterXbox", "BtnCopySummary", "BtnOpenLogs", "BtnLaunch", "ScanProgressBar", "PnlScanningState", "PnlEmptyState", "MainRescanIcon", "MainLaunchIcon", "TxtXboxRepairButton", "TxtRescan", "TxtLaunch")
$missingMainNames = @($expectedMainNames | Where-Object { $null -eq $mainWin.FindName($_) })
Assert-True -Condition ($missingMainNames.Count -eq 0) -Name "MainWindow.xaml parses with all required controls" -Details ($missingMainNames -join ", ")
$mainRescanIcon = $mainWin.FindName("MainRescanIcon")
Set-IconGeometry -PathElement $mainRescanIcon -IconKey "Refresh"
Assert-True -Condition ($mainRescanIcon -is [System.Windows.Shapes.Path] -and $mainRescanIcon.Data.ToString() -eq ([System.Windows.Media.Geometry]::Parse($script:IconGeometries.Refresh)).ToString()) -Name "Refresh icon uses embedded Lucide geometry"
$mainWin.Close()

$appDlg = Import-WpfWindowXaml -XamlFileName "AppDialog.xaml"
Assert-True -Condition ($null -ne $appDlg.FindName("ToneBar") -and $null -ne $appDlg.FindName("TxtDlgBody")) -Name "AppDialog.xaml parses cleanly"
$appDlg.Close()

$xboxDlg = Import-WpfWindowXaml -XamlFileName "XboxRepairDialog.xaml"
$expectedXboxNames = @("LstXboxComponents", "PnlRepairProgress", "DownloadRepairIcon", "XboxRecheckIcon", "XboxCloseIcon", "TxtDownloadRunRepair", "TxtOpenXboxApp", "TxtXboxRecheck", "TxtXboxClose")
$missingXboxNames = @($expectedXboxNames | Where-Object { $null -eq $xboxDlg.FindName($_) })
Assert-True -Condition ($missingXboxNames.Count -eq 0) -Name "XboxRepairDialog.xaml parses with all icon controls" -Details ($missingXboxNames -join ", ")
$xboxDlg.Close()

# 5. Core Unit Tests
Assert-True -Condition (Test-IsSelfScriptPath -CandidatePath (Join-Path $rootPath "Check-Before-Forza.ps1") -RootPath $rootPath) -Name "Test-IsSelfScriptPath catches Check-Before-Forza.ps1"
Assert-True -Condition (Test-IsSelfScriptPath -CandidatePath (Join-Path $rootPath "Launch.bat") -RootPath $rootPath) -Name "Test-IsSelfScriptPath catches Launch.bat"
Assert-True -Condition (-not (Test-IsSelfScriptPath -CandidatePath "C:\Games\ForzaHorizon6.exe" -RootPath $rootPath)) -Name "Test-IsSelfScriptPath allows game executable"

$null = Initialize-Localization -RequestedLang "en"
$scanEn = Invoke-EnvironmentScan -SkipXbox $true
Assert-True -Condition ($scanEn.ProcessCount -gt 0) -Name "Invoke-EnvironmentScan finds running processes ($($scanEn.ProcessCount))"
Assert-True -Condition ($scanEn.StageResults.Count -eq 5 -and $scanEn.StageResults[4].State -eq "Skipped") -Name "Invoke-EnvironmentScan produces 5 StageResults with Stage 5 Skipped"
$summaryEn = Format-DiagnosticSummary -ScanResult $scanEn
Assert-True -Condition (-not ($summaryEn -match $cjkRegex)) -Name "Format-DiagnosticSummary in 'en' contains no CJK characters"

$null = Initialize-Localization -RequestedLang "zh-TW"
$summaryZh = Format-DiagnosticSummary -ScanResult $scanEn
Assert-True -Condition ($summaryZh -match "診斷報告") -Name "Format-DiagnosticSummary in 'zh-TW' produces Traditional Chinese output"

# 6. CLI & GUI Integration Smoke Tests
$mainScript = Join-Path $rootPath "Check-Before-Forza.ps1"
$psExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"

$cliOutEn = & $psExe -Sta -NoProfile -ExecutionPolicy Bypass -File $mainScript -CheckOnly -Lang en -SkipXboxCheck 2>&1
$cliExitEn = $LASTEXITCODE
Assert-True -Condition ($cliExitEn -in @(0, 2)) -Name "CLI -CheckOnly -Lang en exits with 0 or 2 (got $cliExitEn)"
$cliTextEn = ($cliOutEn | Out-String)
Assert-True -Condition (-not ($cliTextEn -match $cjkRegex)) -Name "CLI -CheckOnly -Lang en output contains no CJK characters"

$null = & $psExe -Sta -NoProfile -ExecutionPolicy Bypass -File $mainScript -CheckOnly -Lang invalid_lang 2>&1
$cliInvalidExit = $LASTEXITCODE
Assert-True -Condition ($cliInvalidExit -eq 1) -Name "CLI invalid -Lang returns exit code 1 (got $cliInvalidExit)"

$batProc = Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"`"$batPath`" -CheckOnly -SkipXboxCheck -NoPause -Lang zh-TW`"" -Wait -PassThru -WindowStyle Hidden
Assert-True -Condition ($batProc.ExitCode -in @(0, 2)) -Name "Launch.bat -CheckOnly -NoPause exits cleanly (code $($batProc.ExitCode))"

$guiProc = Start-Process -FilePath $psExe -ArgumentList "-Sta -NoProfile -ExecutionPolicy Bypass -File `"$mainScript`" -AutoCloseGuiSeconds 1 -KeepConsole -Lang zh-TW" -Wait -PassThru -WindowStyle Hidden
Assert-True -Condition ($guiProc.ExitCode -in @(0, 2)) -Name "GUI -AutoCloseGuiSeconds 1 smoke test completes cleanly (code $($guiProc.ExitCode))"

Write-Host ""
Write-Host "=== Test Summary: $($script:PassedCount) Passed, $($script:FailedCount) Failed ===" -ForegroundColor Cyan

if ($script:FailedCount -gt 0) {
    exit 1
}
exit 0

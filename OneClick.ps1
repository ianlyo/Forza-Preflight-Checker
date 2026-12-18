#requires -Version 5.1
<#
    Forza Preflight Checker - one-click bootstrapper

    Usage:
      irm https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1 | iex

    The bootstrapper downloads the repository to the current user's local
    application data directory, then runs the real entry point locally so that
    its relative modules and XAML files are available.
#>

[CmdletBinding()]
param(
    [switch]$CheckOnly,
    [switch]$NoAutoLaunch,
    [switch]$KeepConsole,
    [switch]$SkipXboxCheck,
    [switch]$NoPause,
    [ValidateSet("Auto", "zh-TW", "en")]
    [string]$Lang = "Auto",
    [ValidateSet("Auto", "Steam", "Xbox", "Custom")]
    [string]$Platform = "",
    [string]$CustomLaunchPath = "",
    [int]$AutoCloseGuiSeconds = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repository = "ianlyo/Forza-Preflight-Checker"
$branch = "main"
$archiveUrl = "https://github.com/$repository/archive/refs/heads/$branch.zip"
$installRoot = Join-Path $env:LOCALAPPDATA "Forza-Preflight-Checker"
$downloadRoot = Join-Path $env:TEMP ("Forza-Preflight-Checker-{0}" -f ([guid]::NewGuid().ToString("N")))
$archivePath = Join-Path $downloadRoot "source.zip"
$extractRoot = Join-Path $downloadRoot "extract"

function Write-BootstrapMessage {
    param([string]$Message)
    Write-Host "[Forza Preflight Checker] $Message"
}

function Remove-TemporaryDownload {
    if ($downloadRoot -and (Test-Path -LiteralPath $downloadRoot)) {
        Remove-Item -LiteralPath $downloadRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

try {
    if (-not $env:LOCALAPPDATA) {
        throw "LOCALAPPDATA is not available."
    }

    # Windows PowerShell 5.1 may otherwise negotiate an obsolete TLS version.
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12
    } catch {
        # The request below will report a useful error if TLS 1.2 is unavailable.
    }

    New-Item -ItemType Directory -Path $downloadRoot -Force | Out-Null
    New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null

    Write-BootstrapMessage "Downloading the latest version..."
    Invoke-WebRequest -Uri $archiveUrl -OutFile $archivePath -UseBasicParsing

    if (-not (Test-Path -LiteralPath $archivePath) -or
        (Get-Item -LiteralPath $archivePath).Length -lt 1024) {
        throw "The downloaded archive is missing or invalid."
    }

    Expand-Archive -LiteralPath $archivePath -DestinationPath $extractRoot -Force
    $sourceRoot = Get-ChildItem -LiteralPath $extractRoot -Directory | Select-Object -First 1
    if (-not $sourceRoot) {
        throw "The downloaded archive has an unexpected layout."
    }

    New-Item -ItemType Directory -Path $installRoot -Force | Out-Null

    # Keep user-created logs and settings between updates.
    $preservedNames = @("Logs", "user-settings.json")
    Get-ChildItem -LiteralPath $sourceRoot.FullName -Force |
        Where-Object { $preservedNames -notcontains $_.Name } |
        Copy-Item -Destination $installRoot -Recurse -Force

    $entryPoint = Join-Path $installRoot "Check-Before-Forza.ps1"
    if (-not (Test-Path -LiteralPath $entryPoint)) {
        throw "The downloaded project does not contain Check-Before-Forza.ps1."
    }

    $windowsPowerShell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    if (-not (Test-Path -LiteralPath $windowsPowerShell)) {
        $windowsPowerShell = "powershell.exe"
    }

    $forwardedArguments = @()
    if ($CheckOnly) { $forwardedArguments += "-CheckOnly" }
    if ($NoAutoLaunch) { $forwardedArguments += "-NoAutoLaunch" }
    if ($KeepConsole) { $forwardedArguments += "-KeepConsole" }
    if ($SkipXboxCheck) { $forwardedArguments += "-SkipXboxCheck" }
    if ($NoPause) { $forwardedArguments += "-NoPause" }
    if ($Lang -ne "Auto") { $forwardedArguments += @("-Lang", $Lang) }
    if ($Platform) { $forwardedArguments += @("-Platform", $Platform) }
    if ($CustomLaunchPath) { $forwardedArguments += @("-CustomLaunchPath", $CustomLaunchPath) }
    if ($AutoCloseGuiSeconds -gt 0) {
        $forwardedArguments += @("-AutoCloseGuiSeconds", $AutoCloseGuiSeconds)
    }

    Write-BootstrapMessage "Starting the local copy..."
    & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -STA `
        -File $entryPoint @forwardedArguments
    $exitCode = $LASTEXITCODE
    if ($null -eq $exitCode) { $exitCode = 0 }
    return $exitCode
} catch {
    Write-Error "Unable to start Forza Preflight Checker: $($_.Exception.Message)"
    return 1
} finally {
    Remove-TemporaryDownload
}

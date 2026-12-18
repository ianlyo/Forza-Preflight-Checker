#requires -Version 5.1
<#
    Forza Preflight Checker - one-click bootstrapper

    Usage:
      $bootstrapperPath = Join-Path $env:TEMP 'OneClick.ps1'
      Invoke-WebRequest -UseBasicParsing `
        'https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1' `
        -OutFile $bootstrapperPath
      powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrapperPath

    The bootstrapper fetches the latest published stable GitHub Release, copies
    it to the current user's local application data directory, then runs the
    release entry point locally so its relative modules and XAML files are available.
#>

& {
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
$installRoot = $null
$downloadRoot = $null
$archivePath = $null
$extractRoot = $null

function Write-BootstrapMessage {
    param([string]$Message)
    Write-Host "[Forza Preflight Checker] $Message"
}

function Get-LatestReleasePackage {
    param([Parameter(Mandatory = $true)][string]$Repository)

    $apiUrl = "https://api.github.com/repos/$Repository/releases/latest"
    $headers = @{
        Accept = "application/vnd.github+json"
        "User-Agent" = "Forza-Preflight-Checker"
        "X-GitHub-Api-Version" = "2022-11-28"
    }
    $release = Invoke-RestMethod -Uri $apiUrl -Headers $headers -UseBasicParsing -ErrorAction Stop
    if (-not $release -or $release.draft -or $release.prerelease -or
        [string]::IsNullOrWhiteSpace([string]$release.tag_name) -or
        [string]::IsNullOrWhiteSpace([string]$release.zipball_url)) {
        throw "No published stable GitHub Release was found for $Repository."
    }

    $archiveUri = $null
    try { $archiveUri = [System.Uri]$release.zipball_url } catch {}
    $expectedPath = "/repos/$Repository/zipball/"
    if (-not $archiveUri -or $archiveUri.Scheme -ne "https" -or
        $archiveUri.Host -ne "api.github.com" -or
        -not $archiveUri.AbsolutePath.StartsWith($expectedPath, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "The latest GitHub Release returned an unexpected source archive URL."
    }

    return [PSCustomObject]@{
        TagName    = [string]$release.tag_name
        ArchiveUrl = $archiveUri.AbsoluteUri
    }
}

function Remove-TemporaryDownload {
    if ($downloadRoot -and (Test-Path -LiteralPath $downloadRoot)) {
        try {
            Remove-Item -LiteralPath $downloadRoot -Recurse -Force -ErrorAction Stop
        } catch {
            Write-BootstrapMessage "Could not remove temporary download '$downloadRoot': $($_.Exception.Message)"
        }
    }
}

function Remove-StaleBootstrapDownloads {
    param([Parameter(Mandatory = $true)][string]$TempRoot)

    if (-not (Test-Path -LiteralPath $TempRoot -PathType Container)) { return }
    $cutoff = (Get-Date).AddDays(-2)
    foreach ($directory in @(Get-ChildItem -LiteralPath $TempRoot -Directory -Force -ErrorAction SilentlyContinue)) {
        $ownershipMarker = Join-Path $directory.FullName '.forza-preflight-temp'
        if ($directory.Name -notmatch '^Forza-Preflight-Checker-[0-9a-f]{32}$' -or
            $directory.FullName -eq $downloadRoot -or $directory.LastWriteTime -ge $cutoff -or
            -not (Test-Path -LiteralPath $ownershipMarker -PathType Leaf)) {
            continue
        }
        try {
            Remove-Item -LiteralPath $directory.FullName -Recurse -Force -ErrorAction Stop
            Write-BootstrapMessage "Removed stale download temporary files."
        } catch {
            Write-BootstrapMessage "Could not remove stale temporary folder '$($directory.FullName)'."
        }
    }
}

function ConvertTo-SafeInstallRelativePath {
    param([Parameter(Mandatory = $true)][string]$Path)

    $normalized = $Path.Replace('/', '\')
    if ([System.IO.Path]::IsPathRooted($normalized) -or
        $normalized -match '(^|\\)\.\.(\\|$)' -or
        $normalized -match '^[a-zA-Z]:') {
        return $null
    }
    return $normalized.TrimStart('\')
}

function Read-InstallManifest {
    param([Parameter(Mandatory = $true)][string]$InstallRoot)

    $manifestPath = Join-Path $InstallRoot '.forza-preflight-manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { return @() }
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($manifest.Version -ne 1 -or $null -eq $manifest.Files) { return @() }
        return @($manifest.Files | ForEach-Object { ConvertTo-SafeInstallRelativePath -Path ([string]$_) } | Where-Object { $_ })
    } catch {
        Write-BootstrapMessage "Existing install manifest is invalid; preserving untracked files."
        return @()
    }
}

function Get-SourceFilesToInstall {
    param([Parameter(Mandatory = $true)][string]$SourceRoot)

    $files = @()
    foreach ($file in @(Get-ChildItem -LiteralPath $SourceRoot -File -Recurse -Force -ErrorAction Stop)) {
        $relative = $file.FullName.Substring($SourceRoot.TrimEnd('\').Length).TrimStart('\')
        $relative = ConvertTo-SafeInstallRelativePath -Path $relative
        if (-not $relative -or $relative -eq 'user-settings.json' -or $relative -match '^Logs\\') { continue }
        $files += $relative
    }
    return $files
}

function Remove-ObsoleteManagedFiles {
    param(
        [Parameter(Mandatory = $true)][string]$InstallRoot,
        [string[]]$PreviousFiles = @(),
        [string[]]$CurrentFiles = @()
    )

    $root = [System.IO.Path]::GetFullPath($InstallRoot).TrimEnd('\')
    $rootPrefix = $root + '\'
    $current = @{}
    foreach ($path in $CurrentFiles) { $current[$path.ToLowerInvariant()] = $true }

    foreach ($relative in $PreviousFiles) {
        $safeRelative = ConvertTo-SafeInstallRelativePath -Path $relative
        if (-not $safeRelative -or $current.ContainsKey($safeRelative.ToLowerInvariant())) { continue }
        $target = [System.IO.Path]::GetFullPath((Join-Path $root $safeRelative))
        if (-not $target.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) { continue }

        $parent = Split-Path -Parent $target
        $unsafeParent = $false
        while ($parent -and $parent.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $parentItem = Get-Item -LiteralPath $parent -Force -ErrorAction SilentlyContinue
            if ($parentItem -and ($parentItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                $unsafeParent = $true
                break
            }
            $parent = Split-Path -Parent $parent
        }
        if ($unsafeParent) { continue }

        if (Test-Path -LiteralPath $target -PathType Leaf) {
            try { Remove-Item -LiteralPath $target -Force -ErrorAction Stop } catch {
                Write-BootstrapMessage "Could not remove obsolete managed file '$safeRelative'."
                continue
            }
        }

        $parent = Split-Path -Parent $target
        while ($parent -and $parent.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            if ((Split-Path -Leaf $parent) -eq 'Logs') { break }
            $children = @(Get-ChildItem -LiteralPath $parent -Force -ErrorAction SilentlyContinue)
            if ($children.Count -gt 0) { break }
            try { Remove-Item -LiteralPath $parent -Force -ErrorAction Stop } catch { break }
            $parent = Split-Path -Parent $parent
        }
    }
}

function Write-InstallManifest {
    param(
        [Parameter(Mandatory = $true)][string]$InstallRoot,
        [string[]]$Files = @()
    )

    $manifestPath = Join-Path $InstallRoot '.forza-preflight-manifest.json'
    $temporaryPath = "$manifestPath.tmp"
    $manifest = [PSCustomObject]@{ Version = 1; Files = @($Files | Sort-Object -Unique) }
    $json = ConvertTo-Json -InputObject $manifest -Depth 3
    [System.IO.File]::WriteAllText($temporaryPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temporaryPath -Destination $manifestPath -Force
}

try {
    if (-not $env:LOCALAPPDATA) {
        throw "LOCALAPPDATA is not available."
    }

    $tempRoot = [System.IO.Path]::GetTempPath()
    $installRoot = Join-Path $env:LOCALAPPDATA "Forza-Preflight-Checker"
    $downloadRoot = Join-Path $tempRoot ("Forza-Preflight-Checker-{0}" -f ([guid]::NewGuid().ToString("N")))
    $archivePath = Join-Path $downloadRoot "source.zip"
    $extractRoot = Join-Path $downloadRoot "extract"
    Remove-StaleBootstrapDownloads -TempRoot $tempRoot

    # Windows PowerShell 5.1 may otherwise negotiate an obsolete TLS version.
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12
    } catch {
        # The request below will report a useful error if TLS 1.2 is unavailable.
    }

    $latestRelease = Get-LatestReleasePackage -Repository $repository
    $archiveUrl = $latestRelease.ArchiveUrl

    New-Item -ItemType Directory -Path $downloadRoot -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $downloadRoot '.forza-preflight-temp') -Force | Out-Null
    New-Item -ItemType Directory -Path $extractRoot -Force | Out-Null

    Write-BootstrapMessage "Downloading release $($latestRelease.TagName)..."
    Invoke-WebRequest -Uri $archiveUrl -OutFile $archivePath -UseBasicParsing -ErrorAction Stop

    if (-not (Test-Path -LiteralPath $archivePath) -or
        (Get-Item -LiteralPath $archivePath).Length -lt 1024) {
        throw "The downloaded archive is missing or invalid."
    }

    Expand-Archive -LiteralPath $archivePath -DestinationPath $extractRoot -Force
    $sourceRoot = Get-ChildItem -LiteralPath $extractRoot -Directory | Select-Object -First 1
    if (-not $sourceRoot -or -not (Test-Path -LiteralPath (Join-Path $sourceRoot.FullName "Check-Before-Forza.ps1") -PathType Leaf)) {
        throw "The downloaded archive has an unexpected layout or is missing the entry point."
    }

    New-Item -ItemType Directory -Path $installRoot -Force | Out-Null

    # The manifest lets updates prune only files previously installed by this
    # bootstrapper. Logs, settings, and unrelated user files are never managed.
    $previousFiles = @(Read-InstallManifest -InstallRoot $installRoot)
    $sourceFiles = @(Get-SourceFilesToInstall -SourceRoot $sourceRoot.FullName)
    foreach ($relative in $sourceFiles) {
        $sourceFile = Join-Path $sourceRoot.FullName $relative
        $destination = Join-Path $installRoot $relative
        $destinationDirectory = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $destinationDirectory -PathType Container)) {
            New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null
        }
        Copy-Item -LiteralPath $sourceFile -Destination $destination -Force -ErrorAction Stop
    }
    Remove-ObsoleteManagedFiles -InstallRoot $installRoot -PreviousFiles $previousFiles -CurrentFiles $sourceFiles
    Write-InstallManifest -InstallRoot $installRoot -Files $sourceFiles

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
} @args

# ==============================================================================
# Local User Settings Persistence (user-settings.json)
# ==============================================================================

$script:SettingsPath = $null

function Initialize-SettingsPath {
    <#
    .SYNOPSIS
        Sets the target path for user-settings.json under the application root.
    #>
    param([Parameter(Mandatory = $true)][string]$RootPath)
    $script:SettingsPath = Join-Path $RootPath "user-settings.json"
}

function Read-UserSettings {
    <#
    .SYNOPSIS
        Reads saved user platform and Xbox preferences, returning safe defaults if missing or invalid.
    #>
    $defaults = [PSCustomObject]@{
        Platform         = "Auto"
        CustomLaunchPath = ""
        SkipXboxCheck    = $false
    }
    if (-not $script:SettingsPath -or -not (Test-Path -LiteralPath $script:SettingsPath)) {
        return $defaults
    }
    try {
        $raw = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding UTF8 -ErrorAction Stop
        if (-not $raw) { return $defaults }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($parsed.Platform -in @("Auto", "Steam", "Xbox", "Custom")) {
            $defaults.Platform = [string]$parsed.Platform
        }
        if ($parsed.CustomLaunchPath) {
            $defaults.CustomLaunchPath = [string]$parsed.CustomLaunchPath
        }
        if ($null -ne $parsed.SkipXboxCheck) {
            $defaults.SkipXboxCheck = [bool]$parsed.SkipXboxCheck
        }
    } catch {}
    return $defaults
}

function Save-UserSettings {
    <#
    .SYNOPSIS
        Persists user preferences as UTF-8 (no BOM) JSON.
    #>
    param(
        [string]$SelectedPlatform,
        [string]$SelectedCustomPath,
        [bool]$SelectedSkipXbox
    )
    if (-not $script:SettingsPath) { return }
    try {
        $obj = [ordered]@{
            Platform         = $SelectedPlatform
            CustomLaunchPath = $SelectedCustomPath
            SkipXboxCheck    = $SelectedSkipXbox
        }
        $json = $obj | ConvertTo-Json -Depth 3
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($script:SettingsPath, $json, $utf8NoBom)
    } catch {}
}

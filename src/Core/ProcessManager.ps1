# ==============================================================================
# Process Lineage, Termination & OS Utility Actions
# ==============================================================================

function Get-SelfProcessLineage {
    <#
    .SYNOPSIS
        Returns current PID and up to 3 ancestor parent PIDs so the launcher and
        host PowerShell process are excluded from self-detection.
    #>
    $pids = New-Object System.Collections.Generic.List[int]
    [void]$pids.Add([int]$PID)
    try {
        $probePid = [int]$PID
        for ($depth = 0; $depth -lt 3; $depth++) {
            $procInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $probePid" -ErrorAction SilentlyContinue
            if ($procInfo -and $procInfo.ParentProcessId -and ([int]$procInfo.ParentProcessId -gt 0)) {
                $parentId = [int]$procInfo.ParentProcessId
                if (-not $pids.Contains($parentId)) {
                    [void]$pids.Add($parentId)
                }
                $probePid = $parentId
            } else {
                break
            }
        }
    } catch {}
    return $pids.ToArray()
}

function Close-TargetProcess {
    <#
    .SYNOPSIS
        Attempts graceful main-window close before forcing process termination.
    #>
    param([int]$TargetPid)
    if ($TargetPid -le 0) { return $false }

    $proc = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if (-not $proc) { return $true }

    # A graceful close is best-effort. Even if querying the window or waiting
    # for it fails, always continue to the administrator-authorized force close.
    try {
        if ($proc.MainWindowHandle -ne [IntPtr]::Zero) {
            [void]$proc.CloseMainWindow()
            if ($proc.WaitForExit(1500)) {
                return $true
            }
        }
    } catch {
        # Some protected or rapidly exiting processes reject window access.
    }

    try {
        Stop-Process -Id $TargetPid -Force -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Test-IsAdministrator {
    <#
    .SYNOPSIS
        Returns $true when the current process runs with an elevated administrator token.
    #>
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Restart-AsAdministrator {
    <#
    .SYNOPSIS
        Relaunches this tool elevated through a UAC prompt. Returns $true when the
        elevated instance was started (caller should then close the current window),
        or $false when the user declined UAC or the launch failed.
    #>
    param(
        [string]$ScriptPath,
        [int[]]$TargetPids = @()
    )

    if (-not $ScriptPath -or -not (Test-Path -LiteralPath $ScriptPath)) { return $false }
    try {
        $psExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
        if (-not (Test-Path -LiteralPath $psExe)) { $psExe = "powershell.exe" }
        $argList = "-Sta -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`""
        $validPids = @($TargetPids | Where-Object { [int]$_ -gt 0 } | Select-Object -Unique)
        if ($validPids.Count -gt 0) {
            $argList += " -CloseProcessIds " + ($validPids -join ",")
        }
        Start-Process -FilePath $psExe -ArgumentList $argList -Verb RunAs -WorkingDirectory (Split-Path -Parent $ScriptPath) -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Open-TargetFileLocation {
    <#
    .SYNOPSIS
        Opens Windows File Explorer with the target file selected when it exists on disk.
    #>
    param([string]$FilePath)

    if (-not $FilePath) { return $false }
    try {
        if (Test-Path -LiteralPath $FilePath -PathType Leaf) {
            Start-Process -FilePath "explorer.exe" -ArgumentList "/select,`"$FilePath`"" -ErrorAction Stop
            return $true
        }
        if (Test-Path -LiteralPath $FilePath -PathType Container) {
            Start-Process -FilePath "explorer.exe" -ArgumentList "`"$FilePath`"" -ErrorAction Stop
            return $true
        }
    } catch {}
    return $false
}

function Open-WindowsServicesManager {
    <#
    .SYNOPSIS
        Opens the Windows Services console (services.msc).
    #>
    try {
        Start-Process -FilePath "services.msc" -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

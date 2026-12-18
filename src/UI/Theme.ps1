# ==============================================================================
# WPF Dark Theme Helpers, XAML Loader & Win32 DWM Integration
# ==============================================================================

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

$script:BrushCache = @{}
$script:BrushConverter = [System.Windows.Media.BrushConverter]::new()

$script:IconGeometries = @{
    "ShieldCheck" = "M20,13 C20,18 16.5,20.5 12.34,21.95 C12.12,22.03 11.88,22.02 11.67,21.94 C7.5,20.5 4,18 4,13 V6 A1,1 0 0,1 5,5 C7,5 9.5,3.8 11.24,2.28 A1.17,1.17 0 0,1 12.76,2.28 C14.51,3.81 17,5 19,5 A1,1 0 0,1 20,6 Z M9,12 L11,14 L15,10"
    "Alert"       = "M10.3,3.86 L1.82,18 A2,2 0 0,0 3.53,21 H20.47 A2,2 0 0,0 22.18,18 L13.71,3.86 A2,2 0 0,0 10.3,3.86 Z M12,9 V13 M12,17 H12.01"
    "Lock"        = "M12,15 A1,1 0 1,0 12,17 A1,1 0 0,0 12,15 Z M5,10 H19 A2,2 0 0,1 21,12 V20 A2,2 0 0,1 19,22 H5 A2,2 0 0,1 3,20 V12 A2,2 0 0,1 5,10 Z M7,10 V7 A5,5 0 0,1 17,7 V10"
    "Scanning"    = "M21,12 A9,9 0 1,1 14.78,3.44"
    "Info"        = "M22,12 A10,10 0 1,1 2,12 A10,10 0 1,1 22,12 Z M12,16 V12 M12,8 H12.01"
    "Download"    = "M12,15 V3 M21,15 V19 A2,2 0 0,1 19,21 H5 A2,2 0 0,1 3,19 V15 M7,10 L12,15 L17,10"
    "Refresh"     = "M3,12 A9,9 0 0,1 18,5.64 L21,8 M21,3 V8 H16 M21,12 A9,9 0 0,1 6,18.36 L3,16 M3,21 V16 H8"
    "Play"        = "M5,5 A2,2 0 0,1 8.01,3.27 L20.01,10.27 A2,2 0 0,1 20.01,13.73 L8.01,20.73 A2,2 0 0,1 5,19 Z"
    "Close"       = "M18,6 L6,18 M6,6 L18,18"
    "Check"       = "M20,6 L9,17 L4,12"
    "ChevronDown" = "M6,9 L12,15 L18,9"
}

function Get-Brush {
    <#
    .SYNOPSIS
        Returns a cached SolidColorBrush for the given hex color string.
    #>
    param([Parameter(Mandatory = $true)][string]$Hex)
    if (-not $script:BrushCache.ContainsKey($Hex)) {
        $script:BrushCache[$Hex] = $script:BrushConverter.ConvertFromString($Hex)
    }
    return $script:BrushCache[$Hex]
}

function Set-IconGeometry {
    param(
        [Parameter(Mandatory = $true)]$PathElement,
        [Parameter(Mandatory = $true)][string]$IconKey
    )
    if ($script:IconGeometries.ContainsKey($IconKey)) {
        $PathElement.Data = [System.Windows.Media.Geometry]::Parse($script:IconGeometries[$IconKey])
    }
}

function Enable-DarkTitleBar {
    param([Parameter(Mandatory = $true)]$WpfWindow)
    $WpfWindow.Add_SourceInitialized({
        param($sender, $e)
        try {
            $helper = New-Object System.Windows.Interop.WindowInteropHelper($sender)
            $darkMode = 1
            [void][Win32GuiHelper]::DwmSetWindowAttribute($helper.Handle, 20, [ref]$darkMode, 4)
        } catch {}
    })
}

$script:TitleColorState = @{}

function ConvertTo-RgbArray {
    param([Parameter(Mandatory = $true)][string]$Hex)
    $h = $Hex.TrimStart('#')
    return @([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function Set-DwmTitleColors {
    param($WpfWindow, [int[]]$CaptionRgb, [int[]]$TextRgb)
    try {
        $handle = (New-Object System.Windows.Interop.WindowInteropHelper($WpfWindow)).EnsureHandle()
        $caption = ($CaptionRgb[2] -shl 16) -bor ($CaptionRgb[1] -shl 8) -bor $CaptionRgb[0]
        $text = ($TextRgb[2] -shl 16) -bor ($TextRgb[1] -shl 8) -bor $TextRgb[0]
        # 34 = DWMWA_BORDER_COLOR, 35 = DWMWA_CAPTION_COLOR, 36 = DWMWA_TEXT_COLOR (Windows 11 build 22000+; ignored elsewhere)
        [void][Win32GuiHelper]::DwmSetWindowAttribute($handle, 35, [ref]$caption, 4)
        [void][Win32GuiHelper]::DwmSetWindowAttribute($handle, 34, [ref]$caption, 4)
        [void][Win32GuiHelper]::DwmSetWindowAttribute($handle, 36, [ref]$text, 4)
    } catch {}
}

function Set-TitleBarColor {
    <#
    .SYNOPSIS
        Colors the native Windows 11 title bar (caption, border and text) and optionally fades to the new color.
    #>
    param(
        [Parameter(Mandatory = $true)]$WpfWindow,
        [Parameter(Mandatory = $true)][string]$CaptionHex,
        [string]$TextHex = "#E4E4E7",
        [switch]$Animate
    )

    $key = $WpfWindow.GetHashCode()
    $target = ConvertTo-RgbArray -Hex $CaptionHex
    $textRgb = ConvertTo-RgbArray -Hex $TextHex
    if (-not $script:TitleColorState.ContainsKey($key)) {
        $script:TitleColorState[$key] = @{ Current = @(17, 18, 23); Timer = $null }
    }
    $state = $script:TitleColorState[$key]
    if ($state.Timer) { try { $state.Timer.Stop() } catch {} ; $state.Timer = $null }

    if (-not $Animate) {
        $state.Current = $target
        Set-DwmTitleColors -WpfWindow $WpfWindow -CaptionRgb $target -TextRgb $textRgb
        return
    }

    $from = @($state.Current)
    $anim = @{ Step = 0 }
    $steps = 10
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(30)
    $timer.Add_Tick({
        param($sender, $e)
        $anim.Step++
        $ratio = [Math]::Min(1.0, $anim.Step / $steps)
        $mix = @(0, 1, 2 | ForEach-Object { [int][Math]::Round($from[$_] + ($target[$_] - $from[$_]) * $ratio) })
        $state.Current = $mix
        Set-DwmTitleColors -WpfWindow $WpfWindow -CaptionRgb $mix -TextRgb $textRgb
        if ($anim.Step -ge $steps) { $sender.Stop(); $state.Timer = $null }
    }.GetNewClosure())
    $state.Timer = $timer
    $timer.Start()
}

function Get-TitleToneColor {
    param([ValidateSet("Scanning", "Clean", "XboxWarn", "Blocked", "Critical", "Info", "Warn", "Error", "Confirm")][string]$Tone)
    switch ($Tone) {
        "Scanning" { "#1C2330" }
        "Info"     { "#1C2330" }
        "Clean"    { "#1B2A22" }
        "Confirm"  { "#1B2A22" }
        "XboxWarn" { "#2E2619" }
        "Warn"     { "#2E2619" }
        "Blocked"  { "#2E1C1E" }
        "Error"    { "#2E1C1E" }
        "Critical" { "#2E1C1E" }
    }
}
function Import-WpfWindowXaml {
    <#
    .SYNOPSIS
        Loads a Window XAML file from src/UI/Xaml, merges SharedResources.xaml inline,
        and parses it into a WPF Window instance.
    #>
    param([Parameter(Mandatory = $true)][string]$XamlFileName)

    $xamlDir = Join-Path $PSScriptRoot "Xaml"
    $sharedPath = Join-Path $xamlDir "SharedResources.xaml"
    $windowPath = Join-Path $xamlDir $XamlFileName

    if (-not (Test-Path -LiteralPath $sharedPath)) {
        throw "Missing shared XAML resource file: $sharedPath"
    }
    if (-not (Test-Path -LiteralPath $windowPath)) {
        throw "Missing window XAML file: $windowPath"
    }

    $sharedRaw = [System.IO.File]::ReadAllText($sharedPath, [System.Text.Encoding]::UTF8)
    $sharedInner = [regex]::Replace($sharedRaw, '^\s*<ResourceDictionary[^>]*>', '')
    $sharedInner = [regex]::Replace($sharedInner, '</ResourceDictionary>\s*$', '')

    $windowRaw = [System.IO.File]::ReadAllText($windowPath, [System.Text.Encoding]::UTF8)
    $mergedXaml = $windowRaw.Replace("<!-- SHARED_RESOURCES -->", $sharedInner)

    return [System.Windows.Markup.XamlReader]::Parse($mergedXaml)
}

function Register-ListViewColumnAutoStretch {
    <#
    .SYNOPSIS
        Automatically stretches a target GridViewColumn to fill remaining ListView width on resize.
    #>
    param(
        [Parameter(Mandatory = $true)]$ListView,
        [int]$StretchColumnIndex = 3,
        [double]$MinWidth = 220
    )

    $resizeColumns = {
        param($lv, $targetIdx, $minW)
        if (-not $lv -or -not $lv.View -or $lv.ActualWidth -le 0) { return }
        $cols = $lv.View.Columns
        if ($targetIdx -lt 0 -or $targetIdx -ge $cols.Count) { return }

        $otherWidth = 0.0
        for ($i = 0; $i -lt $cols.Count; $i++) {
            if ($i -ne $targetIdx) {
                $otherWidth += $cols[$i].ActualWidth
            }
        }
        $available = $lv.ActualWidth - $otherWidth - 28.0
        $cols[$targetIdx].Width = [Math]::Max($minW, $available)
    }

    $ListView.Add_Loaded({
        param($sender, $e)
        & $resizeColumns $sender $StretchColumnIndex $MinWidth
    }.GetNewClosure())

    $ListView.Add_SizeChanged({
        param($sender, $e)
        & $resizeColumns $sender $StretchColumnIndex $MinWidth
    }.GetNewClosure())
}

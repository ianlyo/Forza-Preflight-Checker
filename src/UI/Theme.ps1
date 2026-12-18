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
    "ShieldCheck" = "M12,1L3,5V11C3,16.55 6.84,21.74 12,23C17.16,21.74 21,16.55 21,11V5L12,1M10,17L6,13L7.41,11.59L10,14.17L16.59,7.58L18,9L10,17Z"
    "Alert"       = "M13,14H11V10H13M13,18H11V16H13M1,21H23L12,2L1,21Z"
    "Lock"        = "M12,17A2,2 0 0,0 14,15C14,13.89 13.1,13 12,13A2,2 0 0,0 10,15A2,2 0 0,0 12,17M18,8A2,2 0 0,1 20,10V20A2,2 0 0,1 18,22H6A2,2 0 0,1 4,20V10C4,8.89 4.9,8 6,8H7V6A5,5 0 0,1 12,1A5,5 0 0,1 17,6V8H18M12,3A3,3 0 0,0 9,6V8H15V6A3,3 0 0,0 12,3Z"
    "Scanning"    = "M12,2A10,10 0 1,0 22,12H20A8,8 0 1,1 12,4V2Z"
    "Info"        = "M11,9H13V7H11M12,20C7.59,20 4,16.41 4,12C4,7.59 7.59,4 12,4C16.41,4 20,7.59 20,12C20,16.41 16.41,20 12,20M12,2A10,10 0 0,0 2,12A10,10 0 0,0 12,22A10,10 0 0,0 22,12A10,10 0 0,0 12,2M11,17H13V11H11V17Z"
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

function Set-PathGeometry {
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
        [string]$TextHex = "#F9FAFB",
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
        "Scanning" { "#1E3A5F" }
        "Info"     { "#1E3A5F" }
        "Clean"    { "#14532D" }
        "Confirm"  { "#14532D" }
        "XboxWarn" { "#78350F" }
        "Warn"     { "#78350F" }
        "Blocked"  { "#7F1D1D" }
        "Error"    { "#7F1D1D" }
        "Critical" { "#581C87" }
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

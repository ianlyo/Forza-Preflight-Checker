# ==============================================================================
# Application Configuration & Detection Rules
# ==============================================================================

$script:AppConfig = $null

function Get-PreflightAppConfig {
    <#
    .SYNOPSIS
        Returns the immutable configuration object containing platform IDs,
        official repair URLs, 5-stage detection rules, and Xbox component specs.
    #>
    if ($null -ne $script:AppConfig) {
        return $script:AppConfig
    }

    $steamAppId = "2483190"

    $script:AppConfig = [PSCustomObject]@{
        SteamAppId             = $steamAppId
        Fh6SteamUri            = "steam://rungameid/$steamAppId"
        GamingRepairToolUrl    = "https://aka.ms/GamingRepairTool"
        LogRetentionDays       = 14
        ErrorLogMaxBytes       = 1048576
        GamingRepairSupportUrl = "https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool"

        # 1. Blocked tools, trainers, debuggers, mod managers, and automation scripts (22)
        BlockedProcessKeywords = @(
            "cheatengine", "cheat engine", "wemod", "cptntrainer",
            "trainer", "injector", "modmenu", "fling", "plitch", "aurora",
            "x64dbg", "x32dbg", "processhacker", "systeminformer",
            "reclass", "artmoney", "frostymodmanager", "openiv",
            "savegarage", "rampage", "vgamepad", "autohotkey"
        )

        # 2. Mod-host game executables (without .exe extension) (7)
        ModHostGameNames = @(
            "gta5", "gta6", "playgtav", "rdr2", "reddeadredemption2",
            "needforspeedunbound", "needforspeedheat"
        )

        # 3. Blocked loaded module filename keywords (6)
        BlockedModuleKeywords = @(
            "kerosene", "menyoo", "vicehook", "scripthook", "cptntrainer", "rampage"
        )

        # 4. Blocked running Windows service keywords (6)
        BlockedServiceKeywords = @(
            "wemod", "cheat", "trainer", "plitch", "aurora", "dbk"
        )

        # 5. Kernel driver remnant keywords (require full Windows reboot) (4)
        BlockedDriverKeywords = @(
            "dbk64", "dbk32", "cedriver", "cheatengine"
        )

        # Stage 5: Xbox Windows services (5)
        XboxServiceSpecs = @(
            @{ Name = "GamingServices";    RequireRunning = $true;  ZhDesc = "Xbox 遊戲服務核心";       EnDesc = "Gaming Services Core" },
            @{ Name = "GamingServicesNet"; RequireRunning = $false; ZhDesc = "遊戲服務網路支援";       EnDesc = "Gaming Services Network" },
            @{ Name = "XblAuthManager";    RequireRunning = $false; ZhDesc = "Xbox Live 驗證管理員";   EnDesc = "Xbox Live Auth Manager" },
            @{ Name = "XblGameSave";       RequireRunning = $false; ZhDesc = "Xbox Live 雲端遊戲存檔"; EnDesc = "Xbox Live Game Save" },
            @{ Name = "XboxNetApiSvc";     RequireRunning = $false; ZhDesc = "Xbox Live 網路服務";     EnDesc = "Xbox Live Networking Service" }
        )

        # Stage 5: Xbox / Gaming Services Appx packages (5)
        XboxPackageSpecs = @(
            @{ Name = "Microsoft.GamingServices";       Essential = $true;  ZhDesc = "遊戲服務核心套件";    EnDesc = "Gaming Services Runtime" },
            @{ Name = "Microsoft.XboxIdentityProvider"; Essential = $true;  ZhDesc = "Xbox 身分識別提供者"; EnDesc = "Xbox Identity Provider" },
            @{ Name = "Microsoft.Xbox.TCUI";            Essential = $true;  ZhDesc = "Xbox Live 遊戲內介面"; EnDesc = "Xbox Live In-Game UI" },
            @{ Name = "Microsoft.GamingApp";            Essential = $false; ZhDesc = "Xbox 應用程式";       EnDesc = "Xbox PC App" },
            @{ Name = "Microsoft.XboxGamingOverlay";    Essential = $false; ZhDesc = "Xbox Game Bar";       EnDesc = "Xbox Game Bar" }
        )
    }

    return $script:AppConfig
}

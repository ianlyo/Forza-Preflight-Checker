# Forza 啟動前檢查工具

[English](README.md) | 繁體中文

**完整指南：** [English](docs/guides/README_en.md) · [繁體中文](docs/guides/README_zh-TW.md)

![Windows 10/11](https://img.shields.io/badge/Windows-10%20%2F%2011%2064--bit-0078D6?logo=windows&logoColor=white)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![MIT](https://img.shields.io/badge/License-MIT-green)

Forza Horizon 6 啟動前檢查工具，可掃描常見的模組、修改器、除錯器、驅動程式與 Xbox Gaming Services 問題。

> 非官方社群工具，與 Microsoft 或 Xbox 無關，亦未獲其背書。

## 快速開始

1. 前往[最新正式 Release](https://github.com/ianlyo/Forza-Preflight-Checker/releases/latest)，下載 **Source code (zip)** 並解壓縮。
2. 雙擊 `Launch.bat`。
3. 檢視掃描結果；只有在您確認後才會啟動遊戲。

**需求：** Windows 10／11（64 位元）、Windows PowerShell 5.1、Windows 內建 WPF。

## 發布 Release

維護者在 `main` 分支進入 **Actions → Create date-based release → Run workflow**。Action 會以 UTC 日期搭配台北時間（UTC+8）建立 `vYYYY.MM.DD-HHmmss+0800` 版本，並自動產生 Release notes，例如 `v2026.12.19-213045+0800`。

## 檢查項目

五階段掃描：執行中的驅動程式、程序、已載入模組、背景服務，以及 Xbox／Gaming Services。另支援 Steam、Xbox／Microsoft Store 與自訂 `.exe`、`.lnk`、`.url` 啟動目標。

掃描採啟發式比對，可能將正常軟體誤判為風險。它只檢查部分目前執行中的系統項目，**不會驗證 Forza 遊戲檔案，也不能取代 Forza 官方反作弊**。顯示未發現阻擋項目，只代表本工具設定的特徵未命中，**不保證找出或排除所有外掛及違規工具**；請先確認結果再採取處置。

**玩家個案回報（非官方確認）：**有玩家回報，先前玩其他單人遊戲時使用 `FateInjector.exe`，忘記關閉後啟動 FH6，接著收到反作弊警告。截圖可確認收到一則日期為 2026-12-04 的 Forza 官方警告，但通知未說明原因，因此不能單憑截圖證明是該程序觸發。本工具的程序關鍵字包含 `injector`，因此若名為 `FateInjector.exe` 的程序仍在執行，通常會被列為待確認項目。啟動 FH6 前，請完全結束其他遊戲使用的修改或注入工具，包括仍在背景或系統匣執行的程序。

![Forza 官方警告（2026-12-04）；通知未列明觸發原因](docs/screenshots/forza-warning-id-mosaic.png)

## 操作畫面

![掃描進行中](docs/screenshots/01-scan-in-progress.png)

![偵測到阻擋項目](docs/screenshots/03-blocking-risk.png)

## 安全與隱私

- 掃描在本機執行；不收集遙測或帳戶資料。
- 啟動時不要求系統管理員權限。
- 關閉程序、啟動遊戲與下載 Microsoft 修復工具前都需要使用者確認。
- 修復工具執行前會驗證 Microsoft Authenticode 數位簽章。
- 記錄檔與 `user-settings.json` 留在本機。更新時會保留這些資料，只清理啟動器清單中已管理且過期的程式檔。

## 更多資訊

<details>
<summary>一鍵啟動</summary>

```powershell
$bootstrapperPath = Join-Path $env:TEMP 'OneClick.ps1'
Invoke-WebRequest -UseBasicParsing `
  'https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1' `
  -OutFile $bootstrapperPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrapperPath
```

bootstrapper 腳本本身從 `main` 取得；它會再下載並執行最新已發布的正式 Release，安裝於 `%LOCALAPPDATA%\Forza-Preflight-Checker`。請先檢查腳本；以上指令會下載並執行網路上的程式碼。`-ExecutionPolicy Bypass` 僅套用於新啟動的 PowerShell 程序，不會修改已儲存的執行原則。正常結束時會刪除下載暫存；若下載中斷，超過兩天的暫存會在下次啟動時清理。使用前必須已有正式 Release。

</details>

<details>
<summary>命令列參數</summary>

`Launch.bat` 會將參數轉傳給 `Check-Before-Forza.ps1`。

| 參數 | 用途 |
|---|---|
| `-CheckOnly` | 僅掃描，不開啟介面或啟動遊戲。 |
| `-SkipXboxCheck` | 略過 Xbox／Gaming Services 檢查。 |
| `-Platform Auto\|Steam\|Xbox\|Custom` | 選擇啟動平台。 |
| `-CustomLaunchPath <path>` | 指定自訂執行檔或捷徑。 |
| `-Lang Auto\|zh-TW\|en` | 選擇介面語言。 |
| `-NoPause` | 關閉批次視窗結尾的暫停。 |
| `-KeepConsole` | 開啟介面時保留主控台。 |

`-CheckOnly` 結束代碼：`0` 未發現阻擋項目、`1` 執行錯誤、`2` 發現阻擋項目。

</details>

<details>
<summary>執行測試</summary>

請在 Windows PowerShell 5.1 執行：

```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-PreflightChecker.ps1
```

</details>

## 授權

原始程式碼採 [MIT](LICENSE) 授權；第三方素材授權見 [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md)。

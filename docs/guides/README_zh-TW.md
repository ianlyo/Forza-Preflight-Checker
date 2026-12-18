# Forza 啟動前環境與 Xbox 檢查工具

[英文版詳細指南](README_en.md) | 繁體中文 | [專案首頁](../../README_zh-TW.md)

![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011%20(64--bit)-0078D6?logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![UI](https://img.shields.io/badge/UI-WPF%20Dark%20Mode-18181B)

本專案為可獨立執行的 Windows 啟動前環境檢查工具，用於在啟動 **Forza Horizon 6** 前，以啟發式方式檢查部分執行中系統項目，並診斷 **Xbox 遊戲服務環境**。支援多種遊戲啟動平台（Steam、Xbox / Microsoft Store，以及其他平台的自訂遊戲執行檔或捷徑），並整合微軟官方修復工具連結（`https://aka.ms/GamingRepairTool`）。

---

## 1. 專案介紹

`Forza-Preflight-Checker` 採用模組化架構設計，提供雙擊即可執行的批次啟動器（`Launch.bat`）、具備非同步掃描與五階段即時進度的深色模式視窗介面、純命令列檢測模式（`-CheckOnly`）、每日執行與錯誤記錄（`Logs/`），以及完整的 Xbox Live 與遊戲服務健康度診斷功能。

本工具提供本機啟動前檢查，協助玩家發現可能影響遊戲啟動或連線的已知風險特徵，例如背景工具、執行中的驅動程式、已載入模組或 Xbox 服務異常。

**範圍與限制：**掃描僅比對程式設定的啟發式特徵，不會驗證 Forza 遊戲檔案，也不是 Forza 官方反作弊。顯示未發現阻擋項目，只代表本次掃描未命中已設定的特徵，不能保證系統沒有外掛或其他違規工具；正常軟體也可能被誤判。

**玩家個案回報（非官方確認）：**有玩家回報，先前玩其他單人遊戲時使用 `FateInjector.exe`，忘記關閉後啟動 FH6，接著收到反作弊警告。截圖可確認收到一則日期為 2026-12-04 的 Forza 官方警告，但通知未說明原因，因此不能單憑截圖證明是該程序觸發。本工具的程序關鍵字包含 `injector`，因此若名為 `FateInjector.exe` 的程序仍在執行，通常會被列為待確認項目。啟動 FH6 前，請完全結束其他遊戲使用的修改或注入工具，包括仍在背景或系統匣執行的程序。

![Forza 官方警告（2026-12-04）；通知未列明觸發原因](../screenshots/forza-warning-id-mosaic.png)

---

## 2. 功能特色

1. **五階段系統與 Xbox 環境掃描**：
   - **階段一 — 核心驅動殘留檢查**：掃描執行中的核心驅動（`Win32_SystemDriver`），偵測 `dbk64`、`dbk32`、`cedriver`、`cheatengine` 等必須重新開機才能卸載的驅動殘留。
   - **階段二 — 程序與模組宿主遊戲檢查**：掃描執行中程序（程序名稱、執行檔路徑、命令列與視窗標題），偵測修改器、除錯器與自動化工具（共 22 組關鍵字：`cheatengine`、`cheat engine`、`wemod`、`cptntrainer`、`trainer`、`injector`、`modmenu`、`fling`、`plitch`、`aurora`、`x64dbg`、`x32dbg`、`processhacker`、`systeminformer`、`reclass`、`artmoney`、`frostymodmanager`、`openiv`、`savegarage`、`rampage`、`vgamepad`、`autohotkey`），以及可能掛載外部模組的宿主遊戲（`gta5`、`gta6`、`playgtav`、`rdr2`、`reddeadredemption2`、`needforspeedunbound`、`needforspeedheat`）。
   - **階段三 — 已載入模組檢查**：檢查程序內部載入的 `.asi` 模組、非系統目錄（`$env:SystemRoot`）下的代理 `dinput8.dll`，以及特定模組 DLL（`kerosene`、`menyoo`、`vicehook`、`scripthook`、`cptntrainer`、`rampage`）。
   - **階段四 — 背景服務檢查**：掃描執行中的背景服務（`Win32_Service`），比對風險關鍵字（`wemod`、`cheat`、`trainer`、`plitch`、`aurora`、`dbk`）。
   - **階段五 — Xbox 環境檢測與官方修復整合（支援略過）**：
     - 檢查 5 項關鍵系統服務：`GamingServices`、`GamingServicesNet`、`XblAuthManager`、`XblGameSave`、`XboxNetApiSvc`（正確區分「手動按需啟動且目前閒置」與「被停用或遺失」狀態，避免誤報）。
     - 檢查 5 項應用程式套件：`Microsoft.GamingServices`、`Microsoft.XboxIdentityProvider`、`Microsoft.Xbox.TCUI`（必要元件），以及 `Microsoft.GamingApp`、`Microsoft.XboxGamingOverlay`（選用元件）。
     - 整合微軟官方修復工具（`https://aka.ms/GamingRepairTool`），並可開啟 Xbox 應用程式使用內建修復功能。
     - 可在主畫面勾選「略過檢測」，或使用命令列參數 `-SkipXboxCheck`（略過後仍執行前四階段本機風險掃描）。
2. **現代化深色介面與流暢互動體驗**：
   - **非同步背景掃描與五階段即時狀態列**：掃描於背景執行緒運作，搭配頂部細進度條與五階段狀態卡片（驅動／程序／模組／服務／Xbox），介面全程不卡頓。
   - **彩色風險徽章與分類篩選標籤**：清單以視覺徽章標示嚴重程度（嚴重／阻擋／警告），並提供「全部」、「阻擋與驅動」、「Xbox 環境」即時篩選標籤。
   - **情境式按鈕、右鍵選單與鍵盤快速鍵**：依選取項目自動切換處置動作（關閉選取程序／開啟服務管理／開啟 Xbox 修復／檢視重開機說明），支援雙擊與右鍵選單（含「開啟檔案位置」與「複製項目資訊」），並支援 `F5` 重新掃描、`Delete` 關閉程序與 `Ctrl+C` 複製項目。
   - **一鍵複製診斷報告與開啟記錄**：點擊「複製報告」可將完整診斷摘要複製至剪貼簿，點擊「記錄資料夾」可直接開啟 `Logs/` 目錄。
3. **依系統語言自動切換單一語系（不混寫中英文）**：
   - 啟動時自動讀取 Windows 系統顯示語言設定，中文系統全程以純繁體中文顯示，非中文系統全程以純英文顯示。
   - 包含主視窗、深色確認對話框、主控台訊息與記錄檔在內，皆嚴格維持單一語言，不會出現中英文並列或跨語系按鈕。
4. **禁止自動倒數啟動（必須手動點擊並按「確定」）**：
   - 掃描完成後**絕不會自動倒數啟動遊戲**。
   - 若未偵測到已設定的阻擋特徵，您可以點選「關閉視窗」自行從慣用平台開啟遊戲；或點選「啟動遊戲」並於彈出的深色確認視窗按下 **「確定」** 後才會啟動遊戲。這不代表能保證系統沒有外掛或其他違規工具。
5. **支援多平台遊戲啟動**：
   - **自動偵測已安裝平台**：自動檢查本機是否已安裝 Microsoft Store / Xbox 版遊戲套件、Steam 版遊戲清單或已儲存的自訂路徑。
   - **Steam**：透過 `steam://rungameid/2483190` 啟動（啟動前會先確認本機已安裝 Steam 客戶端）。
   - **Xbox / Microsoft Store**：自動偵測本機商店版遊戲套件並直接啟動；若未直接偵測到套件，可開啟 Xbox 應用程式供您啟動遊戲。
   - **自訂捷徑或執行檔（其他平台）**：可點選「選擇檔案...」指定任何平台的遊戲 `.exe` 執行檔、桌面 `.lnk` 捷徑或 `.url` 啟動器捷徑（選擇後會自動記憶於本機 `user-settings.json`）。

---

## 3. 系統需求

- **作業系統**：Windows 10 或 Windows 11（64 位元）
- **PowerShell**：Windows PowerShell 5.1（系統內建）
- **圖形介面元件**：Windows 內建 .NET Framework WPF 元件
- **遊戲平台**：支援 Steam、Xbox / Microsoft Store，或任意平台的遊戲執行檔與桌面捷徑
- **網路連線**：一鍵啟動器需要連線以查詢並下載最新 Release；手動下載的版本可離線執行。下載或開啟 Microsoft 官方修復工具也需要網路。

---

## 4. 安裝方式

本專案為免安裝可攜式設計：
1. 將整個 `Forza-Preflight-Checker` 資料夾放置於本機磁碟任一位置（支援包含空格或括號的路徑）。
2. 請確認 `Launch.bat`、`Check-Before-Forza.ps1` 與 `src/` 資料夾位於同一個目錄內。
3. 不會修改系統登錄檔、不會安裝背景常駐服務，也不會更動全域 PowerShell 設定。

### 一鍵遠端執行

bootstrapper 腳本本身從 `main` 取得；它會向 GitHub 查詢最新已發布的正式 Release，下載該 tag 的原始碼至 `%LOCALAPPDATA%` 後在本機啟動。這是必要的，因為檢查器依賴多個相對路徑的 PowerShell 模組與 XAML 檔案。使用前必須已有正式 Release。

```powershell
$bootstrapperPath = Join-Path $env:TEMP 'OneClick.ps1'
Invoke-WebRequest -UseBasicParsing `
  'https://raw.githubusercontent.com/ianlyo/Forza-Preflight-Checker/main/OneClick.ps1' `
  -OutFile $bootstrapperPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $bootstrapperPath
```

更新時會保留 `Logs/` 與 `user-settings.json`，並依安裝清單移除過期程式檔；其他非管理檔案不會刪除。每次執行結束會刪除本次下載資料夾；中斷下載留下且超過兩天的標記暫存，會在下次啟動時清除。請先檢查 bootstrapper；以上指令會下載並執行網路上的程式碼。`-ExecutionPolicy Bypass` 僅套用於新啟動的 PowerShell 程序，不會修改已儲存的執行原則；真正執行的應用程式則來自最新正式 Release。若要先審查應用程式內容，建議直接下載 Release；若要審查 bootstrapper，請 clone 專案後使用 `Launch.bat`。

---

## 5. 快速開始

1. 開啟專案資料夾並直接雙擊 **`Launch.bat`**。
2. 視窗開啟後會立即於背景執行五階段環境掃描：
   - **全部檢查通過**：顯示綠色通過橫幅，不會自動開啟遊戲。您可確認「啟動平台」後點擊「啟動遊戲」再按「確定」，或直接點擊「關閉視窗」自行開啟遊戲。
   - **偵測到阻擋風險**：鎖定啟動按鈕，請依提示關閉風險程序或重新開機後點擊「重新掃描」（或按 `F5`）。
   - **偵測到 Xbox 環境異常**：顯示琥珀色提示，可點擊「Xbox 診斷與修復」排解、勾選「略過檢測」，或手動點擊「啟動遊戲」後按「確定」啟動。

---

## 6. 使用方法

### 視窗互動模式（預設）
直接雙擊 `Launch.bat` 或於終端機執行：
```bat
Launch.bat
```
- **選擇啟動平台**：於「啟動平台」下拉選單選擇「自動偵測已安裝平台」、「Steam」、「Xbox / Microsoft Store」或「自訂捷徑或執行檔（其他平台）」。若選擇自訂平台，請點擊右側「選擇檔案...」挑選 `.exe`、`.lnk` 或 `.url` 檔案（設定會自動儲存於本機 `user-settings.json`）。
- **確認啟動遊戲**：點擊右下角「啟動遊戲」，檢視確認視窗中的平台與目標，按下「確定」才會啟動；按下「取消」則不啟動。
- **僅檢查不啟動**：檢查通過後直接點擊「關閉視窗」即可離開工具（視窗模式正常結束時會直接關閉，不會多出按鍵暫停畫面）。
- **處理風險程序**：選取單筆項目（或雙擊／右鍵）點擊情境動作按鈕（「關閉選取程序」、「開啟服務管理」、「開啟 Xbox 修復」或「檢視重開機說明」），或點擊「一鍵關閉風險」（每次皆會先彈出確認視窗）。
- **Xbox 診斷與修復**：點擊「Xbox 診斷與修復」檢視 10 項元件狀態，並可在背景重新檢測、下載並驗證 Microsoft 數位簽章後執行官方修復工具、開啟 Xbox 應用程式或略過檢測。

### 命令列參數（進階用法）
`Launch.bat` 會將所有參數轉傳給 `Check-Before-Forza.ps1`：
- `Launch.bat -Platform Auto|Steam|Xbox|Custom`：指定預設啟動平台模式。
- `Launch.bat -CustomLaunchPath "C:\Games\ForzaHorizon6.exe"`：指定自訂遊戲執行檔或捷徑路徑。
- `Launch.bat -SkipXboxCheck`：略過階段五 Xbox 環境檢測（前四階段本機風險掃描仍會執行）。
- `Launch.bat -CheckOnly`：僅於主控台執行掃描並輸出結果與記錄檔，不開啟視窗、不啟動遊戲（結束代碼：`0` 代表未偵測到阻擋特徵、`2` 代表偵測到阻擋項目、`1` 代表執行錯誤）。`0` 不代表能保證系統沒有外掛或其他違規工具。
- `Launch.bat -NoPause`：略過 `Launch.bat` 結束時的「請按任意鍵繼續」暫停提示（適合自動化腳本呼叫）。
- `Launch.bat -Lang Auto|zh-TW|en`：預設為 `Auto`（依系統顯示語言自動切換），亦可手動指定語系。
- `Launch.bat -KeepConsole`：開啟視窗時保留背後的主控台視窗不隱藏。

---

## 7. 操作畫面

以下截圖展示主要使用流程，點擊各區段標題即可展開查看：

<details>
<summary>掃描進行中</summary>

![五階段環境掃描進行中](../screenshots/01-scan-in-progress.png)

</details>

<details>
<summary>未偵測到阻擋特徵</summary>

![未偵測到阻擋特徵的啟動前檢查結果](../screenshots/02-clean-result.png)

</details>

<details>
<summary>偵測到阻擋風險</summary>

![偵測到執行中程序的阻擋風險](../screenshots/03-blocking-risk.png)

</details>

<details>
<summary>Xbox 環境診斷</summary>

![Xbox 與遊戲服務診斷結果](../screenshots/04-xbox-diagnostics.png)

</details>


---

## 8. 專案結構

```text
Forza-Preflight-Checker/
│
├── Check-Before-Forza.ps1              # 主程式進入點（CLI/GUI，UTF-8 含 BOM）
├── OneClick.ps1                         # 遠端一鍵下載／啟動 bootstrapper
├── Launch.bat                           # Windows 批次雙擊啟動器（純 ASCII，CRLF）
├── README.md                           # 英文首頁
├── README_zh-TW.md                     # 繁體中文首頁
├── docs/
│   ├── guides/
│   │   ├── README_en.md                # 英文完整指南
│   │   └── README_zh-TW.md             # 繁中完整指南（本文件）
│   └── screenshots/                     # 指南使用的操作畫面
├── .gitattributes                      # 固定 .ps1/.xaml/.bat 使用 CRLF 換行
├── .gitignore                          # Git 忽略規則（排除 Logs/*.log、user-settings.json 與暫存檔）
├── src/
│   ├── Config/
│   │   ├── AppConfig.ps1               # 常數、官方網址、五階段偵測關鍵字與 Xbox 規格
│   │   └── LocalizationStrings.ps1     # 集中管理繁中 / 英文單語字典與文字查詢函式
│   ├── Core/
│   │   ├── Logging.ps1                 # 每日／錯誤記錄寫入與剪貼簿診斷報告格式化
│   │   ├── PlatformLauncher.ps1        # 平台偵測快取（Steam/Xbox/自訂）與遊戲啟動執行器
│   │   ├── ProcessManager.ps1          # 自身程序家族排除、結束程序、開啟檔案位置與服務管理
│   │   ├── ScanEngine.ps1              # 模組化五階段掃描引擎與階段進度回報
│   │   └── Settings.ps1                # user-settings.json 讀寫與驗證
│   └── UI/
│       ├── Theme.ps1                   # DWM 深色標題列、筆刷快取、XAML 載入器與欄位自動延伸
│       ├── Dialogs.ps1                 # 深色確認對話框與非同步 Xbox 修復診斷視窗
│       ├── MainWindow.ps1              # 主視窗控制器（非同步背景掃描、篩選、快速鍵）
│       └── Xaml/
│           ├── SharedResources.xaml    # 深色主題樣式表（自訂捲軸、核取方塊、下拉選單與標籤）
│           ├── AppDialog.xaml          # 深色提示與確認對話框版面
│           ├── XboxRepairDialog.xaml   # Xbox 十項元件診斷與修復視窗版面
│           └── MainWindow.xaml         # 主視窗版面（狀態橫幅、五階段進度卡、徽章清單）
├── tests/
│   └── Test-PreflightChecker.ps1       # 自動化驗證測試套件（編碼、語系、XAML、單元與整合測試）
└── Logs/                               # 執行與錯誤記錄檔目錄
    └── .gitkeep
```

---

## 9. PowerShell 執行原則與自我測試

Windows 預設的 PowerShell 執行原則常會阻止直接執行 `.ps1` 腳本。`Launch.bat` 透過以下單次工作階段參數啟動：
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
```
- `-ExecutionPolicy Bypass` 僅對該次 PowerShell 行程生效，不會永久變更系統設定。
- `-NoProfile` 可避免個人設定檔干擾檢查結果。
- `-Sta` 確保圖形對話視窗穩定運作。

執行自動化自我驗證測試套件：
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-PreflightChecker.ps1
```

---

## 10. 常見問題

1. **偵測到核心驅動殘留（如 `dbk64`、`cedriver`），關閉程式後重新掃描仍然存在？**
   - 核心驅動無法透過一般結束程序卸載，請儲存工作後選擇開始功能表的「重新啟動」完整重開機。
2. **遊戲不是在 Steam 購買的，要如何啟動？**
   - 請在視窗中的「啟動平台」選單切換為「Xbox / Microsoft Store」，或選擇「自訂捷徑或執行檔（其他平台）」並點擊「選擇檔案...」指定桌面捷徑（`.lnk` / `.url`）或遊戲主程式（`.exe`）；亦可在檢查通過後直接按「關閉視窗」，自行從您的遊戲平台啟動。
3. **點選「關閉選取程序」或「一鍵關閉風險」失敗？**
   - 部分以系統管理員身分執行的常駐工具（例如 `WeMod`）權限較高，請從右下角系統匣或工作管理員手動結束。
4. **主控台出現亂碼或批次檔錯誤？**
   - 請確保所有 `.ps1` 檔案維持 **UTF-8（含 BOM）** 與 CRLF 編碼，`Launch.bat` 維持 **純 ASCII** 與 CRLF 換行以避免 `cmd.exe` 字碼頁切換位移錯誤。

---

## 11. 錯誤處理與記錄檔

- **結束代碼規範**：
  - `0`：未偵測到阻擋特徵（或使用者已確認啟動遊戲）；不代表能保證系統沒有外掛或其他違規工具。
  - `1`：發生執行錯誤、參數無效，或找不到模組／`Check-Before-Forza.ps1`。
  - `2`：偵測到未排除的阻擋風險或核心驅動殘留（已鎖定啟動）。
- **記錄檔位置**（儲存於 `Logs/` 資料夾並已排除於版本控制外）：
  - `Logs/Forza-Preflight_YYYY-MM-DD.log`：每日單一語系執行記錄。
  - `Logs/Check-Before-Forza-Error.log`：錯誤與例外專用記錄檔。
- **記錄檔自動清理**：每次啟動時會刪除超過 14 天的每日記錄檔，且錯誤記錄檔超過 1 MB 時會保留較新的一半內容（可於 `src/Config/AppConfig.ps1` 調整 `LogRetentionDays` / `ErrorLogMaxBytes`）。

---

## 12. 安全性說明

- **不自動提權、不自動啟動遊戲**：不強制要求系統管理員權限，且所有關閉程序、啟動遊戲與下載官方修復工具的動作皆須經使用者按下「確定」後才會執行。
- **官方工具數位簽章驗證**：執行前會確認 `GamingRepairTool.exe` 具有有效的 Microsoft 數位簽章；下載失敗或簽章無效時會立即刪除暫存。成功下載的工具會放在專屬暫存資料夾，超過七天後於下次開啟修復視窗時清除。
- **本機掃描與明確確認操作**：掃描在本機進行，不修改系統登錄檔或遊戲記憶體；關閉程序、啟動遊戲或下載修復工具等操作，皆須使用者確認後才會執行。

---

## 13. 授權資訊

本專案原始程式碼採用 [MIT License](../../LICENSE)。第三方素材仍依其各自授權條款使用。

UI 中的 Xbox 品牌圖示改編自 [Font Awesome Free Brands](https://fontawesome.com/icons/xbox)，其 SVG 圖示採 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)；署名與修改資訊見 [THIRD-PARTY-NOTICES.md](../../THIRD-PARTY-NOTICES.md)。Xbox 名稱與標誌是 Microsoft 的商標；本專案為非官方工具，與 Microsoft 無關，亦未獲其背書。專案與圖示授權均不授予 Microsoft 商標權；重新散布含此標誌的版本前，請確認 Microsoft 現行品牌規範與所需授權。

# Forza 啟動前環境與 Xbox 檢查工具

[English](README.md) | 繁體中文

![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011%20(64--bit)-0078D6?logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?logo=powershell&logoColor=white)
![UI](https://img.shields.io/badge/UI-WPF%20Dark%20Mode-18181B)

本專案為中英雙語（繁體中文 / English）Windows 獨立執行工具，用於在透過 Steam 啟動 **Forza Horizon 6**（`steam://rungameid/2483190`）前，執行本機防作弊相容性清潔檢查與 **Xbox / Gaming Services 環境檢測**，並整合微軟官方修復工具連結（`https://aka.ms/GamingRepairTool`）。

---

## 1. 專案介紹

`Forza-Preflight-Checker` 將原本單一的 PowerShell 檢查腳本整理為完整且可獨立移植的 Windows 專案，提供雙擊即可啟動的 Batch 啟動器（`Launch.bat`）、深色模式 WPF 互動介面、命令列快速檢測模式（`-CheckOnly`）、每日執行與錯誤記錄（`Logs/`），以及完整的 Xbox Live 與 Gaming Services 健康度檢測功能。

本工具僅進行合法的本機環境防呆與唯讀相容性檢查，協助玩家避免因背景殘留工具、核心驅動、外部模組或 Xbox 服務異常而導致遊戲無法啟動、閃退、無法登入或連線風險。

---

## 2. 功能介紹

1. **五階段系統與 Xbox 環境掃描**：
   - **階段一 — 核心驅動殘留檢查**：掃描執行中的 Windows 核心驅動（`Win32_SystemDriver`），偵測 `dbk64`、`dbk32`、`cedriver`、`cheatengine` 等必須重新開機才能卸載的驅動殘留。
   - **階段二 — 程序與模組宿主遊戲檢查**：掃描執行中程序（程序名稱、執行檔路徑、命令列與視窗標題），偵測修改器／除錯器／自動化工具（共 22 組關鍵字：`cheatengine`、`cheat engine`、`wemod`、`cptntrainer`、`trainer`、`injector`、`modmenu`、`fling`、`plitch`、`aurora`、`x64dbg`、`x32dbg`、`processhacker`、`systeminformer`、`reclass`、`artmoney`、`frostymodmanager`、`openiv`、`savegarage`、`rampage`、`vgamepad`、`autohotkey`），以及可能掛載外部模組的宿主遊戲（`gta5`、`gta6`、`playgtav`、`rdr2`、`reddeadredemption2`、`needforspeedunbound`、`needforspeedheat`）。
   - **階段三 — 已載入模組檢查**：檢查程序內部載入的 `.asi` 模組、非 Windows 系統目錄（`$env:SystemRoot`）下的代理 `dinput8.dll`，以及特定模組 DLL（`kerosene`、`menyoo`、`vicehook`、`scripthook`、`cptntrainer`、`rampage`）。
   - **階段四 — 背景服務檢查**：掃描執行中的背景服務（`Win32_Service`），比對風險關鍵字（`wemod`、`cheat`、`trainer`、`plitch`、`aurora`、`dbk`）。
   - **階段五 — Xbox 環境檢測與官方修復整合（支援略過）**：
     - 檢查 5 項關鍵 Windows 服務：`GamingServices`、`GamingServicesNet`、`XblAuthManager`、`XblGameSave`、`XboxNetApiSvc`（正確區分「手動按需啟動且目前閒置」與「被停用／遺失」狀態，避免誤報）。
     - 檢查 5 項 Appx/UWP 元件：`Microsoft.GamingServices`、`Microsoft.XboxIdentityProvider`、`Microsoft.Xbox.TCUI`（必要元件），以及 `Microsoft.GamingApp`、`Microsoft.XboxGamingOverlay`（選用元件）。
     - 整合微軟官方 **Gaming Services Repair Tool（`https://aka.ms/GamingRepairTool`）** 修復視窗與官方說明連結（`https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`）。
     - **支援略過 Xbox 檢測**：可在介面勾選「略過 Xbox 檢測 / Skip Xbox Check」、在修復視窗點擊「略過檢測 / Skip Check」，或使用命令列參數 `-SkipXboxCheck`（略過後仍會完整執行前四階段防作弊檢查）。
2. **WPF 深色互動介面與風險處置**：
   - 支援「關閉選取項目」、「一鍵關閉風險程序」（先嘗試正常關閉視窗，逾時後強制結束）與「重新掃描」。
   - 環境與 Xbox 皆正常（或防作弊檢查通過且已選擇略過 Xbox 檢測）時，預設自動倒數 3 秒透過 Steam 啟動遊戲（可隨時取消或勾選停用自動倒數）。
   - 支援 Windows 11 原生深色標題列。
3. **Xbox 檢測與修復中心對話視窗**：
   - 顯示 10 項 Xbox 元件的即時狀態表，並提供使用者主動觸發的修復與略過選項：下載並驗證 Microsoft 數位簽章後執行 `GamingRepairTool.exe`、於瀏覽器開啟 `https://aka.ms/GamingRepairTool`、開啟本機 Xbox App（`xbox://`），或點擊「略過檢測 / Skip Check」。
4. **自動記錄與腳本自身排除**：
   - 自動排除自身與上兩層父程序 PID，避免因專案路徑或命令列參數造成誤報。
   - 完整保留 `[中文]` / `[EN]` 雙語記錄至 `Logs/` 資料夾。

---

## 3. 系統需求

- **作業系統**：Windows 10 或 Windows 11（64 位元）
- **PowerShell**：Windows PowerShell 5.1（Windows 內建）
- **.NET Framework / WPF**：Windows 內建 `PresentationFramework`、`PresentationCore`、`WindowsBase`、`System.Windows.Forms`
- **遊戲平台**：已安裝 Steam 客戶端及 Forza Horizon 6（Steam App ID：`2483190`）
- **網路連線（選用）**：僅在您手動點擊下載或開啟 `https://aka.ms/GamingRepairTool` 時需要
- **無需第三方模組**：不依賴任何外部 PowerShell Gallery 套件

---

## 4. 安裝方式

本專案為免安裝可攜式設計：
1. 將整個 `Forza-Preflight-Checker` 資料夾放置於本機磁碟任一位置（支援包含空格或括號的資料夾路徑，例如 `D:\MyProject_Coding\Forza-Preflight-Checker\`）。
2. 請確認 `Launch.bat` 與 `Check-Before-Forza.ps1` 位於同一層目錄內。
3. 不會修改系統登錄檔、不會安裝背景常駐服務，也不會更動全域 PowerShell 設定。

---

## 5. 快速開始

1. 開啟專案資料夾 `D:\MyProject_Coding\Forza-Preflight-Checker\`。
2. 直接雙擊 **`Launch.bat`**。
3. 工具會自動開啟深色檢查視窗並執行五階段掃描：
   - **全部綠燈**：預設倒數 3 秒後自動透過 Steam 啟動 Forza Horizon 6。
   - **偵測到風險項目**：鎖定啟動按鈕，可依提示關閉風險程序或重新開機後再按「重新掃描」。
   - **偵測到 Xbox 環境異常**：暫停自動啟動並顯示琥珀色提示，可點擊 **「Xbox 檢測與修復 / Xbox Repair」** 進行修復、勾選 **「略過 Xbox 檢測 / Skip Xbox Check」** 略過該項檢測，或直接手動點擊啟動遊戲（Xbox 警告不會硬性鎖定手動啟動）。

---

## 6. 使用方法

### 互動介面模式（預設）
直接雙擊 `Launch.bat` 或於終端機執行：
```bat
Launch.bat
```
- **取消自動啟動 / 停用倒數**：可點擊右上角「取消自動啟動」，或取消勾選「環境乾淨時自動倒數啟動」。
- **處理清單項目**：選取單筆項目後點擊「關閉選取項目」，或點擊「一鍵關閉風險程序」。
- **略過 Xbox 檢測**：若不希望每次啟動時掃描 Xbox / Gaming Services，可勾選畫面中的「略過 Xbox 檢測 / Skip Xbox Check」（不會略過任何防作弊檢查）。
- **Xbox 檢測與修復**：點擊「Xbox 檢測與修復」開啟診斷視窗，可檢視 10 項服務與 Appx 元件狀態，並選擇：
  1. **下載並執行修復工具**：從 `https://aka.ms/GamingRepairTool` 下載 `GamingRepairTool.exe` 至系統暫存目錄，**驗證 Microsoft 數位簽章有效後**才啟動（執行時 Windows 會跳出 UAC 權限確認）。
  2. **開啟官網連結**：於預設瀏覽器開啟 `https://aka.ms/GamingRepairTool`（另可參考微軟支援頁面 `https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`）。
  3. **開啟 Xbox App**：若已安裝 `Microsoft.GamingApp`，直接開啟 Xbox 應用程式並顯示內建修復工具操作步驟。
  4. **略過檢測**：直接設定略過 Xbox 自動檢測並關閉診斷視窗（日後隨時可取消勾選恢復）。

### 命令列參數（進階用法）
`Launch.bat` 會將所有額外參數轉傳給 `Check-Before-Forza.ps1`：
- `Launch.bat -SkipXboxCheck`：開啟 GUI 並預設略過階段五 Xbox / Gaming Services 檢測（前四階段防作弊檢查仍完整執行）。
- `Launch.bat -CheckOnly`：僅於主控台執行掃描並輸出雙語結果與記錄檔，不開啟 GUI、不啟動遊戲（結束代碼：`0` 代表環境乾淨、`2` 代表有阻擋風險、`1` 代表錯誤）。可搭配 `-SkipXboxCheck` 使用（`Launch.bat -CheckOnly -SkipXboxCheck`）。
- `Launch.bat -NoAutoLaunch`：開啟 GUI 但預設不勾選自動倒數啟動。
- `Launch.bat -KeepConsole`：開啟 GUI 時保留背後的主控台視窗不隱藏。

---

## 7. 專案結構

```text
Forza-Preflight-Checker/
│
├── Check-Before-Forza.ps1   # 主程式：雙語環境與 Xbox 檢查腳本及 WPF 深色介面 (UTF-8 BOM)
├── Launch.bat               # Windows Batch 雙擊啟動器 (UTF-8 無 BOM，CRLF)
├── README.md                # 英文說明文件 (English)
├── README_zh-TW.md          # 繁體中文說明文件（本文件）
├── .gitignore               # Git 忽略規則（排除 Logs/*.log、暫存與系統檔案）
└── Logs/                    # 執行與錯誤記錄檔目錄（透過 .gitkeep 保留目錄、忽略 *.log）
    └── .gitkeep
```

---

## 8. PowerShell 執行原則

Windows 預設的 PowerShell 執行原則（例如 `Restricted`）常會阻止直接執行 `.ps1` 腳本。
`Launch.bat` 採用以下安全參數啟動單次工作階段：
```bat
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
```
- `-ExecutionPolicy Bypass` **僅對該次 PowerShell 行程生效**，不會永久修改 Windows 登錄檔或系統的 ExecutionPolicy 設定。
- `-NoProfile` 可避免使用者本機的 PowerShell Profile 腳本影響檢查結果或造成誤報。
- `-Sta` 確保 WPF 視窗執行於單一執行緒 Apartment（Single-Threaded Apartment）模式。

---

## 9. 常見問題

1. **偵測到核心驅動殘留（如 `dbk64`、`cedriver`），關閉程式後重新掃描仍然顯示？**
   - 核心驅動無法透過一般結束程序卸載，請儲存所有工作並**完整重新開機**（Windows 10/11 若開啟「快速啟動」，建議在開始功能表點選「重新啟動」而非關機再開機）。
2. **點選「關閉選取項目」或「一鍵關閉」失敗？**
   - 部分系統匣或以系統管理員身分執行的工具（如 `WeMod`）權限高於一般使用者。請於右下角系統匣完整結束，或使用工作管理員結束該程序。
3. **掃描統計顯示「警告：無法讀取驅動清單」？**
   - 通常代表本機 WMI/CIM 查詢受限或權限不足，請確認 WMI 服務正常或視需要以系統管理員身分測試。
4. **Xbox 環境顯示異常或 Forza 無法登入 Xbox Live／雲端存檔失敗？**
   - 請點擊畫面中的 **「Xbox 檢測與修復 / Xbox Repair」**，使用官方工具 `https://aka.ms/GamingRepairTool` 修復 `GamingServices` 與 `XboxIdentityProvider`（說明文件：`https://support.xbox.com/help/games-apps/troubleshooting/gaming-services-repair-tool`）。
   - 注意：`XblAuthManager`、`XblGameSave`、`XboxNetApiSvc` 與 `GamingServicesNet` 預設為「手動啟動」，閒置時為 `Stopped` 屬正常現象，本工具僅於服務遺失或被停用（`Disabled`）時才發出警告。
   - 若您確定不需要此項檢測，可勾選 **「略過 Xbox 檢測 / Skip Xbox Check」** 或使用 `Launch.bat -SkipXboxCheck` 略過階段五檢測（仍不會略過防作弊檢查）；此外 Xbox 警告原本即不會鎖定手動啟動遊戲。
5. **主控台或記錄檔顯示中文異常？**
   - `Check-Before-Forza.ps1` 必須維持 **UTF-8 (含 BOM)** 編碼，而 `Launch.bat` 必須維持 **UTF-8 (無 BOM)** 與 CRLF 換行。`Launch.bat` 啟動時會自動切換至 UTF-8（`chcp 65001`）並於結束時還原原始字碼頁。

---

## 10. 錯誤處理

- **Exit Code（結束代碼）規範**：
  - `0`：環境檢查通過（或透過 Steam 成功啟動遊戲）。
  - `1`：發生致命錯誤、參數錯誤，或找不到 `Check-Before-Forza.ps1`。
  - `2`：偵測到未排除的風險項目或核心驅動殘留（已阻擋啟動）。
- **找不到腳本防護**：若 `Launch.bat` 同目錄下缺少 `Check-Before-Forza.ps1`，將顯示明確的中英雙語錯誤路徑並回傳結束代碼 `1`。
- **官方工具數位簽章驗證**：從 `https://aka.ms/GamingRepairTool` 下載 `GamingRepairTool.exe` 後，腳本會透過 `Get-AuthenticodeSignature` 驗證其簽章狀態為 `Valid` 且簽發者包含 `Microsoft`，若驗證失敗會立即刪除暫存檔並拒絕執行。

---

## 11. 執行記錄

所有記錄檔案皆儲存於專案目錄下的 `Logs\` 資料夾（採相對路徑 `$PSScriptRoot\Logs`），且 `.log` 檔案已透過 `.gitignore` 排除版本控制：
- `Logs/Forza-Preflight_YYYY-MM-DD.log`：每日雙語執行記錄，包含掃描時間、統計數據、Xbox 環境結果與使用者觸發的操作。
- `Logs/Check-Before-Forza-Error.log`：錯誤與例外狀況專用記錄檔。

---

## 12. 安全性說明

- **不自動提權**：本腳本不強制要求系統管理員權限（未設定 `#Requires -RunAsAdministrator`）。
- **不永久修改系統**：不修改登錄檔、不變更系統 ExecutionPolicy、不安裝未經授權之軟體。
- **使用者明確確認**：結束程序、透過 Steam 啟動遊戲，以及下載／執行 `https://aka.ms/GamingRepairTool` 皆需經由使用者明確點擊與確認（下載工具執行前亦經 Microsoft 數位簽章驗證並由 Windows UAC 把關）。
- **不繞過任何防護機制**：本工具為遊戲啟動前的本機自我健康檢查，不修改遊戲記憶體或任何反作弊機制。

---

## 13. 授權資訊

本專案之授權條款尚未最終確認；待專案擁有者確認授權類型後，將於此處補充正式授權說明。

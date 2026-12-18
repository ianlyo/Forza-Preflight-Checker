@echo off
setlocal DisableDelayedExpansion
set "ORIG_CP="
for /f "tokens=2 delims=:" %%A in ('chcp 2^>nul') do set "ORIG_CP=%%A"
for /f "tokens=1" %%A in ("%ORIG_CP%") do set "ORIG_CP=%%A"
chcp 65001 >nul 2>&1

rem ============================================================================
rem [中文] Forza Horizon 6 啟動前檢查工具 - Windows Batch 啟動器
rem [EN]   Forza Horizon 6 Pre-Launch Checker - Windows Batch Launcher
rem ----------------------------------------------------------------------------
rem [中文] 使用 -NoProfile 與 -ExecutionPolicy Bypass 執行本機 PowerShell 腳本，
rem        不永久修改系統設定，並完整保留輸出訊息、錯誤與結束代碼 (Exit Code)。
rem [EN]   Runs the local PowerShell script with -NoProfile and
rem        -ExecutionPolicy Bypass without permanently changing system settings,
rem        preserving console output, errors, and the exit code.
rem ============================================================================

set "BASE_DIR=%~dp0"
set "PS_SCRIPT=%~dp0Check-Before-Forza.ps1"
set "EXIT_CODE=0"

echo ============================================================================
echo [中文] 正在啟動 Forza Horizon 6 環境與 Xbox 檢查工具...
echo [EN] Starting Forza Horizon 6 Pre-Launch ^& Xbox Environment Checker...
echo ============================================================================
echo.

if not exist "%PS_SCRIPT%" goto :MissingScript

set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"

pushd "%~dp0." >nul 2>&1
"%PS_EXE%" -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
set "EXIT_CODE=%ERRORLEVEL%"
popd >nul 2>&1

echo.
if "%EXIT_CODE%"=="0" goto :DoneSuccess
if "%EXIT_CODE%"=="2" goto :DoneBlocked
goto :DoneError

:MissingScript
set "EXIT_CODE=1"
echo [中文] 錯誤：找不到主要 PowerShell 腳本檔案！
echo [EN] Error: Could not locate the required PowerShell script file!
echo.
echo [中文] 預期路徑："%PS_SCRIPT%"
echo [EN] Expected path: "%PS_SCRIPT%"
echo.
echo [中文] 請確認 Launch.bat 與 Check-Before-Forza.ps1 位於同一個資料夾內。
echo [EN] Please verify that Launch.bat and Check-Before-Forza.ps1 are in the same folder.
goto :EndPause

:DoneSuccess
echo [中文] 檢查流程已結束（結束代碼 Exit Code: %EXIT_CODE%）。
echo [EN] Check workflow finished (Exit Code: %EXIT_CODE%).
goto :EndPause

:DoneBlocked
echo [中文] 警告：偵測到未排除的風險項目，已阻止啟動遊戲（結束代碼 Exit Code: %EXIT_CODE%）。
echo [EN] Warning: Unresolved blocking risk item(s) detected; launch blocked (Exit Code: %EXIT_CODE%).
goto :EndPause

:DoneError
echo [中文] 錯誤：PowerShell 執行過程中發生異常（結束代碼 Exit Code: %EXIT_CODE%）。
echo [EN] Error: An error occurred during PowerShell execution (Exit Code: %EXIT_CODE%).
echo [中文] 請檢視上方錯誤訊息，或查閱 Logs 資料夾中的記錄檔。
echo [EN] Please review the error output above or inspect the log files inside the Logs folder.
goto :EndPause

:EndPause
echo.
echo [中文] 請按任意鍵關閉此視窗...
echo [EN] Press any key to close this window...
pause >nul

if defined ORIG_CP chcp %ORIG_CP% >nul 2>&1
endlocal & exit /b %EXIT_CODE%

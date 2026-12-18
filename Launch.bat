@echo off
setlocal DisableDelayedExpansion
set "ORIG_CP="
for /f "tokens=2 delims=:" %%A in ('chcp 2^>nul') do set "ORIG_CP=%%A"
for /f "tokens=1" %%A in ("%ORIG_CP%") do set "ORIG_CP=%%A"
chcp 65001 >nul 2>&1

rem ============================================================================
rem Forza Horizon 6 Pre-Launch Checker - Windows Batch Launcher
rem ----------------------------------------------------------------------------
rem Pure ASCII batch wrapper to prevent cmd.exe DBCS/UTF-8 code-page offset bugs.
rem Runs Check-Before-Forza.ps1 with -NoProfile and -ExecutionPolicy Bypass
rem without permanently changing system settings, preserving exit codes.
rem ============================================================================

set "PS_SCRIPT=%~dp0Check-Before-Forza.ps1"
set "EXIT_CODE=0"
set "SHOULD_PAUSE=0"
set "NO_PAUSE=0"

for %%A in (%*) do (
    if /i "%%~A"=="-CheckOnly" set "SHOULD_PAUSE=1"
    if /i "%%~A"=="-KeepConsole" set "SHOULD_PAUSE=1"
    if /i "%%~A"=="-NoPause" set "NO_PAUSE=1"
)

if not exist "%PS_SCRIPT%" goto :MissingScript

set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell.exe"

set "FORZA_LAUNCHER=1"
pushd "%~dp0." >nul 2>&1
"%PS_EXE%" -Sta -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" %*
set "EXIT_CODE=%ERRORLEVEL%"
popd >nul 2>&1

if "%EXIT_CODE%"=="1" set "SHOULD_PAUSE=1"
goto :EndPause

:MissingScript
set "EXIT_CODE=1"
set "SHOULD_PAUSE=1"
echo ============================================================================
echo Forza Horizon 6 Pre-Launch ^& Xbox Environment Checker
echo ============================================================================
echo.
echo Error: Could not locate the required PowerShell script file!
echo Expected path: "%PS_SCRIPT%"
echo Please verify that Launch.bat and Check-Before-Forza.ps1 are in the same folder.
echo.
if "%NO_PAUSE%"=="0" echo Press any key to close this window...

:EndPause
if "%NO_PAUSE%"=="0" (
    if "%SHOULD_PAUSE%"=="1" pause >nul
)
if defined ORIG_CP chcp %ORIG_CP% >nul 2>&1
endlocal & exit /b %EXIT_CODE%

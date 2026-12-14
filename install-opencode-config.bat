@echo off
setlocal EnableExtensions
echo =====================================================================
echo  ###  ####  #####  #### ####   ###  ##### ##### #   #  #### ####
echo #   # #   #   #   #     #   # #   # #       #   ## ## #     #   #
echo #   # #   #   #   #     #   # #   # #       #   # # # #     #   #
echo ##### ####    #   #     ####  ##### ####    #   #   # #     ####
echo #   # # #     #   #     # #   #   # #       #   #   # #     #
echo #   # #  #    #    #### #  #  #   # #       #   #   #  #### #
echo =====================================================================
echo   Creator    : xevilmaxx
echo   Avatar     : https://github.com/xevilmaxx.png
echo   GitHub     : https://github.com/xevilmaxx
echo   Repository : https://github.com/xevilmaxx/ArtCraftMCP
echo   Purpose    : Drive your ArtCraft apps with OpenCode over MCP
echo =====================================================================
echo.
rem =====================================================================
rem  ###  ####  #####  #### ####   ###  ##### ##### #   #  #### #### 
rem #   # #   #   #   #     #   # #   # #       #   ## ## #     #   #
rem #   # #   #   #   #     #   # #   # #       #   # # # #     #   #
rem ##### ####    #   #     ####  ##### ####    #   #   # #     #### 
rem #   # # #     #   #     # #   #   # #       #   #   # #     #    
rem #   # #  #    #    #### #  #  #   # #       #   #   #  #### #    
rem =====================================================================
rem   Creator    : xevilmaxx
rem   Avatar     : https://github.com/xevilmaxx.png
rem   GitHub     : https://github.com/xevilmaxx
rem   Repository : https://github.com/xevilmaxx/ArtCraftMCP
rem   Purpose    : Drive your ArtCraft apps with OpenCode over MCP
rem =====================================================================
rem
rem ============================================================
rem  ArtCraftMCP - install-opencode-config.bat
rem  Merges this repo's sample_opencode.json into the current user's
rem  global OpenCode config. At the end it verifies with
rem  "opencode mcp list", then ASKs whether to restart OpenCode now or
rem  leave it to you - and pauses, so the window stays open to read.
rem  All extra arguments are forwarded to merge-opencode-config.ps1
rem  (e.g. -DeveloperBuildsOnly, -DevRoots C:\src, -DiscoverOnly).
rem  Do NOT pass -Repo / -GlobalPath yourself; this .bat sets them.
rem
rem  Source : sample_opencode.json next to this .bat ("." roots; its paths are
rem           only the default layout - this script rediscovers each CLI)
rem  Target : %USERPROFILE%\.config\opencode\opencode.json
rem           (OpenCode global config on Windows)
rem
rem  MERGE behavior (does NOT overwrite):
rem    - every mcp.servers entry from the repo is added/updated
rem    - entries already in your global config but NOT in the repo
rem      (e.g. "blender") are KEPT
rem    - top-level keys already set globally (e.g. "model",
rem      "small_model") are KEPT; repo only fills gaps
rem    - a timestamped .bak is written before every change
rem    - each CLI exe is located on this machine (PATH, ArtCraft
rem      Launcher settings in app.ron, registry InstallDir/App Paths,
rem      well-known install roots), with progress printed per app;
rem      servers whose exe is missing are omitted from the config
rem    - developer builds (cargo checkouts) are probed only when
rem      you pass -DeveloperBuilds / -DeveloperBuildsOnly (see README)
rem ============================================================

set "SRC_DIR=%~dp0"
set "SRC_FILE=%SRC_DIR%sample_opencode.json"
set "DST_DIR=%USERPROFILE%\.config\opencode"
set "DST_FILE=%DST_DIR%\opencode.json"

echo [1/4] Checking source config...
if not exist "%SRC_FILE%" (
  echo ERROR: Source not found: "%SRC_FILE%"
  echo Put this .bat next to sample_opencode.json from the ArtCraftMCP repo.
  pause
  exit /b 1
)
echo   Found: "%SRC_FILE%"

echo [2/4] Ensuring target dir exists...
if not exist "%DST_DIR%" (
  mkdir "%DST_DIR%"
  if errorlevel 1 (
    echo ERROR: Could not create "%DST_DIR%"
    pause
    exit /b 1
  )
)
echo   Target dir: "%DST_DIR%"

echo [3/4] Merging repo config into global config...
echo   Locating each ArtCraft CLI on this machine (PATH, launcher settings,
echo   registry, install roots) - one progress block per app below...
echo   powershell -File "%~dp0merge-opencode-config.ps1" -Repo "%SRC_FILE%" -GlobalPath "%DST_FILE%" %*
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0merge-opencode-config.ps1" -Repo "%SRC_FILE%" -GlobalPath "%DST_FILE%" %*
if errorlevel 1 (
  echo ERROR: Merge failed. Your global config was NOT changed
  echo        a .bak is written before any change.
  pause
  exit /b 1
)
echo   Merged OK: "%DST_FILE%"

echo %* | findstr /I /C:"DiscoverOnly" >nul
if not errorlevel 1 (
  echo   discover-only: global config untouched, skipping verification
  exit /b 0
)

echo [4/4] Verifying OpenCode...
where opencode >nul 2>&1
if errorlevel 1 (
  echo WARNING: 'opencode' not found on PATH.
  echo Install OpenCode first, then re-run this script.
  echo See README.md section "opencode isn't installed or isn't on your PATH".
  echo Your config WAS updated above - restart OpenCode manually once installed.
  pause
  exit /b 2
)

rem Verify only. This installer deliberately NEVER stops, kills or starts
rem OpenCode for you - restarting it is a manual step, see below.
echo   Running: opencode mcp list
call opencode mcp list
echo.
echo Done. Apps not found on this machine were omitted; install or build
echo one and re-run to include it. See README.md, Troubleshooting, for details.
echo.
echo OpenCode must be restarted to re-read the updated config.
set "RESTART="
set /p RESTART=Restart OpenCode now? [y/N, Enter = manual later]
if /I "%RESTART%"=="y" goto do_restart
if /I "%RESTART%"=="yes" goto do_restart
echo Skipped. Restart OpenCode yourself later: close it completely, then start it again.
goto after_restart
:do_restart
echo Restarting the OpenCode CLI found on PATH...
rem Stop only the OpenCode CLI launched from PATH, so it re-reads the config.
rem Do NOT use "taskkill /F /IM opencode.exe": Windows matches image names
rem case-insensitively, so that also kills the OpenCode desktop app.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$shim = (Get-Command opencode.cmd -CommandType Application -ErrorAction SilentlyContinue).Source; $exe = $null; if ($shim) { $cand = Join-Path (Split-Path $shim) 'node_modules\@opencode\cli\bin\opencode.exe'; if (Test-Path -LiteralPath $cand) { $exe = $cand } }; if (-not $exe) { $exe = (Get-Command opencode.exe -CommandType Application -ErrorAction SilentlyContinue).Source }; if ($exe) { Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'opencode.exe' -and $_.ExecutablePath -eq $exe } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } }"
timeout /t 2 /nobreak >nul
start "" opencode
echo OpenCode restarted in a new window.
:after_restart
echo.
pause
endlocal

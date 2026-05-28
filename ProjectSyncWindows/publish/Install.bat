@echo off
chcp 65001 >nul 2>nul
title ProjectSync Installer

echo.
echo  ╔═══════════════════════════════════════╗
echo  ║     ProjectSync Windows Installer     ║
echo  ╚═══════════════════════════════════════╝
echo.

set "INSTALL_DIR=%LOCALAPPDATA%\ProjectSync"
set "EXE_PATH=%INSTALL_DIR%\ProjectSync.exe"
set "SHORTCUT=%APPDATA%\Microsoft\Windows\Start Menu\Programs\ProjectSync.lnk"
set "DESKTOP_SHORTCUT=%USERPROFILE%\Desktop\ProjectSync.lnk"
set "STARTUP_SHORTCUT=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\ProjectSync.lnk"

echo  [1/4] Creating install directory...
if not exist "%INSTALL_DIR%" mkdir "%INSTALL_DIR%"

echo  [2/4] Copying files...
copy /Y "%~dp0ProjectSync.exe" "%INSTALL_DIR%\" >nul

echo  [3/4] Creating shortcuts...
:: Desktop shortcut
powershell -Command "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut('%DESKTOP_SHORTCUT%'); $s.TargetPath = '%EXE_PATH%'; $s.WorkingDirectory = '%INSTALL_DIR%'; $s.Description = 'ProjectSync Desktop Widget'; $s.Save()"

:: Start Menu shortcut
powershell -Command "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut('%SHORTCUT%'); $s.TargetPath = '%EXE_PATH%'; $s.WorkingDirectory = '%INSTALL_DIR%'; $s.Description = 'ProjectSync Desktop Widget'; $s.Save()"

echo  [4/4] Setting up auto-start...
powershell -Command "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut('%STARTUP_SHORTCUT%'); $s.TargetPath = '%EXE_PATH%'; $s.WorkingDirectory = '%INSTALL_DIR%'; $s.Description = 'ProjectSync'; $s.Save()"

echo.
echo  ══════════════════════════════════════════
echo    Installation complete!
echo  ══════════════════════════════════════════
echo.
echo    Install location: %INSTALL_DIR%
echo    Desktop shortcut: Created
echo    Start Menu:       Created
echo    Auto-start:       Enabled
echo.
echo  ══════════════════════════════════════════
echo.

set /p LAUNCH="  Launch ProjectSync now? (Y/n): "
if /i "%LAUNCH%"=="n" goto :end
start "" "%EXE_PATH%"
echo.
echo  ProjectSync is running! Check system tray.

:end
echo.
pause

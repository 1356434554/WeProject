@echo off
chcp 65001 >nul 2>nul
title ProjectSync Uninstaller

echo.
echo  Uninstalling ProjectSync...
echo.

set "INSTALL_DIR=%LOCALAPPDATA%\ProjectSync"
set "SHORTCUT=%APPDATA%\Microsoft\Windows\Start Menu\Programs\ProjectSync.lnk"
set "DESKTOP_SHORTCUT=%USERPROFILE%\Desktop\ProjectSync.lnk"
set "STARTUP_SHORTCUT=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\ProjectSync.lnk"

:: Kill running process
taskkill /f /im ProjectSync.exe >nul 2>nul

:: Remove files
if exist "%INSTALL_DIR%" rmdir /s /q "%INSTALL_DIR%"
if exist "%SHORTCUT%" del "%SHORTCUT%"
if exist "%DESKTOP_SHORTCUT%" del "%DESKTOP_SHORTCUT%"
if exist "%STARTUP_SHORTCUT%" del "%STARTUP_SHORTCUT%"

echo  Done! ProjectSync has been removed.
echo.
pause

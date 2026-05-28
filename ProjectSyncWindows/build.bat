@echo off
chcp 65001 >nul
echo ================================================
echo   ProjectSync Windows - Build
echo ================================================
echo.

where dotnet >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] .NET SDK not found
    echo Install from: https://dotnet.microsoft.com/download/dotnet/8.0
    pause
    exit /b 1
)

echo Building...
cd /d "%~dp0ProjectSync"
dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o "%~dp0publish"

if %errorlevel% equ 0 (
    echo.
    echo [OK] Build success!
    echo.
    echo Output: %~dp0publish\ProjectSync.exe
    echo.
) else (
    echo.
    echo [FAILED] Build failed
)

pause

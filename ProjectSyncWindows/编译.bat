@echo off
chcp 65001 >nul
echo ================================================
echo   ProjectSync Windows 版 - 一键编译
echo ================================================
echo.

:: 检查 dotnet
where dotnet >nul 2>&1
if %errorlevel% neq 0 (
    echo ❌ 未检测到 .NET SDK
    echo 请先安装: https://dotnet.microsoft.com/download/dotnet/8.0
    pause
    exit /b 1
)

echo 🔨 正在编译...
cd /d "%~dp0ProjectSync"
dotnet publish -c Release -r win-x64 --self-contained -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o "..\publish"

if %errorlevel% equ 0 (
    echo.
    echo ✅ 编译成功！
    echo.
    echo 安装包位置: %~dp0publish\ProjectSync.exe
    echo.
    echo 使用方式:
    echo   1. 双击 ProjectSync.exe 即可运行
    echo   2. 应用启动后右下角出现托盘图标，桌面右侧出现侧边栏
    echo   3. API 地址: http://localhost:9800/api/
    echo.
    echo 发给同事: 直接把 publish\ProjectSync.exe 发过去即可
    echo ================================================
) else (
    echo.
    echo ❌ 编译失败，请检查错误信息
)

pause

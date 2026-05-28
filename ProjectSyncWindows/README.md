# ProjectSync Windows 版

与 Mac 版完全相同的桌面协作同步组件，使用 WPF (.NET 8) 构建。

## 系统要求

- Windows 10 1809+ 或 Windows 11
- .NET 8 Runtime

## 编译

```powershell
cd ProjectSyncWindows\ProjectSync
dotnet build -c Release
```

## 运行

```powershell
dotnet run
# 或直接运行编译后的 exe
bin\Release\net8.0-windows\ProjectSync.exe
```

## 发布（单文件分发）

```powershell
dotnet publish -c Release -r win-x64 --self-contained -p:PublishSingleFile=true -o publish
```

生成 `publish/ProjectSync.exe`，单文件无需安装 .NET Runtime。

## 功能对照

| 功能 | Mac 版 | Windows 版 |
|------|--------|-----------|
| 半透明侧边栏 | ✅ NSPanel | ✅ WPF Window (AllowsTransparency) |
| 贴靠屏幕右侧 | ✅ | ✅ |
| 系统托盘图标 | ✅ NSStatusItem | ✅ NotifyIcon |
| 折叠/展开 | ✅ | ✅ |
| 关闭按钮 | ✅ | ✅ (隐藏到托盘) |
| 项目下拉菜单 | ✅ | ✅ ContextMenu |
| 邀请加入 | ✅ | ✅ |
| 需求列表/时间线/动态 | ✅ | ✅ |
| 全屏强提醒弹窗 | ✅ | ✅ (WindowState=Maximized) |
| 提醒调度器 | ✅ | ✅ Timer + 全项目扫描 |
| HTTP API (localhost:9800) | ✅ | ✅ HttpListener |
| WebSocket 同步 | ✅ | ✅ ClientWebSocket |

## API 接口

与 Mac 版完全相同，参考 `ProjectSync-API.md`：

```powershell
# 查看状态
curl http://localhost:9800/api/status

# 添加需求
curl -X POST http://localhost:9800/api/requirements -H "Content-Type: application/json" -d "{\"title\":\"测试\",\"assignee\":\"张三\"}"

# 全屏弹窗
curl -X POST http://localhost:9800/api/notify -H "Content-Type: application/json" -d "{\"title\":\"提醒\",\"message\":\"测试弹窗\",\"fullscreen\":true}"
```

## 项目结构

```
ProjectSync/
├── Models/Models.cs              # 数据模型 (Project, Milestone, Requirement)
├── Services/
│   ├── PersistenceManager.cs     # JSON 文件持久化
│   ├── CodeGenerator.cs          # 6位项目码生成
│   ├── SyncClient.cs             # WebSocket 客户端
│   ├── ApiServer.cs              # HTTP REST API (localhost:9800)
│   └── ReminderScheduler.cs      # 里程碑提醒调度
├── ViewModels/MainViewModel.cs   # 主视图模型
├── Views/
│   ├── SidebarWindow.xaml(.cs)   # 侧边栏主窗口
│   └── FullScreenAlertWindow.xaml(.cs) # 全屏强提醒
├── Properties/Settings.cs        # 用户设置
├── App.xaml(.cs)                 # 应用入口
└── ProjectSync.csproj            # 项目配置
```

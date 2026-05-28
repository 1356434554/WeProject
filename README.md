# WeProject

跨平台桌面协作组件 — 让产研测团队实时同步版本迭代进度。

![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Windows-blue)
![Version](https://img.shields.io/badge/version-1.8.0-green)

## 简介

WeProject 是一款常驻桌面的半透明侧边栏应用，通过云端服务器让所有设备实时同步项目进度。支持里程碑管理、需求看板、强提醒推送、AI Agent API 调用等功能。

## 功能特性

- **桌面侧边栏** — 半透明毛玻璃效果，不遮挡工作，随时可见进度
- **里程碑时间线** — 关键节点一目了然，自定义提前提醒
- **需求管理** — 创建/分配/跟踪需求，支持 P0-P3 优先级
- **强提醒系统** — 全屏弹窗，确保每条通知被阅读
- **多端同步** — Mac + Windows + 服务器，任何地方都能协作
- **Agent API** — 通过 HTTP 接口让 AI 自动操作需求

## 架构

```
┌──────────┐  ┌──────────┐  ┌──────────┐
│ Mac 客户端│  │ Win 客户端│  │ AI Agent │
│ SwiftUI  │  │ WPF/.NET │  │  curl    │
│ :9801    │  │ :9801    │  │          │
└─────┬────┘  └─────┬────┘  └─────┬────┘
      │             │              │
      └─────────────┼──────────────┘
                    │ HTTP + WebSocket
          ┌─────────┴─────────┐
          │  Cloud Server      │
          │  Node.js :9800     │
          └───────────────────┘
```

## 安装

### macOS

1. 下载 [WeProject-Mac.dmg](http://21.91.242.20:9800/download/WeProject-Mac.dmg)
2. 打开 DMG → 拖拽 `WeProject.app` 到 Applications
3. 首次打开如提示"已损坏"，执行：
   ```bash
   xattr -cr /Applications/WeProject.app
   ```

### Windows

1. 安装 [.NET 8 Desktop Runtime](https://dotnet.microsoft.com/download/dotnet/8.0)
2. 下载并解压 Windows 安装包
3. 双击 `ProjectSyncWindows.exe` 运行

### 从源码构建 (macOS)

```bash
cd ProjectSync
swift build -c release
```

## 使用

1. 启动后设置你的名字
2. 创建项目 或 输入项目码加入已有项目
3. 将项目码分享给队友
4. 在侧边栏中管理里程碑和需求

## API 接口

任何工具或 AI Agent 都可以通过 HTTP API 操作项目：

```bash
# 查看项目
curl http://21.91.242.20:9800/api/project/{CODE}

# 添加需求
curl -X POST http://21.91.242.20:9800/api/project/{CODE}/requirements \
  -H "Content-Type: application/json" \
  -d '{"title": "需求标题", "assignees": ["张三"], "priority": 1}'

# 添加里程碑
curl -X POST http://21.91.242.20:9800/api/project/{CODE}/milestones \
  -H "Content-Type: application/json" \
  -d '{"title": "v2.0 发布", "targetDate": "2026-06-15T00:00:00Z"}'

# 发送强提醒
curl -X POST http://21.91.242.20:9800/api/project/{CODE}/notify \
  -H "Content-Type: application/json" \
  -d '{"title": "紧急", "message": "请立即查看", "fullscreen": true}'
```

完整 API 文档见 [API 接口文档](docs/API.md)。

## 项目结构

```
├── ProjectSync/              # macOS 客户端 (SwiftUI + AppKit)
│   ├── App/                  # AppDelegate 入口
│   ├── Models/               # 数据模型
│   ├── Services/             # 网络同步/API/提醒
│   ├── ViewModels/           # 状态管理
│   ├── Views/                # UI 视图
│   └── Utilities/            # FloatingPanel 等工具
├── ProjectSyncWindows/       # Windows 客户端 (WPF/.NET 8)
├── ProjectSyncServer-Node/   # 服务器 (Node.js)
└── docs/                     # 文档
```

## 技术栈

| 组件 | 技术 |
|------|------|
| macOS 客户端 | Swift 5.9 / SwiftUI / AppKit / NIO |
| Windows 客户端 | C# / .NET 8 / WPF |
| 服务器 | Node.js / ws (WebSocket) |
| 同步协议 | WebSocket + HTTP REST |
| 冲突解决 | Lamport 时间戳 (LWW) |

## 版本历史

### v1.8.0 (2026-05-28)
- 修复关闭后无法重新唤起窗口
- 修复 WebSocket 重连循环导致通知刷屏
- 应用列表中正常显示
- DMG 拖拽安装
- 客户端 ping 保活

### v1.7.0
- 品牌升级 ProjectSync → WeProject
- 一键更新功能
- 服务器持久化成员列表

### v1.6.0
- 架构切换：P2P → 云端服务器
- 断线自动重连
- Agent API 服务指南

### v1.5.0
- 全屏强提醒弹窗
- 多人负责人
- 里程碑提醒设置

## License

MIT

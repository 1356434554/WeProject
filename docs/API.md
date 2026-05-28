# WeProject API 接口文档

## 服务器地址

```
http://{YOUR_SERVER}:9800
```

所有设备、所有网络均可访问。

---

## 接口列表

### 系统

| Method | Path | 说明 |
|--------|------|------|
| GET | `/api/status` | 服务器状态 |
| GET | `/api/version` | 客户端最新版本信息 |
| GET | `/api/projects` | 所有项目列表 |

### 项目

| Method | Path | 说明 |
|--------|------|------|
| GET | `/api/project/{CODE}` | 获取项目详情 |
| POST | `/api/project` | 创建新项目 |

### 需求

| Method | Path | 说明 |
|--------|------|------|
| POST | `/api/project/{CODE}/requirements` | 添加需求 |
| PATCH | `/api/project/{CODE}/requirements/{ID}` | 更新需求 |
| DELETE | `/api/project/{CODE}/requirements/{ID}` | 删除需求 |

### 里程碑

| Method | Path | 说明 |
|--------|------|------|
| POST | `/api/project/{CODE}/milestones` | 添加里程碑 |

### 通知

| Method | Path | 说明 |
|--------|------|------|
| POST | `/api/project/{CODE}/notify` | 发送通知给项目内所有人 |

---

## 详细说明

### GET /api/status

```bash
curl http://{YOUR_SERVER}:9800/api/status
```

响应：
```json
{
  "server": "WeProject Server",
  "version": "2.1",
  "projects": 3,
  "connections": 2,
  "uptime": "3600s"
}
```

---

### GET /api/project/{CODE}

```bash
curl http://{YOUR_SERVER}:9800/api/project/ABC123
```

响应：
```json
{
  "id": "uuid",
  "name": "项目名",
  "code": "ABC123",
  "milestones": [...],
  "requirements": [...],
  "members": ["张三", "李四"],
  "onlinePeers": ["张三"]
}
```

---

### POST /api/project

```bash
curl -X POST http://{YOUR_SERVER}:9800/api/project \
  -H "Content-Type: application/json" \
  -d '{"name": "我的项目", "code": "XYZ789"}'
```

---

### POST /api/project/{CODE}/requirements

```bash
curl -X POST http://{YOUR_SERVER}:9800/api/project/ABC123/requirements \
  -H "Content-Type: application/json" \
  -d '{
    "title": "登录功能开发",
    "description": "实现手机号+验证码登录",
    "assignees": ["张三", "李四"],
    "createdBy": "王五",
    "priority": 1
  }'
```

参数：
| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| title | string | ✅ | 需求标题 |
| description | string | | 需求描述 |
| assignees | string[] | | 负责人列表 |
| createdBy | string | | 创建者 |
| priority | number | | 0=P0, 1=P1, 2=P2(默认), 3=P3 |
| milestoneId | string | | 关联的里程碑 ID |

---

### PATCH /api/project/{CODE}/requirements/{ID}

```bash
curl -X PATCH http://{YOUR_SERVER}:9800/api/project/ABC123/requirements/uuid-here \
  -H "Content-Type: application/json" \
  -d '{"status": "completed"}'
```

可更新字段：
| 字段 | 说明 |
|------|------|
| status | `todo` / `developing` / `testing` / `completed` |
| title | 需求标题 |
| description | 需求描述 |
| assignees | 负责人列表 |

---

### DELETE /api/project/{CODE}/requirements/{ID}

```bash
curl -X DELETE http://{YOUR_SERVER}:9800/api/project/ABC123/requirements/uuid-here
```

---

### POST /api/project/{CODE}/milestones

```bash
curl -X POST http://{YOUR_SERVER}:9800/api/project/ABC123/milestones \
  -H "Content-Type: application/json" \
  -d '{
    "title": "v2.0 发布",
    "targetDate": "2026-06-15T00:00:00Z",
    "reminderDays": [7, 3, 1],
    "reminderTime": "09:00"
  }'
```

参数：
| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| title | string | ✅ | 里程碑名称 |
| targetDate | ISO8601 | | 截止日期（默认 7 天后） |
| reminderDays | number[] | | 提前几天提醒（默认 [3,2,1]） |
| reminderTime | string | | 提醒时间（默认 "16:00"） |

---

### POST /api/project/{CODE}/notify

```bash
curl -X POST http://{YOUR_SERVER}:9800/api/project/ABC123/notify \
  -H "Content-Type: application/json" \
  -d '{
    "title": "紧急通知",
    "message": "请所有人立即查看需求变更",
    "fullscreen": true
  }'
```

参数：
| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| title | string | | 通知标题 |
| message | string | ✅ | 通知内容 |
| fullscreen | boolean | | true=全屏强提醒, false=Toast |

---

## 枚举值

| 类型 | 可选值 |
|------|--------|
| 需求状态 | `todo` / `developing` / `testing` / `completed` |
| 里程碑状态 | `upcoming` / `in_progress` / `completed` / `delayed` |
| 优先级 | `0`=P0(最高) / `1`=P1 / `2`=P2 / `3`=P3(最低) |

---

## WebSocket

```
ws://{YOUR_SERVER}:9800/ws
```

连接后发送 hello：
```json
{
  "peerId": "unique-id",
  "projectCode": "ABC123",
  "displayName": "张三"
}
```

服务器推送消息类型：
- `fullSync` — 全量项目数据
- `refresh` — 数据变更通知（需重新拉取）
- `notification` — 通知消息
- `peerJoined` — 有人上线
- `peerLeft` — 有人离线

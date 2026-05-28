const http = require('http');
const { WebSocketServer } = require('ws');
const fs = require('fs');
const path = require('path');

// === 配置 ===
const PORT = 9800;
const DATA_DIR = path.join(__dirname, 'data');
if (!fs.existsSync(DATA_DIR)) fs.mkdirSync(DATA_DIR, { recursive: true });

// === 数据存储 ===
const projects = new Map(); // code -> project

function loadProjects() {
    const files = fs.readdirSync(DATA_DIR).filter(f => f.endsWith('.json'));
    for (const file of files) {
        try {
            const data = JSON.parse(fs.readFileSync(path.join(DATA_DIR, file), 'utf8'));
            projects.set(data.code, data);
        } catch (e) {}
    }
    console.log(`[Store] Loaded ${projects.size} projects`);
}

function saveProject(project) {
    projects.set(project.code, project);
    fs.writeFileSync(
        path.join(DATA_DIR, `${project.code}.json`),
        JSON.stringify(project, null, 2)
    );
}

loadProjects();

// === WebSocket 连接管理 ===
const peers = new Map(); // peerId -> { ws, projectCode, displayName }

function broadcast(projectCode, message, exceptPeerId = null) {
    const msg = typeof message === 'string' ? message : JSON.stringify(message);
    for (const [id, peer] of peers) {
        if (peer.projectCode === projectCode && id !== exceptPeerId) {
            try { peer.ws.send(msg); } catch (e) {}
        }
    }
}

function getPeersInProject(code) {
    return [...peers.values()].filter(p => p.projectCode === code);
}

// === HTTP API ===
const server = http.createServer((req, res) => {
    // CORS
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

    if (req.method === 'OPTIONS') { res.writeHead(200); res.end(); return; }

    let body = '';
    req.on('data', chunk => body += chunk);
    req.on('end', () => {
        const url = req.url.split('?')[0];
        const method = req.method;
        let json = null;
        try { if (body) json = JSON.parse(body); } catch (e) {}

        const result = handleAPI(method, url, json);
        res.writeHead(result.status, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify(result.body, null, 2));
    });
});

function handleAPI(method, url, json) {
    // GET /api/status
    if (method === 'GET' && url === '/api/status') {
        return ok({
            server: 'ProjectSyncServer',
            version: '2.0',
            projects: projects.size,
            connections: peers.size,
            uptime: Math.floor(process.uptime()) + 's'
        });
    }

    // GET /api/projects
    if (method === 'GET' && url === '/api/projects') {
        const list = [...projects.values()].map(p => ({
            code: p.code, name: p.name,
            requirements: p.requirements?.length || 0,
            milestones: p.milestones?.length || 0,
            peers: getPeersInProject(p.code).length
        }));
        return ok(list);
    }

    // GET /api/project/:code
    if (method === 'GET' && url.match(/^\/api\/project\/[A-Z0-9]+$/)) {
        const code = url.split('/').pop();
        const project = projects.get(code);
        if (!project) return error('项目不存在', 404);
        return ok({ ...project, onlinePeers: getPeersInProject(code).map(p => p.displayName) });
    }

    // POST /api/project — 创建项目
    if (method === 'POST' && url === '/api/project') {
        if (!json?.name || !json?.code) return error('需要 name 和 code');
        const project = {
            id: crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36),
            name: json.name,
            code: json.code,
            milestones: [],
            requirements: [],
            createdAt: new Date().toISOString(),
            version: 1
        };
        saveProject(project);
        return ok({ message: `项目已创建: ${json.name} [${json.code}]`, project });
    }

    // POST /api/project/:code/requirements — 添加需求
    if (method === 'POST' && url.match(/^\/api\/project\/[A-Z0-9]+\/requirements$/)) {
        const code = url.split('/')[3];
        const project = projects.get(code);
        if (!project) return error('项目不存在', 404);
        if (!json?.title) return error('需要 title');

        const req = {
            id: crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36),
            title: json.title,
            description: json.description || '',
            assignees: json.assignees || (json.assignee ? [json.assignee] : []),
            createdBy: json.createdBy || '',
            status: 'todo',
            priority: json.priority ?? 2,
            milestoneId: json.milestoneId || null,
            createdAt: new Date().toISOString()
        };
        project.requirements.push(req);
        saveProject(project);

        // 广播给在线的人
        broadcast(code, { type: 'refresh', projectCode: code, action: 'newRequirement', data: req });

        return ok({ message: `需求已创建: ${req.title}`, requirement: req });
    }

    // POST /api/project/:code/milestones — 添加里程碑
    if (method === 'POST' && url.match(/^\/api\/project\/[A-Z0-9]+\/milestones$/)) {
        const code = url.split('/')[3];
        const project = projects.get(code);
        if (!project) return error('项目不存在', 404);
        if (!json?.title) return error('需要 title');

        const ms = {
            id: crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36),
            title: json.title,
            targetDate: json.targetDate || new Date(Date.now() + 7*86400000).toISOString(),
            status: 'upcoming',
            sortOrder: project.milestones.length,
            reminderDays: json.reminderDays || [3, 2, 1],
            reminderTime: json.reminderTime || '16:00'
        };
        project.milestones.push(ms);
        saveProject(project);

        broadcast(code, { type: 'refresh', projectCode: code, action: 'newMilestone', data: ms });

        return ok({ message: `里程碑已创建: ${ms.title}`, milestone: ms });
    }

    // PATCH /api/project/:code/requirements/:id
    if (method === 'PATCH' && url.match(/^\/api\/project\/[A-Z0-9]+\/requirements\/.+$/)) {
        const parts = url.split('/');
        const code = parts[3];
        const id = parts[5];
        const project = projects.get(code);
        if (!project) return error('项目不存在', 404);

        const req = project.requirements.find(r => r.id === id);
        if (!req) return error('需求不存在', 404);

        if (json?.status) req.status = json.status;
        if (json?.assignee) req.assignees = [json.assignee];
        if (json?.assignees) req.assignees = json.assignees;
        if (json?.title) req.title = json.title;
        if (json?.description !== undefined) req.description = json.description;

        saveProject(project);
        broadcast(code, { type: 'refresh', projectCode: code, action: 'updateRequirement', data: req });

        return ok({ message: '已更新', requirement: req });
    }

    // DELETE /api/project/:code/requirements/:id
    if (method === 'DELETE' && url.match(/^\/api\/project\/[A-Z0-9]+\/requirements\/.+$/)) {
        const parts = url.split('/');
        const code = parts[3];
        const id = parts[5];
        const project = projects.get(code);
        if (!project) return error('项目不存在', 404);

        project.requirements = project.requirements.filter(r => r.id !== id);
        saveProject(project);
        broadcast(code, { type: 'refresh', projectCode: code, action: 'deleteRequirement', id });

        return ok({ message: '已删除' });
    }

    // POST /api/project/:code/notify — 发送通知给项目内所有人
    if (method === 'POST' && url.match(/^\/api\/project\/[A-Z0-9]+\/notify$/)) {
        const code = url.split('/')[3];
        if (!json?.message) return error('需要 message');

        const notification = {
            type: 'notification',
            projectCode: code,
            title: json.title || 'ProjectSync',
            message: json.message,
            fullscreen: json.fullscreen || false,
            timestamp: new Date().toISOString()
        };
        broadcast(code, notification);

        return ok({ message: `通知已发送给 ${getPeersInProject(code).length} 人` });
    }

    return error(`Not found: ${method} ${url}`, 404);
}

function ok(body) { return { status: 200, body }; }
function error(msg, status = 400) { return { status, body: { error: msg } }; }

// === WebSocket ===
const wss = new WebSocketServer({ server, path: '/ws' });

wss.on('connection', (ws) => {
    let peerId = null;
    let projectCode = null;

    ws.on('message', (data) => {
        try {
            const msg = JSON.parse(data.toString());

            // 握手
            if (msg.peerId && msg.projectCode) {
                peerId = msg.peerId;
                projectCode = msg.projectCode;
                const displayName = msg.displayName || 'Unknown';

                peers.set(peerId, { ws, projectCode, displayName });
                console.log(`[WS] ${displayName} (${peerId}) joined ${projectCode} — ${getPeersInProject(projectCode).length} online`);

                // 发送全量项目数据
                const project = projects.get(projectCode);
                if (project) {
                    ws.send(JSON.stringify({ type: 'fullSync', project }));
                }

                // 通知其他人
                broadcast(projectCode, {
                    type: 'peerJoined',
                    peerId,
                    displayName,
                    online: getPeersInProject(projectCode).length
                }, peerId);

                return;
            }

            // 其他消息：透传给同项目的所有人
            if (projectCode) {
                broadcast(projectCode, data.toString(), peerId);
            }
        } catch (e) {}
    });

    ws.on('close', () => {
        if (peerId) {
            const peer = peers.get(peerId);
            peers.delete(peerId);
            if (peer) {
                console.log(`[WS] ${peer.displayName} disconnected — ${getPeersInProject(projectCode).length} remain`);
                broadcast(projectCode, {
                    type: 'peerLeft',
                    peerId,
                    displayName: peer.displayName,
                    online: getPeersInProject(projectCode).length
                });
            }
        }
    });

    // 心跳
    ws.isAlive = true;
    ws.on('pong', () => { ws.isAlive = true; });
});

// 心跳检测 (30s)
setInterval(() => {
    wss.clients.forEach(ws => {
        if (!ws.isAlive) return ws.terminate();
        ws.isAlive = false;
        ws.ping();
    });
}, 30000);

// === 启动 ===
server.listen(PORT, '0.0.0.0', () => {
    console.log('');
    console.log('╔══════════════════════════════════════════╗');
    console.log('║     ProjectSync Server v2.0              ║');
    console.log('╠══════════════════════════════════════════╣');
    console.log(`║  HTTP API:  http://0.0.0.0:${PORT}/api/       ║`);
    console.log(`║  WebSocket: ws://0.0.0.0:${PORT}/ws           ║`);
    console.log('╚══════════════════════════════════════════╝');
    console.log('');
});

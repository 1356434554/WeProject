using System;
using System.IO;
using System.Net;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using ProjectSync.Models;
using ProjectSync.ViewModels;

namespace ProjectSync.Services;

/// <summary>
/// 本地 HTTP API 服务器 (localhost:9800)
/// 与 Mac 版完全相同的接口
/// </summary>
public class ApiServer
{
    private HttpListener? _listener;
    private CancellationTokenSource? _cts;
    private readonly MainViewModel _vm;
    private readonly int _port;

    public ApiServer(MainViewModel vm, int port = 9800)
    {
        _vm = vm;
        _port = port;
    }

    public void Start()
    {
        _cts = new CancellationTokenSource();
        _listener = new HttpListener();
        _listener.Prefixes.Add($"http://localhost:{_port}/");
        _listener.Start();
        Console.WriteLine($"[APIServer] HTTP API 已启动: http://localhost:{_port}/api/");

        Task.Run(async () =>
        {
            while (!_cts.IsCancellationRequested)
            {
                try
                {
                    var context = await _listener.GetContextAsync();
                    _ = HandleRequestAsync(context);
                }
                catch { }
            }
        });
    }

    public void Stop()
    {
        _cts?.Cancel();
        _listener?.Stop();
    }

    private async Task HandleRequestAsync(HttpListenerContext context)
    {
        var req = context.Request;
        var resp = context.Response;

        // CORS
        resp.Headers.Add("Access-Control-Allow-Origin", "*");
        resp.Headers.Add("Access-Control-Allow-Methods", "GET, POST, PATCH, DELETE, OPTIONS");
        resp.Headers.Add("Access-Control-Allow-Headers", "Content-Type");

        if (req.HttpMethod == "OPTIONS")
        {
            resp.StatusCode = 200;
            resp.Close();
            return;
        }

        string body = "";
        if (req.HasEntityBody)
        {
            using var reader = new StreamReader(req.InputStream);
            body = await reader.ReadToEndAsync();
        }

        var path = req.Url?.AbsolutePath ?? "";
        var method = req.HttpMethod;
        var (status, responseBody) = await RouteAsync(method, path, body);

        resp.StatusCode = status;
        resp.ContentType = "application/json; charset=utf-8";
        var bytes = Encoding.UTF8.GetBytes(responseBody);
        await resp.OutputStream.WriteAsync(bytes);
        resp.Close();
    }

    private Task<(int, string)> RouteAsync(string method, string path, string body)
    {
        return Task.Run(() =>
        {
            var options = new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase, WriteIndented = true };

            switch (method, path)
            {
                case ("GET", "/api/status"):
                    var status = new
                    {
                        hasProject = _vm.CurrentProject != null,
                        projectName = _vm.CurrentProject?.Name ?? "",
                        projectCode = _vm.CurrentProject?.Code ?? "",
                        isConnected = _vm.IsConnected,
                        connectedPeers = _vm.ConnectedPeers,
                        overallProgress = _vm.CurrentProject?.Progress ?? 0,
                        apiPort = _port
                    };
                    return (200, JsonSerializer.Serialize(status, options));

                case ("GET", "/api/project"):
                    if (_vm.CurrentProject == null) return (404, Error("没有当前项目"));
                    return (200, JsonSerializer.Serialize(_vm.CurrentProject, options));

                case ("GET", "/api/requirements"):
                    var reqs = _vm.CurrentProject?.Requirements ?? new();
                    return (200, JsonSerializer.Serialize(reqs, options));

                case ("POST", "/api/requirements"):
                    return CreateRequirement(body, options);

                case ("GET", "/api/milestones"):
                    var ms = _vm.CurrentProject?.Milestones ?? new();
                    return (200, JsonSerializer.Serialize(ms, options));

                case ("POST", "/api/milestones"):
                    return CreateMilestone(body, options);

                case ("POST", "/api/notify"):
                    return SendNotify(body);

                default:
                    // PATCH/DELETE with ID
                    if (path.StartsWith("/api/requirements/") && method == "PATCH")
                        return UpdateRequirement(path.Replace("/api/requirements/", ""), body);
                    if (path.StartsWith("/api/requirements/") && method == "DELETE")
                        return DeleteRequirement(path.Replace("/api/requirements/", ""));
                    if (path.StartsWith("/api/milestones/") && method == "PATCH")
                        return UpdateMilestone(path.Replace("/api/milestones/", ""), body);
                    return (404, Error($"Not found: {method} {path}"));
            }
        });
    }

    private (int, string) CreateRequirement(string body, JsonSerializerOptions options)
    {
        var json = JsonDocument.Parse(body).RootElement;
        if (!json.TryGetProperty("title", out var titleEl)) return (400, Error("需要 title"));

        var req = new Requirement
        {
            Title = titleEl.GetString() ?? "",
            Description = json.TryGetProperty("description", out var d) ? d.GetString() ?? "" : "",
            Assignee = json.TryGetProperty("assignee", out var a) ? a.GetString() ?? "" : "",
            Priority = json.TryGetProperty("priority", out var p) ? p.GetInt32() : 2,
        };

        App.Current.Dispatcher.Invoke(() => _vm.AddRequirement(req));
        return (200, Ok($"需求已创建: {req.Title}"));
    }

    private (int, string) CreateMilestone(string body, JsonSerializerOptions options)
    {
        var json = JsonDocument.Parse(body).RootElement;
        if (!json.TryGetProperty("title", out var titleEl)) return (400, Error("需要 title"));

        var ms = new Milestone
        {
            Title = titleEl.GetString() ?? "",
        };

        if (json.TryGetProperty("targetDate", out var dateEl))
            ms.TargetDate = DateTime.Parse(dateEl.GetString() ?? "");
        if (json.TryGetProperty("reminderDays", out var daysEl))
            ms.ReminderDays = JsonSerializer.Deserialize<System.Collections.Generic.List<int>>(daysEl.GetRawText()) ?? new() { 3, 2, 1 };
        if (json.TryGetProperty("reminderTime", out var timeEl))
            ms.ReminderTime = timeEl.GetString() ?? "16:00";

        App.Current.Dispatcher.Invoke(() => _vm.AddMilestone(ms));
        return (200, Ok($"里程碑已创建: {ms.Title}，提醒: 截止前[{string.Join(",", ms.ReminderDays)}]天，每天{ms.ReminderTime}"));
    }

    private (int, string) UpdateRequirement(string id, string body)
    {
        if (!Guid.TryParse(id, out var guid)) return (400, Error("无效 ID"));
        var json = JsonDocument.Parse(body).RootElement;

        if (json.TryGetProperty("status", out var s))
        {
            App.Current.Dispatcher.Invoke(() => _vm.UpdateRequirementStatus(guid, s.GetString()!));
            return (200, Ok("状态已更新"));
        }
        if (json.TryGetProperty("assignee", out var a))
        {
            App.Current.Dispatcher.Invoke(() => _vm.UpdateRequirementAssignee(guid, a.GetString()!));
            return (200, Ok("负责人已更新"));
        }
        return (400, Error("需要 status 或 assignee"));
    }

    private (int, string) DeleteRequirement(string id)
    {
        if (!Guid.TryParse(id, out var guid)) return (400, Error("无效 ID"));
        App.Current.Dispatcher.Invoke(() => _vm.DeleteRequirement(guid));
        return (200, Ok("已删除"));
    }

    private (int, string) UpdateMilestone(string id, string body)
    {
        if (!Guid.TryParse(id, out var guid)) return (400, Error("无效 ID"));
        var json = JsonDocument.Parse(body).RootElement;

        if (json.TryGetProperty("status", out var s))
        {
            App.Current.Dispatcher.Invoke(() => _vm.UpdateMilestoneStatus(guid, s.GetString()!));
            return (200, Ok("状态已更新"));
        }
        if (json.TryGetProperty("targetDate", out var d))
        {
            App.Current.Dispatcher.Invoke(() => _vm.UpdateMilestoneDate(guid, DateTime.Parse(d.GetString()!)));
            return (200, Ok("日期已更新"));
        }
        return (400, Error("需要 status 或 targetDate"));
    }

    private (int, string) SendNotify(string body)
    {
        var json = JsonDocument.Parse(body).RootElement;
        if (!json.TryGetProperty("message", out var msgEl)) return (400, Error("需要 message"));

        var message = msgEl.GetString() ?? "";
        var title = json.TryGetProperty("title", out var t) ? t.GetString() ?? "ProjectSync" : "ProjectSync";
        var fullscreen = json.TryGetProperty("fullscreen", out var f) && f.GetBoolean();

        App.Current.Dispatcher.Invoke(() =>
        {
            if (fullscreen)
                _vm.ShowFullScreenAlert(title, message);
            else
                _vm.ShowToast(message);
        });

        return (200, Ok($"通知已发送: {message}"));
    }

    private string Error(string msg) => $"{{\"error\":\"{msg}\"}}";
    private string Ok(string msg) => $"{{\"status\":\"ok\",\"message\":\"{msg}\"}}";
}

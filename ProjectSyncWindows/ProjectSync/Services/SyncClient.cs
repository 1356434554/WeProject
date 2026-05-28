using System;
using System.Net;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using ProjectSync.Models;

namespace ProjectSync.Services;

/// <summary>
/// WebSocket 客户端 — 连接到中心服务器同步数据
/// </summary>
public class SyncClient : IDisposable
{
    private ClientWebSocket? _ws;
    private CancellationTokenSource? _cts;
    private readonly string _serverUrl;

    public bool IsConnected => _ws?.State == WebSocketState.Open;
    public event Action<string>? OnMessage;
    public event Action? OnConnected;
    public event Action? OnDisconnected;

    public SyncClient(string serverUrl)
    {
        _serverUrl = serverUrl;
    }

    public async Task ConnectAsync(string projectCode, string peerId, string displayName)
    {
        _cts = new CancellationTokenSource();
        _ws = new ClientWebSocket();

        try
        {
            var uri = new Uri($"ws://{_serverUrl}/ws");
            await _ws.ConnectAsync(uri, _cts.Token);
            OnConnected?.Invoke();

            // 发送 hello
            var hello = JsonSerializer.Serialize(new
            {
                peerId,
                projectCode,
                displayName
            });
            await SendAsync(hello);

            // 开始接收循环
            _ = ReceiveLoopAsync();
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[SyncClient] 连接失败: {ex.Message}");
            OnDisconnected?.Invoke();
        }
    }

    public async Task SendAsync(string message)
    {
        if (_ws?.State != WebSocketState.Open) return;
        var bytes = Encoding.UTF8.GetBytes(message);
        await _ws.SendAsync(bytes, WebSocketMessageType.Text, true, _cts!.Token);
    }

    private async Task ReceiveLoopAsync()
    {
        var buffer = new byte[8192];
        try
        {
            while (_ws?.State == WebSocketState.Open && !_cts!.IsCancellationRequested)
            {
                var result = await _ws.ReceiveAsync(buffer, _cts.Token);
                if (result.MessageType == WebSocketMessageType.Close)
                {
                    OnDisconnected?.Invoke();
                    break;
                }
                var text = Encoding.UTF8.GetString(buffer, 0, result.Count);
                OnMessage?.Invoke(text);
            }
        }
        catch
        {
            OnDisconnected?.Invoke();
        }
    }

    public async Task DisconnectAsync()
    {
        _cts?.Cancel();
        if (_ws?.State == WebSocketState.Open)
        {
            await _ws.CloseAsync(WebSocketCloseStatus.NormalClosure, "", CancellationToken.None);
        }
        OnDisconnected?.Invoke();
    }

    public void Dispose()
    {
        _cts?.Cancel();
        _ws?.Dispose();
    }
}

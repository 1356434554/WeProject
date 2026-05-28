using System;
using System.Windows;
using System.Windows.Threading;
using ProjectSync.Services;
using ProjectSync.ViewModels;
using ProjectSync.Views;

namespace ProjectSync;

public partial class App : Application
{
    private MainViewModel _vm = null!;
    private ApiServer? _apiServer;
    private ReminderScheduler? _reminderScheduler;
    private SidebarWindow? _sidebar;
    private System.Windows.Forms.NotifyIcon? _trayIcon;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        // 全局异常处理（防止静默崩溃）
        DispatcherUnhandledException += OnUnhandledException;
        AppDomain.CurrentDomain.UnhandledException += (_, args) =>
        {
            MessageBox.Show($"Fatal Error: {args.ExceptionObject}", "ProjectSync Error");
        };

        try
        {
            _vm = new MainViewModel();

            // 全屏弹窗事件
            _vm.FullScreenAlertRequested += (title, msg) =>
            {
                Dispatcher.Invoke(() =>
                {
                    var alert = new FullScreenAlertWindow(title, msg);
                    alert.Show();
                });
            };

            // 启动侧边栏
            _sidebar = new SidebarWindow(_vm);
            _sidebar.Show();

            // 启动 HTTP API
            try
            {
                _apiServer = new ApiServer(_vm, 9800);
                _apiServer.Start();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"API Server failed: {ex.Message}");
            }

            // 启动提醒调度器
            _reminderScheduler = new ReminderScheduler(_vm);
            _reminderScheduler.Start();

            // 系统托盘图标
            SetupTrayIcon();
        }
        catch (Exception ex)
        {
            MessageBox.Show($"启动失败:\n{ex.Message}\n\n{ex.StackTrace}", "ProjectSync Error");
            Shutdown();
        }
    }

    private void OnUnhandledException(object sender, DispatcherUnhandledExceptionEventArgs e)
    {
        MessageBox.Show($"Error: {e.Exception.Message}\n\n{e.Exception.StackTrace}", "ProjectSync Error");
        e.Handled = true;
    }

    private void SetupTrayIcon()
    {
        _trayIcon = new System.Windows.Forms.NotifyIcon
        {
            Text = "ProjectSync",
            Visible = true,
            Icon = System.Drawing.SystemIcons.Application
        };

        var menu = new System.Windows.Forms.ContextMenuStrip();
        menu.Items.Add("显示/隐藏", null, (_, _) =>
        {
            Dispatcher.Invoke(() =>
            {
                if (_sidebar?.IsVisible == true) _sidebar.Hide();
                else _sidebar?.Show();
            });
        });
        menu.Items.Add(new System.Windows.Forms.ToolStripSeparator());
        menu.Items.Add("退出", null, (_, _) =>
        {
            Dispatcher.Invoke(() =>
            {
                _trayIcon!.Visible = false;
                _apiServer?.Stop();
                _reminderScheduler?.Stop();
                Shutdown();
            });
        });

        _trayIcon.ContextMenuStrip = menu;
        _trayIcon.DoubleClick += (_, _) =>
        {
            Dispatcher.Invoke(() => _sidebar?.Show());
        };
    }

    protected override void OnExit(ExitEventArgs e)
    {
        _trayIcon?.Dispose();
        _apiServer?.Stop();
        _reminderScheduler?.Stop();
        base.OnExit(e);
    }
}

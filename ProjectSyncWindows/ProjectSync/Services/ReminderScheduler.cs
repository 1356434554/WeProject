using System;
using System.Linq;
using System.Timers;
using System.Windows;
using ProjectSync.Models;
using ProjectSync.ViewModels;

namespace ProjectSync.Services;

/// <summary>
/// 提醒调度器 — 每分钟检查所有本地项目的里程碑
/// 与 Mac 版 ReminderScheduler 完全相同的逻辑
/// </summary>
public class ReminderScheduler
{
    private Timer? _timer;
    private readonly MainViewModel _vm;

    public ReminderScheduler(MainViewModel vm)
    {
        _vm = vm;
    }

    public void Start()
    {
        _timer = new Timer(60_000); // 每 60 秒
        _timer.Elapsed += (_, _) => Check();
        _timer.Start();
        Check(); // 立即检查一次
        Console.WriteLine("[ReminderScheduler] 已启动");
    }

    public void Stop()
    {
        _timer?.Stop();
        _timer?.Dispose();
    }

    private void Check()
    {
        var allProjects = PersistenceManager.Shared.ListProjects();
        foreach (var project in allProjects)
        {
            CheckProject(project);
        }
    }

    private void CheckProject(Project project)
    {
        var now = DateTime.Now;
        var today = now.ToString("yyyy-MM-dd");
        var hasChanges = false;

        for (int i = 0; i < project.Milestones.Count; i++)
        {
            var ms = project.Milestones[i];
            if (ms.Status == "completed") continue;

            var daysLeft = (ms.TargetDate.Date - now.Date).Days;

            foreach (var reminderDay in ms.ReminderDays)
            {
                if (daysLeft == reminderDay && IsTimeToRemind(now, ms.ReminderTime))
                {
                    var key = $"{reminderDay}天_{today}";
                    if (!ms.SentReminders.Contains(key))
                    {
                        Application.Current?.Dispatcher?.Invoke(() =>
                        {
                            _vm.ShowFullScreenAlert(
                                "⏰ 里程碑即将到期",
                                $"【{project.Name}】\n「{ms.Title}」还有 {reminderDay} 天截止\n截止日期: {ms.TargetDate:M月d日}");
                        });
                        ms.SentReminders.Add(key);
                        hasChanges = true;
                    }
                }
            }

            if (daysLeft < 0 && ms.Status != "delayed")
            {
                project.Milestones[i].Status = "delayed";
                var overdueKey = $"超期_{today}";
                if (!ms.SentReminders.Contains(overdueKey))
                {
                    Application.Current?.Dispatcher?.Invoke(() =>
                    {
                        _vm.ShowFullScreenAlert(
                            "🚨 里程碑已超期",
                            $"【{project.Name}】\n「{ms.Title}」已超期 {-daysLeft} 天！");
                    });
                    ms.SentReminders.Add(overdueKey);
                }
                hasChanges = true;
            }
        }

        if (hasChanges)
        {
            PersistenceManager.Shared.Save(project);
        }
    }

    private bool IsTimeToRemind(DateTime now, string reminderTime)
    {
        var parts = reminderTime.Split(':');
        if (parts.Length != 2) return false;
        return now.Hour == int.Parse(parts[0]) && now.Minute == int.Parse(parts[1]);
    }
}

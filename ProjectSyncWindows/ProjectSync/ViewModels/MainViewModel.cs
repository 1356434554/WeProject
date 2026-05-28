using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Windows;
using ProjectSync.Models;
using ProjectSync.Services;

namespace ProjectSync.ViewModels;

/// <summary>
/// 主视图模型 — 与 Mac 版 ProjectViewModel 完全对应
/// </summary>
public class MainViewModel : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;

    // MARK: - 状态

    private Project? _currentProject;
    public Project? CurrentProject
    {
        get => _currentProject;
        set { _currentProject = value; OnPropertyChanged(); OnPropertyChanged(nameof(HasProject)); }
    }

    public bool HasProject => CurrentProject != null;

    private bool _isConnected;
    public bool IsConnected
    {
        get => _isConnected;
        set { _isConnected = value; OnPropertyChanged(); }
    }

    private int _connectedPeers;
    public int ConnectedPeers
    {
        get => _connectedPeers;
        set { _connectedPeers = value; OnPropertyChanged(); }
    }

    private bool _isExpanded = true;
    public bool IsExpanded
    {
        get => _isExpanded;
        set { _isExpanded = value; OnPropertyChanged(); }
    }

    public string UserDisplayName
    {
        get => Properties.Settings.Default.UserDisplayName ?? "";
        set { Properties.Settings.Default.UserDisplayName = value; Properties.Settings.Default.Save(); }
    }

    // MARK: - 项目操作

    public void CreateProject(string name)
    {
        var code = CodeGenerator.Generate();
        var project = new Project { Name = name, Code = code };
        CurrentProject = project;
        PersistenceManager.Shared.Save(project);
    }

    public void JoinProject(string code, string displayName)
    {
        UserDisplayName = displayName;
        // TODO: 连接服务器同步
    }

    public void LeaveProject()
    {
        CurrentProject = null;
    }

    public void SwitchToProject(Project project)
    {
        CurrentProject = project;
        PersistenceManager.Shared.Save(project);
    }

    // MARK: - 里程碑操作

    public void AddMilestone(Milestone milestone)
    {
        if (CurrentProject == null) return;
        milestone.SortOrder = CurrentProject.Milestones.Count;
        CurrentProject.Milestones.Add(milestone);
        Save();
        OnPropertyChanged(nameof(CurrentProject));
    }

    public void UpdateMilestoneStatus(Guid id, string status)
    {
        var ms = CurrentProject?.Milestones.FirstOrDefault(m => m.Id == id);
        if (ms != null) { ms.Status = status; Save(); OnPropertyChanged(nameof(CurrentProject)); }
    }

    public void UpdateMilestoneDate(Guid id, DateTime date)
    {
        var ms = CurrentProject?.Milestones.FirstOrDefault(m => m.Id == id);
        if (ms != null) { ms.TargetDate = date; Save(); OnPropertyChanged(nameof(CurrentProject)); }
    }

    // MARK: - 需求操作

    public void AddRequirement(Requirement requirement)
    {
        if (CurrentProject == null) return;
        CurrentProject.Requirements.Add(requirement);
        Save();
        OnPropertyChanged(nameof(CurrentProject));

        // 检查是否需要给负责人发强提醒
        var myName = UserDisplayName;
        if (!string.IsNullOrEmpty(requirement.Assignee) && requirement.Assignee == myName)
        {
            ShowFullScreenAlert("你有新的需求", $"「{requirement.Title}」已分配给你");
        }
    }

    public void UpdateRequirementStatus(Guid id, string status)
    {
        var req = CurrentProject?.Requirements.FirstOrDefault(r => r.Id == id);
        if (req != null) { req.Status = status; Save(); OnPropertyChanged(nameof(CurrentProject)); }
    }

    public void UpdateRequirementAssignee(Guid id, string assignee)
    {
        var req = CurrentProject?.Requirements.FirstOrDefault(r => r.Id == id);
        if (req != null)
        {
            req.Assignee = assignee;
            Save();
            OnPropertyChanged(nameof(CurrentProject));

            // 分配给我 → 强提醒
            if (assignee == UserDisplayName)
                ShowFullScreenAlert("需求已分配给你", $"「{req.Title}」现在由你负责");
        }
    }

    public void DeleteRequirement(Guid id)
    {
        CurrentProject?.Requirements.RemoveAll(r => r.Id == id);
        Save();
        OnPropertyChanged(nameof(CurrentProject));
    }

    // MARK: - 通知

    public void ShowToast(string message)
    {
        // TODO: 通过 UI 层显示 toast
        ToastRequested?.Invoke(message);
    }

    public void ShowFullScreenAlert(string title, string message)
    {
        FullScreenAlertRequested?.Invoke(title, message);
    }

    public event Action<string>? ToastRequested;
    public event Action<string, string>? FullScreenAlertRequested;

    // MARK: - 持久化

    private void Save()
    {
        if (CurrentProject != null)
            PersistenceManager.Shared.Save(CurrentProject);
    }

    // MARK: - 初始化

    public MainViewModel()
    {
        CurrentProject = PersistenceManager.Shared.LoadLastProject();
    }

    protected void OnPropertyChanged([CallerMemberName] string? name = null)
    {
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
    }
}

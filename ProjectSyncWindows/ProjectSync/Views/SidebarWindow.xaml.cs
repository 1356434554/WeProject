using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ProjectSync.ViewModels;
using ProjectSync.Services;

namespace ProjectSync.Views;

public partial class SidebarWindow : Window
{
    private readonly MainViewModel _vm;
    private string _currentTab = "timeline";

    public SidebarWindow(MainViewModel vm)
    {
        InitializeComponent();
        _vm = vm;
        DataContext = vm;

        vm.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(vm.CurrentProject))
                Dispatcher.Invoke(RefreshUI);
        };
    }

    private void Window_Loaded(object sender, RoutedEventArgs e)
    {
        PositionToRight();
        RefreshUI();
    }

    private void PositionToRight()
    {
        var screen = SystemParameters.WorkArea;
        Width = 320;
        Height = screen.Height - 40;
        Left = screen.Right - Width;
        Top = screen.Top + 20;
    }

    private void RefreshUI()
    {
        if (_vm.CurrentProject != null)
        {
            ProjectNameText.Text = _vm.CurrentProject.Name;
            ProjectCodeText.Text = _vm.CurrentProject.Code;
            StatusDot.Fill = _vm.IsConnected ? Brushes.Green : Brushes.Orange;
            StatusText.Text = _vm.IsConnected ? $"已连接 ({_vm.ConnectedPeers}人)" : "离线";
        }
        else
        {
            ProjectNameText.Text = "ProjectSync";
            ProjectCodeText.Text = "";
            StatusText.Text = "创建或加入项目开始协作";
        }
        RefreshContent();
    }

    private void Tab_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button btn && btn.Tag is string tag)
        {
            _currentTab = tag;
            TabTimeline.Background = tag == "timeline" ? new SolidColorBrush(Color.FromArgb(25, 0, 122, 255)) : Brushes.Transparent;
            TabRequirements.Background = tag == "requirements" ? new SolidColorBrush(Color.FromArgb(25, 0, 122, 255)) : Brushes.Transparent;
            TabActivity.Background = tag == "activity" ? new SolidColorBrush(Color.FromArgb(25, 0, 122, 255)) : Brushes.Transparent;
            RefreshContent();
        }
    }

    private void RefreshContent()
    {
        ContentPanel.Children.Clear();

        if (_vm.CurrentProject == null)
        {
            RenderEmptyState();
            return;
        }

        switch (_currentTab)
        {
            case "timeline": RenderTimeline(); break;
            case "requirements": RenderRequirements(); break;
            case "activity": RenderActivity(); break;
        }
    }

    private void RenderEmptyState()
    {
        var panel = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 80, 0, 0) };
        panel.Children.Add(new TextBlock { Text = "👥", FontSize = 40, HorizontalAlignment = HorizontalAlignment.Center });
        panel.Children.Add(new TextBlock { Text = "开始协作", FontSize = 16, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 12, 0, 16) });

        var createBtn = new Button { Content = "创建项目", Padding = new Thickness(20, 8, 20, 8), HorizontalAlignment = HorizontalAlignment.Center };
        createBtn.Click += (_, _) => ShowCreateDialog();
        panel.Children.Add(createBtn);

        var joinBtn = new Button { Content = "加入项目", Padding = new Thickness(20, 8, 20, 8), HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 8, 0, 0) };
        joinBtn.Click += (_, _) => ShowJoinDialog();
        panel.Children.Add(joinBtn);

        ContentPanel.Children.Add(panel);
    }

    private void RenderTimeline()
    {
        foreach (var ms in _vm.CurrentProject!.Milestones)
        {
            var panel = new StackPanel { Margin = new Thickness(4, 4, 4, 8) };
            panel.Children.Add(new TextBlock { Text = ms.Title, FontSize = 13, FontWeight = FontWeights.Medium, Foreground = Brushes.White });
            panel.Children.Add(new TextBlock { Text = $"📅 {ms.TargetDate:M月d日}  [{GetStatusLabel(ms.Status)}]", FontSize = 11, Foreground = new SolidColorBrush(Color.FromRgb(136, 136, 136)) });
            ContentPanel.Children.Add(panel);
        }

        // 添加按钮
        var addBtn = new Button { Content = "+ 添加里程碑", HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 12, 0, 0), Padding = new Thickness(16, 6, 16, 6) };
        addBtn.Click += (_, _) => ShowAddMilestoneDialog();
        ContentPanel.Children.Add(addBtn);
    }

    private void RenderRequirements()
    {
        foreach (var req in _vm.CurrentProject!.Requirements)
        {
            var border = new Border
            {
                Background = new SolidColorBrush(Color.FromArgb(10, 255, 255, 255)),
                CornerRadius = new CornerRadius(6),
                Padding = new Thickness(8, 6, 8, 6),
                Margin = new Thickness(0, 2, 0, 2)
            };
            var panel = new StackPanel();
            panel.Children.Add(new TextBlock { Text = $"[P{req.Priority}] {req.Title}", FontSize = 12, FontWeight = FontWeights.Medium, Foreground = Brushes.White });
            panel.Children.Add(new TextBlock { Text = $"@{req.Assignee}  {GetReqStatusLabel(req.Status)}", FontSize = 10, Foreground = new SolidColorBrush(Color.FromRgb(136, 136, 136)) });
            border.Child = panel;
            ContentPanel.Children.Add(border);
        }

        var addBtn = new Button { Content = "+ 添加需求", HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 12, 0, 0), Padding = new Thickness(16, 6, 16, 6) };
        addBtn.Click += (_, _) => ShowAddRequirementDialog();
        ContentPanel.Children.Add(addBtn);
    }

    private void RenderActivity()
    {
        ContentPanel.Children.Add(new TextBlock { Text = "暂无动态", FontSize = 13, Foreground = new SolidColorBrush(Color.FromRgb(136, 136, 136)), HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 40, 0, 0) });
    }

    // MARK: - 操作

    private void ProjectName_Click(object sender, MouseButtonEventArgs e)
    {
        var menu = new ContextMenu();

        foreach (var p in PersistenceManager.Shared.ListProjects())
        {
            if (p.Id == _vm.CurrentProject?.Id) continue;
            var item = new MenuItem { Header = p.Name };
            var proj = p;
            item.Click += (_, _) => { _vm.SwitchToProject(proj); RefreshUI(); };
            menu.Items.Add(item);
        }
        if (menu.Items.Count > 0)
            menu.Items.Add(new Separator());

        var create = new MenuItem { Header = "创建新项目" };
        create.Click += (_, _) => ShowCreateDialog();
        menu.Items.Add(create);

        var join = new MenuItem { Header = "加入其他项目" };
        join.Click += (_, _) => ShowJoinDialog();
        menu.Items.Add(join);

        var invite = new MenuItem { Header = "邀请他人加入此项目" };
        invite.Click += (_, _) => ShowInviteDialog();
        menu.Items.Add(invite);

        menu.Items.Add(new Separator());

        var leave = new MenuItem { Header = "退出当前项目" };
        leave.Click += (_, _) => { _vm.LeaveProject(); RefreshUI(); };
        menu.Items.Add(leave);

        menu.IsOpen = true;
    }

    private void CopyCode_Click(object sender, MouseButtonEventArgs e)
    {
        if (_vm.CurrentProject != null)
        {
            Clipboard.SetText(_vm.CurrentProject.Code);
            MessageBox.Show("项目码已复制!", "ProjectSync", MessageBoxButton.OK, MessageBoxImage.Information);
        }
    }

    private void Collapse_Click(object sender, RoutedEventArgs e)
    {
        if (Width > 100) Width = 44;
        else { Width = 320; PositionToRight(); }
    }

    private void Close_Click(object sender, RoutedEventArgs e)
    {
        Hide();
    }

    // MARK: - 对话框

    private void ShowCreateDialog()
    {
        var dlg = new InputDialog("创建新项目", "输入项目名称:");
        if (dlg.ShowDialog() == true && !string.IsNullOrWhiteSpace(dlg.InputText))
        {
            _vm.CreateProject(dlg.InputText);
            RefreshUI();
            MessageBox.Show($"项目已创建!\n邀请码: {CodeGenerator.Formatted(_vm.CurrentProject!.Code)}\n\n发给团队成员即可加入", "ProjectSync");
        }
    }

    private void ShowJoinDialog()
    {
        var dlg = new InputDialog("加入项目", "输入6位项目码:");
        if (dlg.ShowDialog() == true && CodeGenerator.IsValid(dlg.InputText.ToUpper()))
        {
            var nameDlg = new InputDialog("你的名字", "输入你的名字:", _vm.UserDisplayName);
            if (nameDlg.ShowDialog() == true && !string.IsNullOrWhiteSpace(nameDlg.InputText))
            {
                _vm.JoinProject(dlg.InputText.ToUpper(), nameDlg.InputText);
                RefreshUI();
            }
        }
    }

    private void ShowAddMilestoneDialog()
    {
        var dlg = new InputDialog("新建里程碑", "里程碑名称:");
        if (dlg.ShowDialog() == true && !string.IsNullOrWhiteSpace(dlg.InputText))
        {
            var ms = new Models.Milestone { Title = dlg.InputText, TargetDate = DateTime.Now.AddDays(7) };
            _vm.AddMilestone(ms);
            RefreshUI();
        }
    }

    private void ShowAddRequirementDialog()
    {
        var dlg = new AddRequirementDialog(_vm);
        if (dlg.ShowDialog() == true)
        {
            RefreshUI();
        }
    }

    private void ShowInviteDialog()
    {
        if (_vm.CurrentProject == null) return;
        var code = _vm.CurrentProject.Code;
        Clipboard.SetText(code);
        MessageBox.Show($"邀请码已复制到剪贴板:\n\n{CodeGenerator.Formatted(code)}\n\n发给团队成员即可加入", "邀请他人加入");
    }

    private string GetStatusLabel(string status) => status switch
    {
        "upcoming" => "待开始", "in_progress" => "进行中",
        "completed" => "已完成", "delayed" => "已延期", _ => status
    };

    private string GetReqStatusLabel(string status) => status switch
    {
        "todo" => "待开发", "developing" => "开发中",
        "testing" => "测试中", "completed" => "已完成", _ => status
    };
}

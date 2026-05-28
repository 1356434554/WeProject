using System.Windows;
using System.Windows.Controls;
using ProjectSync.Models;
using ProjectSync.ViewModels;

namespace ProjectSync.Views;

/// <summary>
/// 添加需求对话框
/// </summary>
public class AddRequirementDialog : Window
{
    private readonly MainViewModel _vm;
    private readonly TextBox _titleBox;
    private readonly TextBox _assigneeBox;
    private readonly ComboBox _priorityBox;

    public AddRequirementDialog(MainViewModel vm)
    {
        _vm = vm;
        Title = "新建需求";
        Width = 340;
        Height = 260;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        ResizeMode = ResizeMode.NoResize;

        var panel = new StackPanel { Margin = new Thickness(16) };

        // 标题
        panel.Children.Add(new TextBlock { Text = "需求标题", FontSize = 12, Margin = new Thickness(0, 0, 0, 4) });
        _titleBox = new TextBox { Padding = new Thickness(4) };
        panel.Children.Add(_titleBox);

        // 负责人
        panel.Children.Add(new TextBlock { Text = "负责人", FontSize = 12, Margin = new Thickness(0, 10, 0, 4) });
        _assigneeBox = new TextBox { Padding = new Thickness(4), Text = vm.UserDisplayName };
        panel.Children.Add(_assigneeBox);

        // 优先级
        panel.Children.Add(new TextBlock { Text = "优先级", FontSize = 12, Margin = new Thickness(0, 10, 0, 4) });
        _priorityBox = new ComboBox();
        _priorityBox.Items.Add("P0 - 紧急");
        _priorityBox.Items.Add("P1 - 高");
        _priorityBox.Items.Add("P2 - 中");
        _priorityBox.Items.Add("P3 - 低");
        _priorityBox.SelectedIndex = 2;
        panel.Children.Add(_priorityBox);

        // 按钮
        var btnPanel = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 16, 0, 0) };
        var cancelBtn = new Button { Content = "取消", Width = 60, Margin = new Thickness(0, 0, 8, 0) };
        cancelBtn.Click += (_, _) => { DialogResult = false; Close(); };
        btnPanel.Children.Add(cancelBtn);

        var okBtn = new Button { Content = "创建", Width = 60, IsDefault = true };
        okBtn.Click += (_, _) => CreateRequirement();
        btnPanel.Children.Add(okBtn);

        panel.Children.Add(btnPanel);
        Content = panel;

        Loaded += (_, _) => _titleBox.Focus();
    }

    private void CreateRequirement()
    {
        if (string.IsNullOrWhiteSpace(_titleBox.Text)) return;

        var req = new Requirement
        {
            Title = _titleBox.Text.Trim(),
            Assignee = _assigneeBox.Text.Trim(),
            Priority = _priorityBox.SelectedIndex
        };
        _vm.AddRequirement(req);
        DialogResult = true;
        Close();
    }
}

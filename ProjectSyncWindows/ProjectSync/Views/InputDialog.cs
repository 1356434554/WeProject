using System.Windows;
using System.Windows.Controls;

namespace ProjectSync.Views;

/// <summary>
/// 简单输入对话框（替代 Microsoft.VisualBasic.Interaction.InputBox）
/// </summary>
public class InputDialog : Window
{
    private readonly TextBox _textBox;
    public string InputText => _textBox.Text;

    public InputDialog(string title, string prompt, string defaultValue = "")
    {
        Title = title;
        Width = 320;
        Height = 160;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        ResizeMode = ResizeMode.NoResize;

        var panel = new StackPanel { Margin = new Thickness(16) };

        panel.Children.Add(new TextBlock { Text = prompt, Margin = new Thickness(0, 0, 0, 8) });

        _textBox = new TextBox { Text = defaultValue, Padding = new Thickness(4) };
        panel.Children.Add(_textBox);

        var btnPanel = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 12, 0, 0) };

        var cancelBtn = new Button { Content = "取消", Width = 60, Margin = new Thickness(0, 0, 8, 0) };
        cancelBtn.Click += (_, _) => { DialogResult = false; Close(); };
        btnPanel.Children.Add(cancelBtn);

        var okBtn = new Button { Content = "确定", Width = 60, IsDefault = true };
        okBtn.Click += (_, _) => { DialogResult = true; Close(); };
        btnPanel.Children.Add(okBtn);

        panel.Children.Add(btnPanel);
        Content = panel;

        Loaded += (_, _) => { _textBox.Focus(); _textBox.SelectAll(); };
    }
}

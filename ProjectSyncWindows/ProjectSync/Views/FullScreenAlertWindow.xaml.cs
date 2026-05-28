using System.Windows;

namespace ProjectSync.Views;

public partial class FullScreenAlertWindow : Window
{
    public FullScreenAlertWindow(string title, string message)
    {
        InitializeComponent();
        TitleText.Text = title;
        MessageText.Text = message;

        // 播放提示音
        System.Media.SystemSounds.Exclamation.Play();
    }

    private void Dismiss_Click(object sender, RoutedEventArgs e)
    {
        Close();
    }
}

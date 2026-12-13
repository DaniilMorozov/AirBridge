using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace AirBridge
{
    /// <summary>What AirBridge can do and which keys do it, by what you want to do. The same topics as on the Mac (TipsWindow).</summary>
    public sealed class GuideWindow : Window
    {
        /// <param name="Keys">"Ctrl C|Ctrl V" = either; spaces join keys pressed together. Null = no keys.</param>
        private sealed record Tip(string What, string? Keys, string? More = null);
        private sealed record Topic(string Glyph, string Title, string Intro, Tip[] Tips);

        private static readonly Topic[] Topics =
        {
            new("", "One mouse, all devices", "Push the pointer firmly through the side of the screen where the other device sits. It carries on there, and from there on to the next one.", new[]
            {
                new Tip("Come back", null, "Push back through the side you came in by."),
                new Tip("Come back from anywhere", "Esc Esc Esc", "Quickly, one after the other."),
                new Tip("Any keyboard works", null, "Went from the Mac through this PC to the phone? Both keyboards type on the phone. Move this PC's own mouse and its keyboard is back here."),
                new Tip("Choose the sides", null, "AirBridge › Displays. Two devices can share a side; pull the end of a tile to divide it."),
                new Tip("Hold on to things", null, "With the mouse button held the pointer stays, so a selection or a snip can go right up to the edge."),
            }),
            new("", "Your phone from this keyboard", "With the pointer on the phone, the keyboard is the phone's too. Tap a text field and just type.", new[]
            {
                new Tip("Home", "Win", "Tap it on its own."),
                new Tip("Back", "Esc|Alt ←"),
                new Tip("Open apps", "Win Tab|⌫", "⌫ only while you aren't typing."),
                new Tip("The app before this one", "Alt Tab"),
                new Tip("All apps", "Win S"),
                new Tip("Notifications, quick settings", "Win N|Win A"),
                new Tip("Scroll, swipe pages", null, "Two fingers on the trackpad, or the wheel."),
                new Tip("Long press", "H", "While you aren't typing. Or the right mouse button."),
                new Tip("Drag", "D", "While you aren't typing. Or hold the left mouse button."),
                new Tip("A word back, the whole word away", "Ctrl ←|Ctrl ⌫"),
                new Tip("Volume, brightness, music", null, "The keys on your keyboard work on the phone while the pointer is there."),
            }),
            new("", "Copy here, paste there", "What you copy on one device is ready to paste on the others. It stays between your devices.", new[]
            {
                new Tip("Text, pictures, files", "Ctrl C|Ctrl V", "Up to 25 MB for a picture, 100 MB for files."),
                new Tip("A part of the screen", "Win Shift S", "Snip it here, paste it on the phone."),
                new Tip("From an Android phone by itself", null, "Switch on Typing & Clipboard in AirBridge on the phone."),
                new Tip("From an iPhone", null, "Open AirBridge on it, or use its keyboard or Back Tap."),
                new Tip("Keep something back", null, "AirBridge › Clipboard: text that fits a rule is never sent. Passwords from password managers never are."),
            }),
            new("", "Send files", "Straight over your own Wi-Fi, at full speed, no size limit.", new[]
            {
                new Tip("Drag them over", null, "Drag files through the side of the screen and let go on the other device."),
                new Tip("Drop shelf", null, "Drag files to the small target above the tray."),
                new Tip("From Explorer", null, "Right-click › Show more options › Send via AirBridge."),
                new Tip("To a device without AirBridge", null, "AirBridge › AirWeb shows a code. Any phone or computer opens it in its browser."),
            }),
            new("", "See a screen, take a call", "Other devices in a window on this PC.", new[]
            {
                new Tip("The phone's screen", null, "AirBridge › Mirror phone. Click, type and scroll in it."),
                new Tip("Another computer's screen", null, "AirBridge › the … next to it › Show its screen."),
                new Tip("Notifications", null, "Answer, reply or clear them here; they go from the phone too. The bell in AirBridge shows them all."),
                new Tip("Calls", null, "They ring here. Answer, decline or mute from the call window."),
            }),
            new("", "Look inside a file", "A quick look without opening an app.", new[]
            {
                new Tip("Preview", "Space", "Select a file in Explorer or on the desktop: pictures, video, music, PDF, text and more."),
                new Tip("The next file", "↑|↓", "The preview follows."),
                new Tip("Close it", "Space|Esc"),
            }),
        };

        private static GuideWindow? _open;
        private readonly StackPanel _list = new();
        private readonly ScrollViewer _page = new() { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };

        private static T Res<T>(string key) where T : class => (T)Application.Current.FindResource(key);

        public static void ShowNow()
        {
            if (_open == null) { _open = new GuideWindow(); _open.Closed += (_, _) => _open = null; _open.Show(); }
            if (_open.WindowState == WindowState.Minimized) _open.WindowState = WindowState.Normal;
            _open.Activate();
        }

        private GuideWindow()
        {
            Title = "Tips and Shortcuts";
            MinWidth = 640;
            MinHeight = 380;
            FontFamily = Res<FontFamily>("AB.Font");
            Foreground = Res<Brush>("AB.Foreground");
            UiKit.Dark(this);
            UiKit.Standard(this);

            var root = new Grid();
            root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(264) });
            root.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            _list.Margin = new Thickness(14, 18, 10, 14);
            root.Children.Add(new ScrollViewer { Content = _list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false });
            Grid.SetColumn(_page, 1);
            root.Children.Add(_page);
            Content = root;
            Show(Topics[0]);
        }

        private void Show(Topic topic)
        {
            _list.Children.Clear();
            foreach (var t in Topics)
            {
                var row = new StackPanel { Orientation = Orientation.Horizontal };
                row.Children.Add(new TextBlock { Style = Res<Style>("AB.Glyph"), Text = t.Glyph, FontSize = 15, Width = 28, VerticalAlignment = VerticalAlignment.Center });
                row.Children.Add(new TextBlock { Style = Res<Style>("AB.Text"), Text = t.Title, FontSize = 13, TextWrapping = TextWrapping.NoWrap, FontWeight = t == topic ? FontWeights.SemiBold : FontWeights.Normal, VerticalAlignment = VerticalAlignment.Center });
                var b = new Button { Style = Res<Style>("AB.Button.MenuRow"), Content = row, Margin = new Thickness(0, 0, 0, 2), Background = t == topic ? Res<Brush>("AB.Secondary") : Brushes.Transparent };
                System.Windows.Automation.AutomationProperties.SetName(b, t.Title);
                b.Click += (_, _) => Show(t);
                _list.Children.Add(b);
            }
            var page = new StackPanel { Margin = new Thickness(26, 22, 34, 26), MaxWidth = 640, HorizontalAlignment = HorizontalAlignment.Left };
            page.Children.Add(new TextBlock { Text = topic.Title, FontFamily = Res<FontFamily>("AB.DisplayFont"), FontSize = 24, FontWeight = FontWeights.SemiBold });
            page.Children.Add(new TextBlock { Text = topic.Intro, FontSize = 13.5, Foreground = Res<Brush>("AB.MutedForeground"), TextWrapping = TextWrapping.Wrap, LineHeight = 20, Margin = new Thickness(0, 6, 0, 12) });
            foreach (var tip in topic.Tips)
            {
                var row = new Grid { Margin = new Thickness(0, 10, 0, 10) };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                var words = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
                words.Children.Add(new TextBlock { Text = tip.What, FontSize = 13.5, FontWeight = FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap });
                if (tip.More != null) words.Children.Add(new TextBlock { Text = tip.More, FontSize = 12.5, Foreground = Res<Brush>("AB.MutedForeground"), TextWrapping = TextWrapping.Wrap, LineHeight = 18, Margin = new Thickness(0, 2, 0, 0) });
                row.Children.Add(words);
                if (tip.Keys != null) { var k = Keys(tip.Keys); Grid.SetColumn(k, 1); row.Children.Add(k); }
                page.Children.Add(new Border { BorderBrush = Res<Brush>("AB.Hairline"), BorderThickness = new Thickness(0, 1, 0, 0), Child = row });
            }
            _page.Content = page;
            _page.ScrollToTop();
        }

        private static FrameworkElement Keys(string keys)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(20, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
            var ways = keys.Split('|');
            for (int i = 0; i < ways.Length; i++)
            {
                if (i > 0) row.Children.Add(new TextBlock { Text = "or", FontSize = 12, Foreground = Res<Brush>("AB.MutedForeground"), Margin = new Thickness(8, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center });
                foreach (var k in ways[i].Split(' '))
                    row.Children.Add(new Border
                    {
                        Background = Res<Brush>("AB.Muted"), BorderBrush = Res<Brush>("AB.Border"), BorderThickness = new Thickness(1, 1, 1, 2), CornerRadius = new CornerRadius(5),
                        MinWidth = 26, Padding = new Thickness(7, 2, 7, 3), Margin = new Thickness(2, 0, 2, 0),
                        Child = new TextBlock { Text = k, FontSize = 12, HorizontalAlignment = HorizontalAlignment.Center },
                    });
            }
            System.Windows.Automation.AutomationProperties.SetName(row, keys.Replace("|", " or "));
            return row;
        }
    }
}

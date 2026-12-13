using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using AirBridge.Net;

namespace AirBridge
{
    /// <summary>
    /// First-run setup on Windows (issue #15), the same flow as the Mac's: a few skippable slides about what AirBridge does,
    /// then one full step per thing Windows needs (firewall, start with Windows, sharing this PC's notifications, the network
    /// check), each saying what it is for and what stops working without it, with a live state and a button that does it.
    /// Ends with pairing a phone. Opens by itself on the first launch and again from the tray's Settings.
    /// </summary>
    public sealed class SetupWindow : Window
    {
        private sealed record Step(string Glyph, string Title, string Why, string Without, string Action,
            Func<Task<StepState>> State, Func<Task> Run);
        private enum StepState { Done, Todo, Optional }

        private static readonly (string Glyph, string Title, string Text)[] Slides =
        {
            ("", "Your PC and phone, one desk", "Copy on one, paste on the other. Drop files across at full Wi-Fi speed. No cables, no accounts."),
            ("", "One keyboard and mouse", "Push the cursor off the edge of the screen and it carries on on your phone or Mac, typing included."),
            ("", "Calls and notifications", "Your phone's notifications and calls show up here, to answer, reply or clear."),
            ("", "Screens in a window", "See and control your phone or another computer in a window, and use AirWeb for any browser."),
        };

        private readonly List<Step> _steps;
        private readonly ContentControl _page = new();
        private readonly ContentControl _footer = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch, Focusable = false };
        private readonly DispatcherTimer _refresh = new() { Interval = TimeSpan.FromSeconds(3) };
        private int _index;
        private int _asked;          // the newest ShowPage: an older one that is still waiting for an answer gives up
        private string _shown = "";  // what the page shows, so that it is only drawn again when that changed
        private bool _checking;

        private static Brush Res(string key) => (Brush)Application.Current.FindResource(key);

        public SetupWindow()
        {
            Title = "Set Up AirBridge";
            var area = SystemParameters.WorkArea; // a small or strongly scaled screen gets a smaller window
            Width = Math.Min(776, area.Width); Height = Math.Min(576, area.Height);
            ResizeMode = ResizeMode.NoResize;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = Res("AB.Background");
            Foreground = Res("AB.Foreground");
            FontFamily = new FontFamily("Segoe UI Variable Text, Segoe UI");
            _steps = BuildSteps();

            var root = new Grid { Margin = new Thickness(48, 40, 48, 28) };
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.Children.Add(new ScrollViewer { Content = _page, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false });
            _footer.Margin = new Thickness(0, 16, 0, 0);
            Grid.SetRow(_footer, 1);
            root.Children.Add(_footer);
            Content = root;

            UiKit.Dark(this); // before the window exists: later is too late for the dark title bar
            Loaded += (_, _) => _ = ShowPage();
            _refresh.Tick += async (_, _) =>
            {
                if (_index < Slides.Length || _checking) return;
                _checking = true;
                try { await ShowPage(onlyIfChanged: true); } catch (Exception ex) { Log.Warn($"setup: {ex.Message}"); } finally { _checking = false; }
            };
            _refresh.Start();
            Closed += (_, _) => _refresh.Stop();
        }

        /// <summary>Shown once, on the first launch of this install.</summary>
        public static void ShowIfFirstRun()
        {
            if (UiSettings.SetupShown) return;
            UiSettings.SetupShown = true;
            ShowNow();
        }

        public static void ShowNow()
        {
            var w = Application.Current.Windows.OfType<SetupWindow>().FirstOrDefault() ?? new SetupWindow();
            w.Show();
            w.Activate();
        }

        private List<Step> BuildSteps()
        {
            var steps = new List<Step>
            {
                new("", "Firewall",
                    "Lets your phone and other computers find this PC and connect to it.",
                    "Devices on some networks can't reach this PC.",
                    "Allow AirBridge",
                    async () => await FirewallHelper.IsConfiguredAsync(force: true) == true ? StepState.Done : StepState.Todo,
                    async () => { await FirewallHelper.AddRulesAsync(); }),
            };
            if (Startup.Supported)
                steps.Add(new("", "Start with Windows",
                    "AirBridge starts with your PC, so devices reconnect by themselves.",
                    "Nothing connects until you open AirBridge.",
                    "Turn On",
                    () => Task.FromResult(Startup.Enabled ? StepState.Done : StepState.Todo),
                    () => { Startup.Enabled = true; return Task.CompletedTask; }));
            steps.Add(new("", "Share this PC's notifications",
                Phone.PcNotifSource.Supported
                    ? "Shows this PC's notifications on your Mac and other devices, where you can clear them."
                    : "Shows this PC's notifications on your Mac and other devices. Windows lets only signed, packaged apps read them, and this download isn't one yet.",
                "Your other devices don't see this PC's notifications.",
                Phone.PcNotifSource.Supported ? "Allow" : "",
                async () => Phone.PcNotifSource.Supported ? (await Phone.PcNotifSource.AccessAllowed() ? StepState.Done : StepState.Todo) : StepState.Optional,
                async () => { await Phone.PcNotifSource.RequestAccess(); }));
            // AirBridge's widgets on the Widgets board: only the signed installer build can show them (WidgetFeed).
            if (Phone.WidgetFeed.Supported)
                steps.Add(new("\uF0E2", "Widgets",
                    "AirBridge Batteries and AirBridge Screen Time on the Widgets board: your phone's battery and today's screen time at a glance. Open it with Win+W, then Add widgets.",
                    "Nothing breaks; you see batteries and screen time in AirBridge instead.",
                    "",
                    () => { Phone.WidgetFeed.Start(); return Task.FromResult(StepState.Done); },
                    () => Task.CompletedTask));
            steps.Add(new("", "Network check",
                "Checks that this network lets devices see each other, and explains what to change if it doesn't.",
                "Nothing; it only helps when a device can't connect.",
                "Run the check",
                () => Task.FromResult((App.Peers?.Peers().Count ?? 0) > 0 ? StepState.Done : StepState.Optional),
                () => { new NetworkCheckWindow().Show(); return Task.CompletedTask; }));
            return steps;
        }

        // MARK: Pages

        /// <summary>Draws the current page. The answers it needs are collected first, so the page and its buttons change in one go.</summary>
        private async Task ShowPage(bool onlyIfChanged = false)
        {
            int ask = ++_asked, index = _index, total = Slides.Length + _steps.Count + 1;
            bool step = index >= Slides.Length && index < total - 1;
            var state = step ? await _steps[index - Slides.Length].State() : StepState.Optional;
            if (ask != _asked || index != _index) return; // another page was asked for meanwhile
            string now = step ? $"{index} {state}" : index < Slides.Length ? $"{index}"
                : $"{index} {App.Peers?.PairingUri} {string.Join(",", App.Peers?.Peers().Where(x => x.Platform == "android").Select(x => x.Name) ?? Array.Empty<string>())}";
            if (onlyIfChanged && now == _shown) return;
            _shown = now;
            _page.Content = index < Slides.Length ? SlidePage(index) : step ? StepPage(_steps[index - Slides.Length], index - Slides.Length + 1, state) : PairPage();
            _footer.Content = Footer(total, state);
        }

        private UIElement SlidePage(int i)
        {
            var (glyph, title, text) = Slides[i];
            var p = new StackPanel { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
            p.Children.Add(new TextBlock { Text = glyph, FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"), FontSize = 52, Foreground = Res("AB.MutedForeground"), HorizontalAlignment = HorizontalAlignment.Center });
            p.Children.Add(new TextBlock { Text = title, FontSize = 28, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 18, 0, 0), HorizontalAlignment = HorizontalAlignment.Center });
            p.Children.Add(new TextBlock { Text = text, FontSize = 15, Foreground = Res("AB.MutedForeground"), TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, MaxWidth = 460, Margin = new Thickness(0, 10, 0, 0) });
            return p;
        }

        private UIElement StepPage(Step s, int n, StepState state)
        {
            var p = new StackPanel();
            p.Children.Add(new TextBlock { Text = $"STEP {n} OF {_steps.Count}", FontSize = 10.5, FontWeight = FontWeights.SemiBold, Foreground = Res("AB.MutedForeground") });
            var head = new DockPanel { Margin = new Thickness(0, 14, 0, 0), LastChildFill = true };
            var chip = Chip(state);
            DockPanel.SetDock(chip, Dock.Right);
            head.Children.Add(chip);
            head.Children.Add(new TextBlock { Text = s.Glyph + "  " + s.Title, FontSize = 26, FontWeight = FontWeights.SemiBold,
                FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI, Segoe Fluent Icons, Segoe MDL2 Assets") });
            p.Children.Add(head);
            p.Children.Add(new TextBlock { Text = s.Why, FontSize = 15, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 14, 0, 0) });
            p.Children.Add(new TextBlock { Text = "Without it: " + s.Without, FontSize = 13.5, Foreground = Res("AB.MutedForeground"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 8, 0, 0) });
            if (state != StepState.Done && s.Action.Length > 0)
            {
                var b = PrimaryButton(s.Action);
                b.HorizontalAlignment = HorizontalAlignment.Left;
                b.Margin = new Thickness(0, 18, 0, 0);
                b.Click += async (_, _) => { try { await s.Run(); } catch (Exception ex) { Log.Warn($"setup: {s.Title}: {ex.Message}"); } await ShowPage(); };
                p.Children.Add(b);
            }
            return p;
        }

        private UIElement PairPage()
        {
            var p = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center };
            var phones = App.Peers?.Peers().Where(x => x.Platform == "android").ToList() ?? new();
            p.Children.Add(new TextBlock { Text = "LAST STEP", FontSize = 10.5, FontWeight = FontWeights.SemiBold, Foreground = Res("AB.MutedForeground"), HorizontalAlignment = HorizontalAlignment.Center });
            p.Children.Add(new TextBlock { Text = phones.Count == 0 ? "Pair your phone" : "Paired with " + string.Join(", ", phones.Select(x => x.Name)),
                FontSize = 26, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 12, 0, 0), HorizontalAlignment = HorizontalAlignment.Center });
            if (phones.Count == 0)
            {
                if (App.Peers?.PairingUri is string uri)
                {
                    var qr = new Image { Source = UiKit.RenderQr(uri, 6), Width = 180, Height = 180 };
                    p.Children.Add(new Border { Background = Brushes.White, CornerRadius = new CornerRadius(12), Padding = new Thickness(10), Margin = new Thickness(0, 16, 0, 0), HorizontalAlignment = HorizontalAlignment.Center, Child = qr });
                }
                p.Children.Add(new TextBlock { Text = "Open AirBridge on your phone, tap Add device and scan this code. Both screens then show the same 6 digits to confirm.",
                    FontSize = 13.5, Foreground = Res("AB.MutedForeground"), TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, MaxWidth = 440, Margin = new Thickness(0, 14, 0, 0) });
            }
            else
            {
                p.Children.Add(new TextBlock { Text = "You're all set. Everything here is also in AirBridge's tray menu and its Settings.",
                    FontSize = 14, Foreground = Res("AB.MutedForeground"), Margin = new Thickness(0, 14, 0, 0), HorizontalAlignment = HorizontalAlignment.Center });
            }
            return p;
        }

        private UIElement Footer(int total, StepState state)
        {
            var grid = new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            if (_index > 0)
            {
                var back = QuietButton("Back");
                back.Click += async (_, _) => { _index--; await ShowPage(); };
                grid.Children.Add(back);
            }
            var right = new StackPanel { Orientation = Orientation.Horizontal };
            Grid.SetColumn(right, 2);
            if (_index < Slides.Length)
            {
                var skip = QuietButton("Skip intro");
                skip.Click += async (_, _) => { _index = Slides.Length; await ShowPage(); };
                var next = PrimaryButton(_index == Slides.Length - 1 ? "Set up AirBridge" : "Next");
                next.Margin = new Thickness(8, 0, 0, 0);
                next.Click += async (_, _) => { _index++; await ShowPage(); };
                right.Children.Add(skip); right.Children.Add(next);
            }
            else if (_index < total - 1)
            {
                var next = state == StepState.Done ? PrimaryButton("Next") : QuietButton("Skip");
                next.Click += async (_, _) => { _index++; await ShowPage(); };
                right.Children.Add(next);
            }
            else
            {
                var done = PrimaryButton("Done");
                done.Click += (_, _) => Close();
                right.Children.Add(done);
            }
            grid.Children.Add(right);
            return grid;
        }

        private Border Chip(StepState s)
        {
            var (text, bg, fg) = s switch
            {
                StepState.Done => ("✓ Done", Brushes.White, Res("AB.Background")),
                StepState.Todo => ("Not yet", Res("AB.Muted"), Res("AB.MutedForeground")),
                _ => ("Optional", Res("AB.Muted"), Res("AB.MutedForeground")),
            };
            return new Border { Background = bg, CornerRadius = new CornerRadius(12), Padding = new Thickness(10, 4, 10, 4), VerticalAlignment = VerticalAlignment.Center,
                Child = new TextBlock { Text = text, FontSize = 12, FontWeight = FontWeights.Medium, Foreground = fg } };
        }

        private Button PrimaryButton(string text) => new()
        {
            Content = text, Style = (Style)Application.Current.FindResource("AB.Button.Primary"), MinHeight = 34, Padding = new Thickness(18, 0, 18, 0),
        };

        private Button QuietButton(string text) => new()
        {
            Content = text, Style = (Style)Application.Current.FindResource("AB.Button.Secondary"), MinHeight = 34, Padding = new Thickness(14, 0, 14, 0),
        };
    }
}

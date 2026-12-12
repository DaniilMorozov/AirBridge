using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using AirBridge.Net;
using Windows.Management.Deployment;

namespace AirBridge.Phone
{
    /// <summary>
    /// AirBridge's Windows 11 widgets (Batteries, Screen Time), the PC's answer to the Mac's Notification Center widgets.
    /// The widgets themselves are AirBridge.Widgets.exe; this side keeps %LOCALAPPDATA%\AirBridge\widgets.json current
    /// (connected devices' batteries and this PC's, today's screen time across devices) and registers the widgets'
    /// identity package (Identity/AirBridge.Widgets.msix) on Windows 11 22H2 or later when the Windows App Runtime 2 is
    /// installed: without it the Widgets board can't load them, and nothing else changes.
    /// </summary>
    public static class WidgetFeed
    {
        private const int FirstWidgetsBuild = 22621;
        private const string RuntimeFamily = "Microsoft.WindowsAppRuntime.2_8wekyb3d8bbwe";
        private static Timer? _timer, _debounce;
        private static string _last = "";
        private static int _started;

        /// <summary>Where Microsoft offers the Windows App Runtime (the widgets' only requirement besides Windows 11 22H2).</summary>
        public const string RuntimeDownload = "https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads";

        public static string DataPath => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AirBridge", "widgets.json");

        /// <summary>The installer (MSIX) build: its own package declares the widgets (AirBridge.Package), nothing to register.</summary>
        public static bool InInstallerBuild
        {
            get
            {
                try { return PackageIdentity.Has && Windows.ApplicationModel.Package.Current.Id.Name != "AirBridge.Identity"; }
                catch { return false; }
            }
        }

        /// <summary>The widgets can work here: Windows 11 22H2+, and either the installer build (which brings the Windows
        /// App Runtime 2 with it) or the zip build with the runtime installed and the widgets program beside AirBridge.</summary>
        public static bool Supported
        {
            get
            {
                try
                {
                    if (Environment.OSVersion.Version.Build < FirstWidgetsBuild) return false;
                    if (InInstallerBuild) return true;
                    return File.Exists(Path.Combine(AppContext.BaseDirectory, "AirBridge.Widgets.exe"))
                        && new PackageManager().FindPackagesForUser("", RuntimeFamily).Any();
                }
                catch { return false; }
            }
        }

        /// <summary>On a PC where the widgets can work: registers them, then keeps their data current (on a change, and
        /// every minute for this PC's battery and the time of day). Elsewhere it does nothing.</summary>
        public static void Start() => ThreadPool.QueueUserWorkItem(_ =>
        {
            FetchWidgetsProgram();
            // Again after the Windows App Runtime was installed (setup guide): starts once it can work.
            if (!Supported || Interlocked.Exchange(ref _started, 1) == 1) return;
            if (!InInstallerBuild) Register();
            DeviceBatteryStore.Changed += Soon;
            ScreenTimeShown.Changed += Soon;
            _debounce = new Timer(_ => Write(), null, Timeout.Infinite, Timeout.Infinite);
            _timer = new Timer(_ => Write(), null, TimeSpan.Zero, TimeSpan.FromMinutes(1));
        });

        /// <summary>
        /// The one-file download leaves the widgets out (they bring their own 40 MB copy of .NET that most PCs can't use).
        /// On a PC that can show them (Windows 11 22H2+ with the Windows App Runtime 2), this fetches that release's widgets
        /// zip from GitHub once and unpacks it next to AirBridge.exe; from then on they work like in the folder build.
        /// </summary>
        private static void FetchWidgetsProgram()
        {
            try
            {
                string dir = AppContext.BaseDirectory;
                if (InInstallerBuild || File.Exists(Path.Combine(dir, "AirBridge.Widgets.exe"))) return;
                if (!dir.TrimEnd('\\').Equals(AirBridge.Install.Dir.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return;
                if (Environment.OSVersion.Version.Build < FirstWidgetsBuild || !new PackageManager().FindPackagesForUser("", RuntimeFamily).Any()) return;
                string arch = System.Runtime.InteropServices.RuntimeInformation.ProcessArchitecture == System.Runtime.InteropServices.Architecture.Arm64 ? "ARM64" : "x64";
                var v = Version.Parse(Protocol.AppVersion);
                string url = $"https://github.com/ShazanZaidii/AirBridge/releases/download/v{v.Major}.{v.Minor}/AirBridge-Windows-Widgets-{arch}.zip";
                using var http = new System.Net.Http.HttpClient { Timeout = TimeSpan.FromMinutes(5) };
                using var zip = http.GetStreamAsync(url).GetAwaiter().GetResult();
                using var archive = new System.IO.Compression.ZipArchive(zip, System.IO.Compression.ZipArchiveMode.Read);
                string root = Path.GetFullPath(dir);
                foreach (var e in archive.Entries)
                {
                    string dest = Path.GetFullPath(Path.Combine(dir, e.FullName));
                    if (!dest.StartsWith(root, StringComparison.OrdinalIgnoreCase) || e.FullName.EndsWith('/')) continue;
                    Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
                    e.ExtractToFile(dest, overwrite: true);
                }
                Log.Info($"Widgets: fetched the widgets program ({arch})");
            }
            catch (Exception ex) { Log.Warn($"Widgets: couldn't fetch the widgets program ({ex.Message})"); }
        }

        private static void Soon() => _debounce?.Change(1500, Timeout.Infinite);

        /// <summary>Registers the widgets' package once per version (when they can work here).</summary>
        private static void Register()
        {
            try
            {
                string dir = AppContext.BaseDirectory;
                string msix = Path.Combine(dir, "Identity", "AirBridge.Widgets.msix");
                string marker = Path.Combine(Log.Dir, $"widgets-{Protocol.AppVersion}.tried");
                if (!File.Exists(msix) || File.Exists(marker)) return;
                Directory.CreateDirectory(Log.Dir);
                File.WriteAllText(marker, dir);
                var options = new AddPackageOptions { ExternalLocationUri = new Uri(dir), AllowUnsigned = true, ForceUpdateFromAnyVersion = true };
                var r = new PackageManager().AddPackageByUriAsync(new Uri(msix), options).AsTask().GetAwaiter().GetResult();
                if (r.ExtendedErrorCode != null) Log.Warn($"Widgets: not registered ({r.ErrorText})");
                else Log.Info("Widgets: registered (AirBridge Batteries and Screen Time are in the Widgets board)");
            }
            catch (Exception ex) { Log.Warn($"Widgets: {ex.Message}"); }
        }

        private static void Write()
        {
            try
            {
                var peers = PeerBus.Peers().Select(p => (p.Name, p.Platform, DeviceBatteryStore.Get(p.Id)));
                var json = WidgetData.Build(peers, PcBatterySharer.Read(), ScreenTimeShown.Snapshot(), DateTime.Now).ToJsonString();
                if (json == _last) return;
                _last = json;
                Directory.CreateDirectory(Path.GetDirectoryName(DataPath)!);
                string tmp = DataPath + ".tmp";
                File.WriteAllText(tmp, json);
                File.Move(tmp, DataPath, overwrite: true);
            }
            catch (Exception ex) { Log.Warn($"Widgets: couldn't write their data ({ex.Message})"); }
        }
    }
}

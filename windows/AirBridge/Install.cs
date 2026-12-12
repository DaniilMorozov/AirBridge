using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Threading;
using System.Windows;
using AirBridge.Net;
using Microsoft.Win32;
using Windows.Management.Deployment;

namespace AirBridge
{
    /// <summary>
    /// The one-file download (AirBridge-Windows-x64.exe). Double-clicked from Downloads, it installs itself for this user:
    /// copies itself to %LOCALAPPDATA%\Programs\AirBridge, unpacks what it carries (the identity packages and Pro mirroring's
    /// server; the Windows 11 widgets are fetched later where they can work, WidgetFeed), adds Start menu and desktop shortcuts and an entry under Installed apps (with
    /// Uninstall), then starts the installed copy. No admin prompt, no .NET to download. A newer download updates the
    /// installed copy the same way; an older or equal one just starts it. The folder build (zip) never does any of this.
    /// </summary>
    public static class Install
    {
        private const string ExtraPrefix = "extra/";
        private const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\AirBridge";

        public static string Dir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "AirBridge");
        public static string Exe => Path.Combine(Dir, "AirBridge.exe");

        /// <summary>True for the one-file build (its assemblies live inside the exe, so they have no path).</summary>
        private static bool IsOneFile => string.IsNullOrEmpty(typeof(Install).Assembly.Location)
                                         && typeof(Install).Assembly.GetManifestResourceNames().Any(n => n.StartsWith(ExtraPrefix, StringComparison.Ordinal));

        private static Version MyVersion => typeof(Install).Assembly.GetName().Version ?? new Version(0, 0);

        /// <summary>
        /// Runs before anything else. True when this process is done: it installed (or found) the installed copy and
        /// started it, or it uninstalled. False: carry on as AirBridge.
        /// </summary>
        public static bool Handle(string[] args)
        {
            if (args.Contains("--uninstall")) { Uninstall(); return true; }
            if (!IsOneFile) return false;
            string? me = Environment.ProcessPath;
            if (me == null) return false;
            if (string.Equals(Path.GetFullPath(me), Path.GetFullPath(Exe), StringComparison.OrdinalIgnoreCase)) return false;

            try
            {
                Version? installed = InstalledVersion();
                if (installed == null || installed < MyVersion || args.Contains("--reinstall"))
                {
                    StopInstalled();
                    Directory.CreateDirectory(Dir);
                    CopyWithRetry(me, Exe);
                    UnpackExtras();
                    GiveIdentity();
                    Shortcuts();
                    RegisterUninstall();
                    Log.Info($"Installed {MyVersion} to {Dir}" + (installed != null ? $" (was {installed})" : ""));
                }
                string passOn = string.Join(" ", args.Where(a => a != "--reinstall").Select(a => $"\"{a}\""));
                Process.Start(new ProcessStartInfo(Exe, passOn) { UseShellExecute = false, WorkingDirectory = Dir });
                return true;
            }
            catch (Exception ex)
            {
                // Can't install (a locked folder, a full disk): run from where it is rather than not at all.
                Log.Warn($"Install failed, running from {me}: {ex.Message}");
                return false;
            }
        }

        // The download carries a plain manifest: an exe whose manifest names a package identity (the <msix> element) won't
        // start at all where Windows rejects that element ("side-by-side configuration is incorrect", seen on a real PC),
        // and then it can't even install itself. The installed copy gets the identity manifest only after its package is
        // registered and a test start shows Windows accepts it; otherwise it keeps the plain one and runs without identity.
        private const string ManifestHead = "<?xml version=\"1.0\" encoding=\"utf-8\"?><assembly manifestVersion=\"1.0\" xmlns=\"urn:schemas-microsoft-com:asm.v1\"><assemblyIdentity version=\"1.0.0.0\" name=\"AirBridge.app\"/>";
        private const string ManifestMsix = "<msix xmlns=\"urn:schemas-microsoft-com:msix.v1\" publisher=\"CN=AirBridge, OID.2.25.311729368913984317654407730594956997722=1\" packageName=\"AirBridge.Identity\" applicationId=\"AirBridge\"/>";
        private const string ManifestTail = "<trustInfo xmlns=\"urn:schemas-microsoft-com:asm.v2\"><security><requestedPrivileges xmlns=\"urn:schemas-microsoft-com:asm.v3\"><requestedExecutionLevel level=\"asInvoker\" uiAccess=\"false\"/></requestedPrivileges></security></trustInfo><compatibility xmlns=\"urn:schemas-microsoft-com:compatibility.v1\"><application><supportedOS Id=\"{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}\"/></application></compatibility></assembly>";
        private const int ErrorSxsCantGenActctx = 14001;

        private static void GiveIdentity()
        {
            if (Environment.OSVersion.Version.Build < 19041) return; // the <msix> element needs Windows 10 2004
            if (!Phone.PackageIdentity.RegisterAt(Dir)) return;
            if (!SetManifest(Exe, identity: true)) return;
            if (StartsCleanly(Exe)) { Log.Info("Install: package identity on"); return; }
            SetManifest(Exe, identity: false);
            Log.Warn("Install: Windows refused the identity manifest here; AirBridge runs without package identity");
        }

        /// <summary>Starts the exe with --sxs-check (it exits at once): false when Windows can't even create the process.</summary>
        private static bool StartsCleanly(string exe)
        {
            try
            {
                using var p = Process.Start(new ProcessStartInfo(exe, "--sxs-check") { UseShellExecute = false, CreateNoWindow = true });
                p?.WaitForExit(20000);
                return true;
            }
            catch (System.ComponentModel.Win32Exception e) when (e.NativeErrorCode == ErrorSxsCantGenActctx) { return false; }
            catch { return true; }
        }

        /// <summary>Rewrites the exe's manifest in place at the same length (padded with spaces after the root element).</summary>
        private static bool SetManifest(string exe, bool identity)
        {
            try
            {
                byte[] data = File.ReadAllBytes(exe);
                byte[] marker = System.Text.Encoding.ASCII.GetBytes("<assembly manifestVersion");
                int at = IndexOf(data, marker, 0);
                if (at < 0) return false;
                int start = LastIndexOf(data, System.Text.Encoding.ASCII.GetBytes("<?xml"), at);
                int end = IndexOf(data, System.Text.Encoding.ASCII.GetBytes("</assembly>"), at);
                if (start < 0 || end < 0) return false;
                end += "</assembly>".Length;
                byte[] next = System.Text.Encoding.UTF8.GetBytes(ManifestHead + (identity ? ManifestMsix : "") + ManifestTail);
                if (next.Length > end - start) return false;
                Array.Copy(next, 0, data, start, next.Length);
                for (int i = start + next.Length; i < end; i++) data[i] = (byte)' ';
                File.WriteAllBytes(exe, data);
                return true;
            }
            catch (Exception ex) { Log.Warn($"Install: manifest not changed: {ex.Message}"); return false; }
        }

        private static int IndexOf(byte[] d, byte[] p, int from)
        {
            for (int i = from; i <= d.Length - p.Length; i++)
            {
                int j = 0;
                while (j < p.Length && d[i + j] == p[j]) j++;
                if (j == p.Length) return i;
            }
            return -1;
        }

        private static int LastIndexOf(byte[] d, byte[] p, int before)
        {
            for (int i = Math.Min(before, d.Length - p.Length); i >= 0; i--)
            {
                int j = 0;
                while (j < p.Length && d[i + j] == p[j]) j++;
                if (j == p.Length) return i;
            }
            return -1;
        }

        private static Version? InstalledVersion()
        {
            if (!File.Exists(Exe)) return null;
            var v = FileVersionInfo.GetVersionInfo(Exe);
            return new Version(v.FileMajorPart, v.FileMinorPart, v.FileBuildPart, v.FilePrivatePart);
        }

        /// <summary>The installed copy is running (an update): ask it to close, then make sure.</summary>
        private static void StopInstalled()
        {
            foreach (var p in Process.GetProcessesByName("AirBridge").Concat(Process.GetProcessesByName("AirBridge.Widgets")))
            {
                try
                {
                    string? path = p.MainModule?.FileName;
                    if (path == null || !path.StartsWith(Dir, StringComparison.OrdinalIgnoreCase)) continue;
                    p.CloseMainWindow();
                    if (!p.WaitForExit(2000)) { p.Kill(); p.WaitForExit(3000); }
                }
                catch { }
                finally { p.Dispose(); }
            }
        }

        private static void CopyWithRetry(string from, string to)
        {
            for (int i = 0; ; i++)
            {
                try { File.Copy(from, to, overwrite: true); return; }
                catch (IOException) when (i < 10) { Thread.Sleep(300); }
            }
        }

        /// <summary>Writes every "extra/..." resource next to the installed exe; a widgets.zip among them is unpacked there.</summary>
        private static void UnpackExtras()
        {
            var asm = typeof(Install).Assembly;
            foreach (string name in asm.GetManifestResourceNames().Where(n => n.StartsWith(ExtraPrefix, StringComparison.Ordinal)))
            {
                string rel = name[ExtraPrefix.Length..].Replace('/', Path.DirectorySeparatorChar).Replace('\\', Path.DirectorySeparatorChar);
                using Stream? s = asm.GetManifestResourceStream(name);
                if (s == null) continue;
                if (rel.Equals("widgets.zip", StringComparison.OrdinalIgnoreCase))
                {
                    using var zip = new ZipArchive(s, ZipArchiveMode.Read);
                    foreach (var e in zip.Entries.Where(e => e.Length > 0 || !e.FullName.EndsWith('/')))
                    {
                        string dest = Path.GetFullPath(Path.Combine(Dir, e.FullName));
                        if (!dest.StartsWith(Path.GetFullPath(Dir), StringComparison.OrdinalIgnoreCase)) continue;
                        Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
                        e.ExtractToFile(dest, overwrite: true);
                    }
                    continue;
                }
                string path = Path.Combine(Dir, rel);
                Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                using var f = File.Create(path);
                s.CopyTo(f);
            }
        }

        private static string StartMenuLink => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "AirBridge.lnk");
        private static string DesktopLink => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "AirBridge.lnk");

        private static void Shortcuts()
        {
            MakeLink(StartMenuLink);
            if (!File.Exists(DesktopLink)) MakeLink(DesktopLink);
        }

        private static void MakeLink(string path)
        {
            try
            {
                var link = (IShellLinkW)new ShellLink();
                link.SetPath(Exe);
                link.SetWorkingDirectory(Dir);
                link.SetIconLocation(Exe, 0);
                link.SetDescription("Your devices, one clipboard, one set of files");
                ((IPersistFile)link).Save(path, true);
            }
            catch (Exception ex) { Log.Warn($"Shortcut {path} not made: {ex.Message}"); }
        }

        /// <summary>The entry under Settings › Apps › Installed apps, with Uninstall.</summary>
        private static void RegisterUninstall()
        {
            using var k = Registry.CurrentUser.CreateSubKey(UninstallKey);
            k.SetValue("DisplayName", "AirBridge");
            k.SetValue("DisplayVersion", MyVersion.ToString(3));
            k.SetValue("Publisher", "Shazan Zaidi");
            k.SetValue("DisplayIcon", Exe);
            k.SetValue("InstallLocation", Dir);
            k.SetValue("UninstallString", $"\"{Exe}\" --uninstall");
            k.SetValue("URLInfoAbout", "https://github.com/ShazanZaidii/AirBridge");
            k.SetValue("NoModify", 1, RegistryValueKind.DWord);
            k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
            try
            {
                long bytes = Directory.EnumerateFiles(Dir, "*", SearchOption.AllDirectories).Sum(f => new FileInfo(f).Length);
                k.SetValue("EstimatedSize", (int)(bytes / 1024), RegistryValueKind.DWord);
            }
            catch { }
        }

        /// <summary>Installed apps › AirBridge › Uninstall. Your pairings and settings stay, so a reinstall finds them.</summary>
        private static void Uninstall()
        {
            var answer = MessageBox.Show("Remove AirBridge from this PC?\n\nYour paired devices and settings are kept, in case you install it again.",
                                         "Uninstall AirBridge", MessageBoxButton.OKCancel, MessageBoxImage.Question);
            if (answer != MessageBoxResult.OK) return;
            StopInstalled();
            Startup.Enabled = false;
            try
            {
                var pm = new PackageManager();
                foreach (var p in pm.FindPackagesForUser(string.Empty).Where(p => p.Id.Name is "AirBridge.Identity" or "AirBridge.Widgets"))
                    pm.RemovePackageAsync(p.Id.FullName).AsTask().Wait(TimeSpan.FromSeconds(20));
            }
            catch (Exception ex) { Log.Warn($"Uninstall: identity packages not removed: {ex.Message}"); }
            foreach (string l in new[] { StartMenuLink, DesktopLink }) { try { File.Delete(l); } catch { } }
            try { Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, throwOnMissingSubKey: false); } catch { }
            try { ShellIntegration.Unregister(); } catch { }
            // The folder holds this very exe: a short-lived cmd removes it once this process has exited.
            Process.Start(new ProcessStartInfo("cmd.exe", $"/c ping 127.0.0.1 -n 3 > nul & rmdir /s /q \"{Dir}\"")
            {
                CreateNoWindow = true, UseShellExecute = false, WindowStyle = ProcessWindowStyle.Hidden,
            });
        }

        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        private class ShellLink { }

        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder file, int max, IntPtr data, int flags);
            void GetIDList(out IntPtr idl);
            void SetIDList(IntPtr idl);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder name, int max);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string name);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder dir, int max);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string dir);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder args, int max);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string args);
            void GetHotkey(out short key);
            void SetHotkey(short key);
            void GetShowCmd(out int cmd);
            void SetShowCmd(int cmd);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder path, int max, out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path, int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path, int reserved);
            void Resolve(IntPtr hwnd, int flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string file);
        }
    }
}

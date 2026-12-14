using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using AirBridge.Net;

namespace AirBridge
{
    public enum FilterType { StartsWith, EndsWith, Contains }

    public class ClipboardFilter
    {
        public FilterType Type { get; set; }
        public string Keyword { get; set; } = "";
    }

    /// <summary>
    /// STA-side clipboard access: WM_CLIPBOARDUPDATE listener on a hidden window, safe get/set with retries,
    /// and the user's ignore filters (%APPDATA%\AirBridge\filters.json).
    /// </summary>
    public sealed class ClipboardManager
    {
        private const int WM_CLIPBOARDUPDATE = 0x031D;
        private HwndSource? _hwndSource;
        private IntPtr _hwnd;

        /// <summary>Raised on the STA thread with the new clipboard text.</summary>
        public event Action<string>? LocalTextChanged;
        /// <summary>Raised on the STA thread when the clipboard holds files and no text is wanted instead (docs/protocol.md 5.1).</summary>
        public event Action<IReadOnlyList<string>>? LocalFilesChanged;
        /// <summary>Raised on the STA thread with a picture on the clipboard, as PNG bytes (only when there is no text or file).</summary>
        public event Action<byte[]>? LocalImageChanged;

        public static List<ClipboardFilter> Filters { get; private set; } = new();
        private static readonly string SettingsPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "AirBridge", "filters.json");

        public ClipboardManager() => LoadFilters();

        public static void SaveFilters()
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(SettingsPath)!);
                File.WriteAllText(SettingsPath, JsonSerializer.Serialize(Filters));
            }
            catch (Exception ex) { Log.Error("Failed to save filters", ex); }
        }

        private static void LoadFilters()
        {
            try
            {
                if (File.Exists(SettingsPath))
                    Filters = JsonSerializer.Deserialize<List<ClipboardFilter>>(File.ReadAllText(SettingsPath)) ?? new();
            }
            catch { Filters = new(); }
        }

        public static bool ShouldIgnore(string text)
        {
            if (string.IsNullOrEmpty(text)) return true;
            foreach (var filter in Filters)
            {
                if (string.IsNullOrEmpty(filter.Keyword)) continue;
                if (filter.Type == FilterType.StartsWith && text.StartsWith(filter.Keyword, StringComparison.OrdinalIgnoreCase)) return true;
                if (filter.Type == FilterType.EndsWith && text.EndsWith(filter.Keyword, StringComparison.OrdinalIgnoreCase)) return true;
                if (filter.Type == FilterType.Contains && text.Contains(filter.Keyword, StringComparison.OrdinalIgnoreCase)) return true;
            }
            return false;
        }

        /// <summary>STA: attach the listener to a hidden window's handle (created without showing it).</summary>
        public void Start(Window hiddenWindow)
        {
            _hwnd = new WindowInteropHelper(hiddenWindow).EnsureHandle();
            _hwndSource = HwndSource.FromHwnd(_hwnd);
            _hwndSource.AddHook(HwndHook);
            if (!Win32.AddClipboardFormatListener(_hwnd)) Log.Warn("AddClipboardFormatListener failed");
        }

        public void Stop()
        {
            if (_hwnd != IntPtr.Zero) Win32.RemoveClipboardFormatListener(_hwnd);
            _hwndSource?.RemoveHook(HwndHook);
        }

        private IntPtr HwndHook(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (msg == WM_CLIPBOARDUPDATE)
            {
                try
                {
                    var snap = ReadSafe();
                    if (snap.Received) return IntPtr.Zero; // it came from another device: it ends here, it is never passed on
                    // Files win over text, text wins over an image (docs/protocol.md 5.1).
                    if (snap.Files is { Count: > 0 }) LocalFilesChanged?.Invoke(snap.Files);
                    else if (!string.IsNullOrEmpty(snap.Text)) LocalTextChanged?.Invoke(snap.Text);
                    else if (snap.Png != null) LocalImageChanged?.Invoke(snap.Png);
                }
                catch (Exception ex) { Log.Error("Clipboard change handling failed", ex); }
            }
            return IntPtr.Zero;
        }

        private readonly record struct Snapshot(string? Text, IReadOnlyList<string>? Files, byte[]? Png, bool Received = false);

        /// <summary>The mark on everything AirBridge puts on the clipboard for another device (docs/protocol.md 5 "No relaying").
        /// It stays with the copy, so it doesn't matter how long it sits there or how often it is looked at.</summary>
        private const string ReceivedFormat = "AirBridge.FromAnotherDevice";

        private static void Put(Action<DataObject> fill)
        {
            var data = new DataObject();
            fill(data);
            data.SetData(ReceivedFormat, "1");
            Clipboard.SetDataObject(data, copy: true);
        }

        /// <summary>STA: the text copied on this PC that is on the clipboard now, or null.</summary>
        public static string? CurrentText() => ReadSafe().Text;

        /// <summary>What is on the clipboard now: files, text or a picture. Password managers mark their copies with
        /// "ExcludeClipboardContentFromMonitorProcessing"; those are never read.</summary>
        private static Snapshot ReadSafe()
        {
            for (int i = 1; i <= 8; i++)
            {
                try
                {
                    var data = Clipboard.GetDataObject();
                    if (data == null || data.GetDataPresent("ExcludeClipboardContentFromMonitorProcessing")) return default;
                    if (data.GetDataPresent(ReceivedFormat)) return new Snapshot(null, null, null, Received: true);
                    if (Clipboard.ContainsFileDropList()) return new Snapshot(null, Clipboard.GetFileDropList().Cast<string>().ToList(), null);
                    if (Clipboard.ContainsText()) return new Snapshot(Clipboard.GetText(), null, null);
                    if (Clipboard.ContainsImage() && Clipboard.GetImage() is { } img) return new Snapshot(null, null, EncodePng(img));
                    return default;
                }
                catch (Exception) { Thread.Sleep(10 * i); } // clipboard busy (COMException/ExternalException)
            }
            Log.Warn("clipboard: another app kept it busy, this copy was not read");
            return default;
        }

        private static byte[] EncodePng(BitmapSource image)
        {
            var enc = new PngBitmapEncoder();
            enc.Frames.Add(BitmapFrame.Create(image));
            using var ms = new MemoryStream();
            enc.Save(ms);
            return ms.ToArray();
        }

        /// <summary>Puts a picture file on the clipboard as an image.</summary>
        public static bool TrySetImageFile(string path)
        {
            BitmapImage bmp;
            try
            {
                bmp = new BitmapImage();
                bmp.BeginInit();
                bmp.CacheOption = BitmapCacheOption.OnLoad;
                bmp.UriSource = new Uri(path);
                bmp.EndInit();
                bmp.Freeze();
            }
            catch (Exception ex) { Log.Warn($"Cannot read the received picture: {ex.Message}"); return false; }
            // Windows' clipboard history (Win+V) leaves out pictures that are too big for it: measured, 9.9 MB of pixels goes in and
            // 15 MB doesn't, and a phone's screenshot is 10 to 30. So a copy that fits first, which Win+V keeps, then the whole one.
            double bytes = bmp.PixelWidth * (double)bmp.PixelHeight * 4;
            if (bytes > HistoryBytes && SetImage(Smaller(path, bmp.PixelHeight * Math.Sqrt(HistoryBytes / bytes))))
            {
                uint mine = GetClipboardSequenceNumber();
                var later = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1000) };
                later.Tick += (_, _) =>
                {
                    later.Stop();
                    if (GetClipboardSequenceNumber() == mine && SetImage(bmp)) Log.Info($"clipboard: picture {bmp.PixelWidth}x{bmp.PixelHeight} ready to paste, a smaller copy in Win+V");
                };
                later.Start();
                return true;
            }
            if (SetImage(bmp)) { Log.Info($"clipboard: picture {bmp.PixelWidth}x{bmp.PixelHeight} ready to paste"); return true; }
            Log.Warn("Could not put the received picture on the clipboard");
            return false;
        }

        private const double HistoryBytes = 9.0 * 1024 * 1024;

        [System.Runtime.InteropServices.DllImport("user32.dll")]
        private static extern uint GetClipboardSequenceNumber();

        private static BitmapSource Smaller(string path, double height)
        {
            var b = new BitmapImage();
            b.BeginInit();
            b.CacheOption = BitmapCacheOption.OnLoad;
            b.DecodePixelHeight = Math.Max(1, (int)height);
            b.UriSource = new Uri(path);
            b.EndInit();
            b.Freeze();
            return b;
        }

        private static bool SetImage(BitmapSource picture)
        {
            for (int i = 0; i < 10; i++)
            {
                try { Put(d => d.SetImage(picture)); return true; }
                catch (Exception) { Thread.Sleep(30); }
            }
            return false;
        }

        public static bool TrySetText(string text)
        {
            for (int i = 0; i < 10; i++)
            {
                try { Put(d => d.SetText(text, TextDataFormat.UnicodeText)); return true; }
                catch (Exception) { Thread.Sleep(30); }
            }
            return false;
        }

        public static bool TrySetFiles(StringCollection paths)
        {
            for (int i = 0; i < 10; i++)
            {
                try { Put(d => d.SetFileDropList(paths)); return true; }
                catch (Exception) { Thread.Sleep(30); }
            }
            Log.Warn("Could not put received files on the clipboard");
            return false;
        }
    }
}

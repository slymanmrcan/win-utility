using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace DesktopPanel
{
    [StructLayout(LayoutKind.Sequential)]
    internal struct Box
    {
        public int Left, Top, Right, Bottom;

        public bool Covers(Box monitor)
        {
            return Left <= monitor.Left && Top <= monitor.Top &&
                   Right >= monitor.Right && Bottom >= monitor.Bottom;
        }
    }

    internal sealed class Display
    {
        public Box Bounds, Work;
        public bool Primary;
        public uint Dpi;

        public int PanelWidth(Settings settings)
        {
            return (int)Math.Round(settings.WidthDip * Dpi / 96.0);
        }

        public Box Placement(Settings settings, Box? reservation = null)
        {
            // Once registered, Work.Left includes our own strip. Only use it for overlays.
            var area = reservation ?? Work;
            if (!reservation.HasValue) area.Right = area.Left + PanelWidth(settings);
            area.Top = Math.Max(Math.Max(area.Top, Work.Top), Bounds.Top + settings.TopInsetPx);
            area.Bottom = Math.Min(area.Bottom, Work.Bottom);
            return area;
        }
    }

    internal static class Native
    {
        internal const uint Foreground = 3, Location = 0x800B;
        internal static readonly uint OwnPid = GetCurrentProcessId();
        internal static readonly uint TaskbarCreated = RegisterWindowMessage("TaskbarCreated");

        [StructLayout(LayoutKind.Sequential)]
        private struct MonitorInfo
        {
            public int Size;
            public Box Bounds, Work;
            public uint Flags;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct FileInfo
        {
            public IntPtr Icon;
            public int Index;
            public uint Attributes;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 80)] public string Type;
        }

        // The native x64 INPUT union is 32 bytes, aligned on an 8-byte boundary.
        [StructLayout(LayoutKind.Explicit, Size = 40)]
        private struct Input
        {
            [FieldOffset(0)] public uint Type;
            [FieldOffset(8)] public ushort Key;
            [FieldOffset(12)] public uint Flags;
        }

        internal delegate bool EnumProc(IntPtr hwnd, IntPtr data);
        private delegate bool MonitorProc(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);
        internal delegate void EventProc(IntPtr hook, uint evt, IntPtr hwnd, int obj, int child, uint thread, uint time);

        [DllImport("user32.dll")] internal static extern bool EnumWindows(EnumProc callback, IntPtr data);
        [DllImport("user32.dll")] internal static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] internal static extern bool IsWindowVisible(IntPtr hwnd);
        [DllImport("user32.dll")] internal static extern bool IsIconic(IntPtr hwnd);
        [DllImport("user32.dll")] internal static extern IntPtr GetWindow(IntPtr hwnd, uint cmd);
        [DllImport("user32.dll")] internal static extern int GetWindowLongW(IntPtr hwnd, int index);
        [DllImport("user32.dll")] internal static extern bool ShowWindowAsync(IntPtr hwnd, int cmd);
        [DllImport("user32.dll")] internal static extern bool SetForegroundWindow(IntPtr hwnd);
        [DllImport("user32.dll")] internal static extern bool FlashWindow(IntPtr hwnd, bool invert);
        [DllImport("user32.dll")] internal static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
        [DllImport("user32.dll")] internal static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr module, EventProc handler, uint process, uint thread, uint flags);
        [DllImport("user32.dll")] internal static extern bool UnhookWinEvent(IntPtr hook);
        [DllImport("user32.dll")] internal static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] private static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonitorProc callback, IntPtr data);
        [DllImport("user32.dll")] private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);
        [DllImport("shcore.dll")] private static extern int GetDpiForMonitor(IntPtr monitor, int type, out uint x, out uint y);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int limit);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr hwnd, StringBuilder text, int limit);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] internal static extern uint RegisterWindowMessage(string message);
        [DllImport("user32.dll")] internal static extern bool GetWindowRect(IntPtr hwnd, out Box box);
        [DllImport("user32.dll")] private static extern IntPtr GetClassLongPtrW(IntPtr hwnd, int index);
        [DllImport("user32.dll")] private static extern IntPtr SendMessageTimeoutW(IntPtr hwnd, uint msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);
        [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] private static extern uint SendInput(uint count, Input[] keys, int size);
        [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
        [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out int value, int size);
        [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out Box value, int size);
        [DllImport("kernel32.dll")] private static extern uint GetCurrentProcessId();
        [DllImport("kernel32.dll")] private static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
        [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern bool QueryFullProcessImageName(IntPtr process, uint flags, StringBuilder path, ref int count);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)] private static extern int GetApplicationUserModelId(IntPtr process, ref uint size, StringBuilder id);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr SHGetFileInfo(string path, uint attrs, out FileInfo info, uint size, uint flags);

        public static List<Display> Displays()
        {
            var displays = new List<Display>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, dc, rect, data) => {
                var info = new MonitorInfo { Size = Marshal.SizeOf(typeof(MonitorInfo)) };
                if (GetMonitorInfo(monitor, ref info))
                {
                    uint x, y;
                    if (GetDpiForMonitor(monitor, 0, out x, out y) != 0 || x == 0) x = 96;
                    displays.Add(new Display { Bounds = info.Bounds, Work = info.Work,
                        Primary = (info.Flags & 1) != 0, Dpi = x });
                }
                return true;
            }, IntPtr.Zero);
            return displays;
        }

        public static string Title(IntPtr hwnd)
        {
            var title = new StringBuilder(512);
            GetWindowText(hwnd, title, title.Capacity);
            return title.ToString();
        }

        public static string ClassName(IntPtr hwnd)
        {
            var name = new StringBuilder(256);
            GetClassName(hwnd, name, name.Capacity);
            return name.ToString();
        }

        public static bool Cloaked(IntPtr hwnd)
        {
            int value;
            return DwmGetWindowAttribute(hwnd, 14, out value, 4) == 0 && value != 0;
        }

        public static Box? FullscreenBounds(IntPtr hwnd)
        {
            if (hwnd == IntPtr.Zero || !IsWindowVisible(hwnd) || IsIconic(hwnd) || Cloaked(hwnd)) return null;
            switch (ClassName(hwnd))
            {
                case "Progman": case "WorkerW": case "Shell_TrayWnd": case "Shell_SecondaryTrayWnd":
                    return null;
            }
            Box bounds;
            if (DwmGetWindowAttribute(hwnd, 9, out bounds, 16) != 0 && !GetWindowRect(hwnd, out bounds)) return null;
            return bounds;
        }

        public static string ProcessPath(uint pid, out string appId)
        {
            appId = null;
            IntPtr process = OpenProcess(0x1000, false, pid); // PROCESS_QUERY_LIMITED_INFORMATION
            if (process == IntPtr.Zero) return null;
            try
            {
                var path = new StringBuilder(1024);
                int count = path.Capacity;
                if (!QueryFullProcessImageName(process, 0, path, ref count)) return null;
                uint size = 256;
                var id = new StringBuilder((int)size);
                if (GetApplicationUserModelId(process, ref size, id) == 0) appId = id.ToString();
                return path.ToString();
            }
            finally { CloseHandle(process); }
        }

        public static ImageSource IconFor(IntPtr hwnd, string path)
        {
            IntPtr icon = IntPtr.Zero;
            bool owned = false;
            if (hwnd != IntPtr.Zero)
            {
                IntPtr result;
                // WM_GETICON returns a borrowed HICON. Bound the wait for hung apps.
                if (SendMessageTimeoutW(hwnd, 0x7F, new IntPtr(1), IntPtr.Zero, 2, 35, out result) != IntPtr.Zero)
                    icon = result;
                if (icon == IntPtr.Zero) icon = GetClassLongPtrW(hwnd, -14);
            }
            if (icon == IntPtr.Zero && Pin.LocalExecutable(path))
            {
                FileInfo info;
                if (SHGetFileInfo(path, 0, out info, (uint)Marshal.SizeOf(typeof(FileInfo)), 0x100) != IntPtr.Zero)
                {
                    icon = info.Icon;
                    owned = true;
                }
            }
            if (icon == IntPtr.Zero) return null;
            try
            {
                var bitmap = Imaging.CreateBitmapSourceFromHIcon(icon, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
                bitmap.Freeze();
                return bitmap;
            }
            catch (ArgumentException) { return null; }
            catch (COMException) { return null; }
            finally { if (owned) DestroyIcon(icon); }
        }

        // Only for explicit Start, Search and tray presses. No persistent hotkeys.
        public static bool ShellShortcut(ushort key)
        {
            foreach (int modifier in new[] { 0x10, 0x11, 0x12, 0x5B, 0x5C })
                if (GetAsyncKeyState(modifier) < 0) return false;
            var keys = new List<Input> { new Input { Type = 1, Key = 0x5B } };
            if (key != 0)
            {
                keys.Add(new Input { Type = 1, Key = key });
                keys.Add(new Input { Type = 1, Key = key, Flags = 2 });
            }
            keys.Add(new Input { Type = 1, Key = 0x5B, Flags = 2 });
            return SendInput((uint)keys.Count, keys.ToArray(), Marshal.SizeOf(typeof(Input))) == keys.Count;
        }
    }
}

using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace MonitorPanel
{
    internal static class Native
    {
        [StructLayout(LayoutKind.Sequential)]
        internal struct Rect { internal int Left, Top, Right, Bottom; }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct Info
        {
            internal int Size;
            internal Rect Bounds, Work;
            internal uint Flags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] internal string Device;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct Device
        {
            internal int Size;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] internal string Name;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] internal string Description;
            internal uint Flags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] internal string Id;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] internal string Key;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct Physical
        {
            internal IntPtr Handle;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] internal string Description;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct Pixel { internal int X, Y; }

        private delegate bool Callback(IntPtr monitor, IntPtr dc, IntPtr bounds, IntPtr data);

        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, Callback callback, IntPtr data);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool GetMonitorInfo(IntPtr monitor, ref Info info);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplayDevices(string name, uint index, ref Device device, uint flags);
        [DllImport("user32.dll")]
        private static extern bool GetCursorPos(out Pixel pixel);
        [DllImport("user32.dll")]
        private static extern IntPtr MonitorFromPoint(Pixel pixel, uint flags);
        [DllImport("user32.dll")]
        private static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
        [DllImport("dxva2.dll")]
        private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr monitor, out uint count);
        [DllImport("dxva2.dll")]
        private static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr monitor, uint count, [Out] Physical[] items);
        [DllImport("dxva2.dll")]
        private static extern bool DestroyPhysicalMonitors(uint count, [In] Physical[] items);
        [DllImport("dxva2.dll")]
        private static extern bool GetMonitorBrightness(IntPtr handle, out uint min, out uint value, out uint max);
        [DllImport("dxva2.dll")]
        private static extern bool SetMonitorBrightness(IntPtr handle, uint value);

        private static Info GetInfo(IntPtr monitor)
        {
            var info = new Info { Size = Marshal.SizeOf(typeof(Info)) };
            if (!GetMonitorInfo(monitor, ref info)) throw new InvalidOperationException("Ekran bulunamadı.");
            return info;
        }

        internal static Rect WorkArea()
        {
            Pixel point;
            GetCursorPos(out point);
            return GetInfo(MonitorFromPoint(point, 2)).Work;
        }

        internal static void Place(Window window, Rect work)
        {
            var source = PresentationSource.FromVisual(window);
            if (source == null) return;
            double dpi = source.CompositionTarget.TransformToDevice.M11;
            window.MaxHeight = Math.Max(120, (work.Bottom - work.Top) / dpi - 24);
            int width = (int)Math.Ceiling(window.Width * dpi);
            SetWindowPos(new WindowInteropHelper(window).Handle, IntPtr.Zero,
                Math.Max(work.Left, work.Right - width - (int)(12 * dpi)), work.Top + (int)(10 * dpi),
                0, 0, 0x15); // Move only, without activating or changing the Z order.
        }

        internal sealed class Screen
        {
            internal IntPtr Monitor;
            internal string Device;
            internal bool Primary;
            internal readonly List<string> Ids = new List<string>();
        }

        // DISPLAY_DEVICE.DeviceID is a monitor interface path. WMI uses the same PnP
        // instance with backslashes and an additional numeric instance suffix.
        internal static string InstanceId(string path)
        {
            if (String.IsNullOrEmpty(path)) return "";
            string[] parts = path.Split('#');
            if (parts.Length < 4 || !parts[0].Equals(@"\\?\DISPLAY", StringComparison.OrdinalIgnoreCase))
                return "";
            return (@"DISPLAY\" + parts[1] + @"\" + parts[2]).ToUpperInvariant();
        }

        internal static List<Screen> Screens()
        {
            var monitors = new List<IntPtr>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data) {
                monitors.Add(monitor);
                return true;
            }, IntPtr.Zero);
            var screens = new List<Screen>();
            foreach (var monitor in monitors)
            {
                Info info = GetInfo(monitor);
                var screen = new Screen { Monitor = monitor, Device = info.Device, Primary = (info.Flags & 1) != 0 };
                var device = new Device { Size = Marshal.SizeOf(typeof(Device)) };
                for (uint i = 0; EnumDisplayDevices(info.Device, i, ref device, 1); i++)
                    if ((device.Flags & 1) != 0) screen.Ids.Add(InstanceId(device.Id));
                screens.Add(screen);
            }
            return screens;
        }

        internal static int Ddc(Screen screen, int? change)
        {
            uint count;
            if (screen.Ids.Count != 1 || !GetNumberOfPhysicalMonitorsFromHMONITOR(screen.Monitor, out count) || count != 1)
                throw new InvalidOperationException("Ekran tek başına seçilemedi.");
            var items = new Physical[1];
            if (!GetPhysicalMonitorsFromHMONITOR(screen.Monitor, count, items))
                throw new InvalidOperationException("Ekrana erişilemedi.");
            try
            {
                uint min, current, max;
                var handle = items[0].Handle;
                if (!GetMonitorBrightness(handle, out min, out current, out max) || min >= max || current < min || current > max)
                    throw new InvalidOperationException("Monitör menüsünde DDC/CI ayarını kontrol et.");
                if (change.HasValue)
                {
                    uint target = Hardware.Raw(change.Value, min, max);
                    if (target != current)
                    {
                        if (!SetMonitorBrightness(handle, target))
                            throw new InvalidOperationException("Monitör yeni değeri kabul etmedi.");
                        if (!GetMonitorBrightness(handle, out min, out current, out max) || min >= max || current < min || current > max)
                            throw new InvalidOperationException("Parlaklık doğrulanamadı. Yenile.");
                    }
                }
                return Hardware.Percent(current, min, max);
            }
            finally { DestroyPhysicalMonitors(count, items); }
        }
    }
}

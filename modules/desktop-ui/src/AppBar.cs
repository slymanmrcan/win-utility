using System;
using System.Runtime.InteropServices;

namespace DesktopPanel
{
    // One shell registration per monitor. Windows owns the work area.
    internal sealed class AppBar : IDisposable
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct AppBarData
        {
            public int Size;
            public IntPtr Window;
            public uint Callback, Edge;
            public Box Rect;
            public IntPtr Param;
        }

        [DllImport("shell32.dll")]
        private static extern UIntPtr SHAppBarMessage(uint message, ref AppBarData data);

        private const uint New = 0, Remove = 1, QueryPos = 2, SetPos = 3;
        private const uint Activate = 6, WindowPosChanged = 9;
        private const int StateChanged = 0, PositionChanged = 1;
        private static readonly uint Callback = Native.RegisterWindowMessage("Win11Kit.DesktopPanel.AppBar");
        private readonly IntPtr handle;
        private bool registered;
        private Box? reserved;

        internal AppBar(IntPtr window) { handle = window; }

        private AppBarData Data()
        {
            return new AppBarData {
                Size = Marshal.SizeOf(typeof(AppBarData)), Window = handle,
                Callback = Callback, Edge = 0 // ABE_LEFT
            };
        }

        internal Box? Reserve(Display monitor, int width)
        {
            var data = Data();
            if (!registered)
            {
                if (Callback == 0 || SHAppBarMessage(New, ref data) == UIntPtr.Zero) return null;
                registered = true;
            }

            // Start at the physical monitor edge, even with a negative origin.
            // QueryPos accounts for other registered bars, including YASB.
            data.Rect = monitor.Bounds;
            data.Rect.Right = data.Rect.Left + width;
            SHAppBarMessage(QueryPos, ref data);
            data.Rect.Right = data.Rect.Left + width;
            // SetPos notifies other bars. Skip identical requests so displays
            // do not repeatedly trigger each other's layout callbacks.
            if (!reserved.HasValue || !reserved.Value.Equals(data.Rect))
            {
                SHAppBarMessage(SetPos, ref data);
                reserved = data.Rect;
            }
            return reserved;
        }

        internal bool NeedsLayout(int message, IntPtr parameter)
        {
            if (message == Native.TaskbarCreated)
            {
                // Re-register after Explorer restarts. This broadcast can also
                // occur after a DPI change while the old registration exists.
                Dispose();
                return true;
            }
            if (!registered) return false;
            if (message == Callback)
                return parameter.ToInt64() == StateChanged || parameter.ToInt64() == PositionChanged;
            if (message == 0x0006 || message == 0x0047) // WM_ACTIVATE / WM_WINDOWPOSCHANGED
            {
                var data = Data();
                SHAppBarMessage(message == 0x0006 ? Activate : WindowPosChanged, ref data);
            }
            return false;
        }

        public void Dispose()
        {
            if (!registered) return;
            registered = false;
            reserved = null;
            var data = Data();
            SHAppBarMessage(Remove, ref data);
        }
    }
}

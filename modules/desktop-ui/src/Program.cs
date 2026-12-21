using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Versioning;
using System.Threading;
using System.Windows;
using System.Windows.Markup;
using System.Windows.Threading;

[assembly: TargetFramework(".NETFramework,Version=v4.8")]

namespace DesktopPanel
{
    internal sealed class Controller : IDisposable
    {
        internal readonly Settings Config;
        internal readonly Pins Pinned;
        internal readonly List<PanelWindow> Panels = new List<PanelWindow>();
        private readonly Tasks tasks = new Tasks();
        private readonly Native.EventProc callback;
        private readonly List<IntPtr> hooks = new List<IntPtr>();
        private readonly DispatcherTimer deferred;
        private readonly bool offscreen;
        private bool layoutChanged, rebuilding, disposed;
        private IntPtr active;
        internal int Refreshes { get; private set; }

        internal Controller(Settings config, Pins pins, bool test)
        {
            Config = config;
            Pinned = pins;
            offscreen = test;
            callback = OnEvent;
            deferred = new DispatcherTimer(DispatcherPriority.Background) { Interval = TimeSpan.FromMilliseconds(100) };
            deferred.Tick += (s, e) => {
                deferred.Stop();
                Refresh();
            };
        }

        internal void Start()
        {
            // Foreground, minimize, object destroy/show/hide, location and name.
            Subscribe(Native.Foreground, Native.Foreground);
            Subscribe(0x16, 0x17);
            Subscribe(0x8001, 0x8003);
            Subscribe(Native.Location, 0x800C);
            layoutChanged = true;
            Refresh();
        }

        private void Subscribe(uint first, uint last)
        {
            // OUTOFCONTEXT | SKIPOWNPROCESS. Keep the delegate rooted until unhook.
            var hook = Native.SetWinEventHook(first, last, IntPtr.Zero, callback, 0, 0, 2);
            if (hook == IntPtr.Zero) throw new InvalidOperationException("Cannot subscribe to window events.");
            hooks.Add(hook);
        }

        private void OnEvent(IntPtr hook, uint evt, IntPtr hwnd, int obj, int child, uint thread, uint time)
        {
            if (disposed || hwnd == IntPtr.Zero || obj != 0 || child != 0) return;
            if (evt == Native.Location && hwnd != Native.GetForegroundWindow()) return;
            if (evt >= 0x8000 && (Native.GetWindowLongW(hwnd, -16) & 0x40000000) != 0) return;
            Schedule(false);
        }

        internal void Schedule(bool layout)
        {
            if (disposed) return;
            layoutChanged |= layout;
            if (!deferred.IsEnabled) deferred.Start();
        }

        internal void Edit(Pin pin, int index)
        {
            Pinned.Edit(pin, index);
            Schedule(false);
        }

        private void Layout()
        {
            var displays = Native.Displays().Where(d => Config.Monitors == "all" || d.Primary).ToList();
            if (displays.Count == 0)
            {
                if (Panels.Count == 0) throw new InvalidOperationException("No desktop display is available.");
                return;
            }
            rebuilding = true;
            try
            {
                foreach (var panel in Panels.ToArray())
                {
                    // Registering changes Work. Recreating the HWND on each change
                    // would cause an endless cycle of releasing and reserving space.
                    var match = displays.FirstOrDefault(d => d.Bounds.Equals(panel.Monitor.Bounds));
                    if (match != null)
                    {
                        displays.Remove(match);
                        panel.Place(match);
                    }
                    else
                    {
                        Panels.Remove(panel);
                        panel.Close();
                    }
                }
                foreach (var display in displays)
                {
                    var panel = new PanelWindow(this, display, offscreen);
                    panel.Closed += (s, e) => {
                        if (!rebuilding && !disposed) Application.Current.Shutdown();
                    };
                    Panels.Add(panel);
                    panel.Show();
                    panel.Place();
                }
            }
            finally { rebuilding = false; }
        }

        private void Refresh()
        {
            Refreshes++;
            IntPtr foreground = Native.GetForegroundWindow();
            uint pid;
            Native.GetWindowThreadProcessId(foreground, out pid);
            // Keep the last external selection while our own buttons or menus have focus.
            if (pid != Native.OwnPid) active = foreground;
            if (layoutChanged)
            {
                layoutChanged = false;
                Layout();
            }
            Box? full = Config.HideOnFullscreen ? Native.FullscreenBounds(active) : null;
            var groups = tasks.Read(Pinned, active);
            foreach (var panel in Panels)
            {
                bool hide = !offscreen && full.HasValue && full.Value.Covers(panel.Monitor.Bounds);
                if (hide && panel.IsVisible) panel.Hide();
                if (!hide && !panel.IsVisible) { panel.Show(); panel.Place(); }
                panel.Refresh(groups);
            }
        }

        public void Dispose()
        {
            if (disposed) return;
            disposed = true;
            deferred.Stop();
            foreach (var hook in hooks) Native.UnhookWinEvent(hook);
            hooks.Clear();
            foreach (var panel in Panels) panel.Close();
            Panels.Clear();
        }
    }

    internal static class Program
    {
        internal static readonly string Root = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, ".."));

        internal static Application CreateApp()
        {
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("Graphite.xaml"))
                app.Resources = (ResourceDictionary)XamlReader.Load(stream);
            return app;
        }

        internal static Settings LoadSettings(string[] args)
        {
            var config = Settings.Load(Path.Combine(Root, "config", "panel.json"));
            if (args.Contains("--raycast")) config.Search = "raycast";
            return config;
        }

        [STAThread]
        private static int Main(string[] args)
        {
            bool first;
            using (var instance = new Mutex(true, @"Local\Win11Kit.DesktopPanel.Preview", out first))
            {
                if (!first) return 0;
                try
                {
                    var config = LoadSettings(args);
                    var pins = new Pins(Path.Combine(Root, "state", "pins.json"));
                    var app = CreateApp();
                    using (var controller = new Controller(config, pins, false))
                    {
                        controller.Start();
                        return app.Run();
                    }
                }
                catch (Exception error)
                {
                    MessageBox.Show(error.GetBaseException().Message, "Desktop Panel", MessageBoxButton.OK, MessageBoxImage.Error);
                    return 1;
                }
            }
        }
    }
}

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace DesktopPanel
{
    internal static class PanelTests
    {
        private static void Check(bool value, string message)
        {
            if (!value) throw new InvalidOperationException(message);
            Console.WriteLine("PASS " + message);
        }

        private static void VerifyGeometry(Settings config)
        {
            var display = new Display {
                Bounds = new Box { Left = -1920, Top = -120, Right = 0, Bottom = 960 },
                Work = new Box { Left = -1872, Top = -90, Right = 0, Bottom = 912 },
                Dpi = 120
            };
            var area = display.Placement(config);
            Check(area.Top == -90 && area.Left == -1872 && area.Bottom == 912 &&
                area.Right - area.Left == 65, "125% DPI, left taskbar and existing top inset on a negative origin");
            display.Dpi = 96;
            display.Work = display.Bounds;
            area = display.Placement(config);
            Check(area.Top == -90 && area.Right - area.Left == 52, "100% DPI and unreserved top inset");
            var slot = area;
            display.Work.Left = slot.Right;
            Check(display.Placement(config, slot).Equals(slot), "no second inset after AppBar updates the work area");
            Check(display.Placement(config).Left == slot.Right, "overlay respects existing reservations");
            Check(!area.Covers(display.Bounds) && display.Bounds.Covers(display.Bounds) &&
                !display.Bounds.Covers(new Box { Left = 0, Right = 1920, Bottom = 1080 }),
                "fullscreen only on the covered display");
        }

        private static void VerifyTaskStyles()
        {
            Check(!Tasks.IsTaskStyle(0x080C0080, false), "Raycast background helper is excluded");
            Check(!Tasks.IsTaskStyle(0x00040080, false) && !Tasks.IsTaskStyle(0x08040000, false),
                "app window flag cannot promote a tool or non-activating window");
            Check(Tasks.IsTaskStyle(0, false) && Tasks.IsTaskStyle(0x00240100, false),
                "ordinary and explicit app windows remain in the dock");
            Check(!Tasks.IsTaskStyle(0, true) && Tasks.IsTaskStyle(0x00040000, true),
                "owned windows still need an explicit app window flag");
        }

        private static void VerifyPins(string file)
        {
            var pins = new Pins(file);
            Check(!File.Exists(file) && pins.Items.Count == 1, "opening the preview does not write state");
            var first = pins.Items.First();
            var other = new Pin { Path = Path.Combine(Environment.SystemDirectory, "notepad.exe") };
            pins.Edit(other, 1);
            pins.Edit(other, 0);
            var saved = new Pins(file);
            Check(saved.Items.Count == 2 && saved.Items[0].Key == other.Key, "reorder and restore without duplicates");
            saved.Edit(other, -1);
            saved.Edit(first, -1);
            Check(!new Pins(file).Items.Any(), "explicit empty pin list survives restart");
            Check(!Pin.LocalExecutable(@"\\host\app.exe") && !Pin.LocalExecutable("data.bat") &&
                !(new Pin { Path = other.Path, AppId = "x!y /arg" }).Valid, "invalid pin targets rejected");
        }

        private static IEnumerable<T> Descendants<T>(DependencyObject parent) where T : DependencyObject
        {
            for (int i = 0; i < VisualTreeHelper.GetChildrenCount(parent); i++)
            {
                var child = VisualTreeHelper.GetChild(parent, i);
                if (child is T) yield return (T)child;
                foreach (var nested in Descendants<T>(child)) yield return nested;
            }
        }

        private static void RenderSample(PanelWindow window)
        {
            // Render only synthetic groups with local Windows icons. No user window titles.
            var groups = new List<Group>();
            foreach (var path in new[] {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"),
                Path.Combine(Environment.SystemDirectory, "notepad.exe"),
                Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                Path.Combine(Environment.SystemDirectory, "Taskmgr.exe")
            })
            {
                var pin = new Pin { Path = path };
                var group = new Group { Key = pin.Key, App = pin, Icon = Native.IconFor(IntPtr.Zero, path),
                    Active = groups.Count == 1, Pinned = groups.Count < 2 };
                group.Windows.Add(new TaskWindow { Title = pin.Label });
                groups.Add(group);
            }
            window.Width = 52;
            window.Height = 660;
            window.Refresh(groups);
            window.UpdateLayout();
            var buttons = Descendants<Button>(window).ToArray();
            Check(buttons.Count(b => b.Tag is Group) == 4 && buttons.Any(b => (string)b.ToolTip == "Panel menu / Exit"),
                "running apps and exit button rendered");
            Check(groups.All(g => g.Icon != null), "Windows shell icons resolved");
            var content = (FrameworkElement)window.Content;
            double scale = 2;
            var image = new RenderTargetBitmap((int)Math.Ceiling(content.ActualWidth * scale),
                (int)Math.Ceiling(content.ActualHeight * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            image.Render(content);
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(image));
            using (var file = File.Create(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "PanelSample.png")))
                encoder.Save(file);
        }

        private static void Pump(int seconds)
        {
            var frame = new DispatcherFrame();
            var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
            timer.Tick += (s, e) => { timer.Stop(); frame.Continue = false; };
            timer.Start();
            Dispatcher.PushFrame(frame);
        }

        private static void CheckMaximized(Display screen)
        {
            // Exercise Windows maximization on our own transparent test window.
            var probe = new Window {
                Width = 240, Height = 160, Opacity = 0, ShowActivated = false,
                ShowInTaskbar = false, WindowStartupLocation = WindowStartupLocation.Manual
            };
            try
            {
                probe.Show();
                var handle = new WindowInteropHelper(probe).Handle;
                Native.SetWindowPos(handle, IntPtr.Zero, screen.Work.Left + 20, screen.Work.Top + 20,
                    320, 220, 0x14);
                probe.WindowState = WindowState.Maximized;
                Pump(1);
                var visible = Native.FullscreenBounds(handle);
                Check(visible.HasValue && Math.Abs(visible.Value.Left - screen.Work.Left) <= 1,
                    "maximized frame begins at " + (visible.HasValue ? visible.Value.Left.ToString() : "unknown") +
                    ", work area starts at " + screen.Work.Left);
            }
            finally { probe.Close(); }
        }

        private static void CheckRunningPanels(Settings config)
        {
            var pending = Native.Displays().Where(d => config.Monitors == "all" || d.Primary).ToList();
            var handles = new List<IntPtr>();
            Native.EnumWindows((hwnd, data) => {
                if (Native.IsWindowVisible(hwnd) && Native.Title(hwnd) == "Desktop Panel")
                {
                    uint pid;
                    string id;
                    Native.GetWindowThreadProcessId(hwnd, out pid);
                    string path = Native.ProcessPath(pid, out id);
                    if (String.Equals(Path.GetFileName(path), "DesktopPanel.exe", StringComparison.OrdinalIgnoreCase))
                        handles.Add(hwnd);
                }
                return true;
            }, IntPtr.Zero);
            Check(pending.Count > 0 && handles.Count == pending.Count, "one running panel per configured display");
            foreach (var hwnd in handles)
            {
                Box bounds;
                Check(Native.GetWindowRect(hwnd, out bounds), "running panel bounds available");
                var screen = pending.Single(d => d.Bounds.Left <= bounds.Left && d.Bounds.Right >= bounds.Right &&
                    d.Bounds.Top <= bounds.Top && d.Bounds.Bottom >= bounds.Bottom);
                pending.Remove(screen);
                Check(bounds.Right == screen.Work.Left && bounds.Right - bounds.Left == screen.PanelWidth(config) &&
                    bounds.Top == Math.Max(screen.Work.Top, screen.Bounds.Top + config.TopInsetPx) &&
                    bounds.Bottom == screen.Work.Bottom,
                    "running panel meets work area at " + bounds.Right + " on " + screen.Dpi + " DPI display");
                CheckMaximized(screen);
            }
        }

        // Opt in explicitly. This temporarily changes real work areas on the desktop.
        private static void VerifyAppBars(Settings config, string file)
        {
            Check(config.ReserveSpace, "ReserveSpace enabled");
            var before = Native.Displays();
            using (var controller = new Controller(config, new Pins(file), false))
            {
                controller.Start();
                Pump(1);
                var initial = controller.Panels.ToArray();
                for (int i = 0; i < 3; ++i) controller.Schedule(true);
                Pump(1);
                Check(initial.SequenceEqual(controller.Panels), "stable HWNDs after work area notifications");
                foreach (var panel in controller.Panels)
                {
                    var screen = Native.Displays().Single(d => d.Bounds.Equals(panel.Monitor.Bounds));
                    var original = before.Single(d => d.Bounds.Equals(screen.Bounds));
                    var expected = original.Placement(config);
                    Box actual;
                    Check(Native.GetWindowRect(new WindowInteropHelper(panel).Handle, out actual), "panel bounds available");
                    Console.WriteLine("DPI {0}, panel [{1},{2},{3},{4}], work [{5},{6},{7},{8}]",
                        screen.Dpi, actual.Left, actual.Top, actual.Right, actual.Bottom,
                        screen.Work.Left, screen.Work.Top, screen.Work.Right, screen.Work.Bottom);
                    Check(actual.Equals(expected) && actual.Right == screen.Work.Left &&
                        screen.Work.Top == original.Work.Top && screen.Work.Bottom == original.Work.Bottom &&
                        screen.Work.Right == original.Work.Right, "exactly one strip reserved, other edges unchanged");
                    CheckMaximized(screen);
                }
            }
            Pump(1);
            var after = Native.Displays();
            Check(before.All(d => after.Any(a => a.Bounds.Equals(d.Bounds) && a.Work.Equals(d.Work))),
                "all work areas restored on exit");
        }

        private static void Measure(Controller controller, int seconds)
        {
            using (var process = Process.GetCurrentProcess())
            {
                int before = controller.Refreshes;
                var cpu = process.TotalProcessorTime;
                var clock = Stopwatch.StartNew();
                Pump(seconds);
                clock.Stop();
                process.Refresh();
                var used = process.TotalProcessorTime - cpu;
                Console.WriteLine("Off-screen sample: {0:F1}s, {1} refreshes, {2:F3}% CPU ({3} logical processors), {4:F1} MiB working set, {5:F1} MiB private bytes",
                    clock.Elapsed.TotalSeconds, controller.Refreshes - before,
                    100 * used.TotalSeconds / (Environment.ProcessorCount * clock.Elapsed.TotalSeconds),
                    Environment.ProcessorCount, process.WorkingSet64 / 1048576.0, process.PrivateMemorySize64 / 1048576.0);
            }
        }

        [STAThread]
        private static int Main(string[] args)
        {
            var temp = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, Guid.NewGuid().ToString("N") + ".json");
            try
            {
                var config = Settings.Load(Path.Combine(Program.Root, "config", "panel.json"));
                Check(Program.LoadSettings(new[] { "--raycast" }).Search == "raycast" &&
                    Program.LoadSettings(new string[0]).Search == config.Search, "Raycast override lasts one launch");
                VerifyGeometry(new Settings { WidthDip = 52, TopInsetPx = 30 });
                VerifyTaskStyles();
                VerifyPins(temp);
                File.Delete(temp);
                var app = Program.CreateApp();
                if (args.Contains("--check-running"))
                {
                    CheckRunningPanels(config);
                    app.Shutdown();
                    return 0;
                }
                if (args.Contains("--appbar"))
                {
                    if (Process.GetProcessesByName("DesktopPanel").Any(p => p.SessionId == Process.GetCurrentProcess().SessionId))
                        throw new InvalidOperationException("Exit Desktop Panel before using --appbar, or use --check-running.");
                    VerifyAppBars(config, temp);
                    app.Shutdown();
                    return 0;
                }
                using (var controller = new Controller(config, new Pins(temp), true))
                {
                    var baseline = Native.Displays();
                    controller.Start();
                    Pump(2);
                    var monitors = Native.Displays();
                    Check(baseline.All(d => monitors.Any(m => m.Bounds.Equals(d.Bounds) &&
                        m.Work.Equals(d.Work))), "off-screen tests never reserve space");
                    Console.WriteLine("Detected DPI: " + String.Join(", ", monitors.Select(d => d.Dpi)));
                    Check(controller.Panels.Count == (config.Monitors == "all" ? monitors.Count : 1),
                        "expected panel count: " + controller.Panels.Count);
                    Check(controller.Panels.All(w => w.IsVisible && !w.IsActive && !w.Topmost && !w.ShowInTaskbar),
                        "off-screen panels are non-activating and absent from the taskbar");
                    if (args.Contains("--measure")) Measure(controller, 60);
                    RenderSample(controller.Panels.First());
                    controller.Schedule(true);
                    Pump(1);
                    Check(!File.Exists(temp), "layout refresh has no state writes");
                }
                app.Shutdown();
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine(error);
                return 1;
            }
            finally { if (File.Exists(temp)) File.Delete(temp); }
        }
    }
}

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Media;

namespace DesktopPanel
{
    internal sealed class Settings
    {
        public int WidthDip { get; set; }
        public bool ReserveSpace { get; set; }
        public int TopInsetPx { get; set; }
        public string Monitors { get; set; }
        public string Search { get; set; }
        public bool HideOnFullscreen { get; set; }

        public static Settings Load(string file)
        {
            var config = new JavaScriptSerializer().Deserialize<Settings>(File.ReadAllText(file));
            if (config == null || config.WidthDip < 48 || config.WidthDip > 56 ||
                config.TopInsetPx < 0 || config.TopInsetPx > 256 ||
                !new[] { "all", "primary" }.Contains(config.Monitors) ||
                !new[] { "windows", "raycast", "off" }.Contains(config.Search))
                throw new InvalidDataException("Invalid panel.json. See the desktop-ui README for valid values.");
            return config;
        }
    }

    internal sealed class Pin
    {
        public string Path { get; set; }
        public string AppId { get; set; }

        internal string Key { get { return String.IsNullOrEmpty(AppId) ? Path : AppId; } }
        internal string Label
        {
            get
            {
                if (!LocalExecutable(Path)) return "Application";
                string name = System.IO.Path.GetFileNameWithoutExtension(Path);
                return String.Equals(name, "explorer", StringComparison.OrdinalIgnoreCase) ? "File Explorer" : name;
            }
        }

        internal static bool LocalExecutable(string path)
        {
            return path != null && Regex.IsMatch(path, @"^[A-Za-z]:\\[^:*?""<>|\r\n]+\.exe$", RegexOptions.IgnoreCase);
        }

        internal bool Valid
        {
            get
            {
                return LocalExecutable(Path) && (String.IsNullOrEmpty(AppId) ||
                    Regex.IsMatch(AppId, @"^[A-Za-z0-9._-]+![A-Za-z0-9._-]+$"));
            }
        }

        internal static void OpenAppId(string id)
        {
            Process.Start(new ProcessStartInfo(System.IO.Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"),
                @"shell:AppsFolder\" + id) { UseShellExecute = false });
        }

        internal void Launch()
        {
            if (!Valid) throw new InvalidOperationException("This app cannot be launched directly.");
            if (!String.IsNullOrEmpty(AppId)) OpenAppId(AppId);
            else Process.Start(new ProcessStartInfo(Path) { UseShellExecute = false });
        }
    }

    internal sealed class Pins
    {
        internal static readonly StringComparer Match = StringComparer.OrdinalIgnoreCase;
        private readonly string file;
        internal List<Pin> Items { get; private set; }

        internal Pins(string stateFile)
        {
            file = stateFile;
            Items = File.Exists(file)
                ? new JavaScriptSerializer().Deserialize<List<Pin>>(File.ReadAllText(file))
                : new List<Pin> { new Pin { Path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe") } };
            if (Items == null || Items.Any(p => p == null || !p.Valid) ||
                Items.Select(p => p.Key).Distinct(Match).Count() != Items.Count)
                throw new InvalidDataException("Invalid pins. Back up and reset state/pins.json.");
        }

        internal bool Has(string key) { return Items.Any(p => Match.Equals(p.Key, key)); }

        // Only explicit edits create state. Publish the new list after the write succeeds.
        internal void Edit(Pin pin, int position)
        {
            if (!pin.Valid) throw new InvalidOperationException("This app cannot be pinned.");
            var updated = Items.Where(p => !Match.Equals(pin.Key, p.Key)).ToList();
            if (position >= 0) updated.Insert(Math.Min(updated.Count, position), pin);
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            string temp = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try
            {
                File.WriteAllText(temp, new JavaScriptSerializer().Serialize(updated));
                if (File.Exists(file)) File.Replace(temp, file, null);
                else File.Move(temp, file);
                Items = updated;
            }
            finally { if (File.Exists(temp)) File.Delete(temp); }
        }
    }

    internal sealed class TaskWindow
    {
        public IntPtr Handle;
        public uint Pid;
        public string Title;

        public void Switch(bool minimize)
        {
            uint now;
            Native.GetWindowThreadProcessId(Handle, out now);
            if (now != Pid || !Native.IsWindowVisible(Handle)) return;
            if (minimize && !Native.IsIconic(Handle))
            {
                Native.ShowWindowAsync(Handle, 6);
                return;
            }
            if (Native.IsIconic(Handle)) Native.ShowWindowAsync(Handle, 9);
            if (!Native.SetForegroundWindow(Handle)) Native.FlashWindow(Handle, true);
        }
    }

    internal sealed class Group
    {
        public string Key;
        public Pin App;
        public ImageSource Icon;
        public readonly List<TaskWindow> Windows = new List<TaskWindow>();
        public bool Active;
        public bool Pinned;

        public string Label
        {
            get
            {
                if (Windows.Count == 1) return Windows[0].Title;
                return App.Label + (Windows.Count > 1 ? " (" + Windows.Count + ")" : "");
            }
        }
    }

    internal sealed class Tasks
    {
        private List<Group> previous = new List<Group>();

        internal static bool IsTaskStyle(int extendedStyle, bool owned)
        {
            const int toolWindow = 0x00000080, appWindow = 0x00040000, noActivate = 0x08000000;
            // Background helpers can also set WS_EX_APPWINDOW. Only let it override ownership.
            if ((extendedStyle & (toolWindow | noActivate)) != 0) return false;
            return !owned || (extendedStyle & appWindow) != 0;
        }

        internal List<Group> Read(Pins pins, IntPtr active)
        {
            var groups = new Dictionary<string, Group>(Pins.Match);
            foreach (var pin in pins.Items)
                groups.Add(pin.Key, new Group { Key = pin.Key, App = pin, Pinned = true });

            var processes = new Dictionary<uint, Pin>();
            var discovered = new List<string>();
            Native.EnumWindows((handle, data) => {
                uint pid;
                Native.GetWindowThreadProcessId(handle, out pid);
                if (pid == Native.OwnPid || !Native.IsWindowVisible(handle)) return true;
                if (!IsTaskStyle(Native.GetWindowLongW(handle, -20),
                    Native.GetWindow(handle, 4) != IntPtr.Zero)) return true;
                string title = Native.Title(handle);
                if (String.IsNullOrWhiteSpace(title) || Native.Cloaked(handle)) return true;
                string cls = Native.ClassName(handle);
                if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" ||
                    cls == "Shell_SecondaryTrayWnd" || cls == "#32768") return true;
                Pin app;
                if (!processes.TryGetValue(pid, out app))
                {
                    string id;
                    string path = Native.ProcessPath(pid, out id);
                    // Shared hosts cannot be relaunched as the application they display.
                    if (path != null && new[] { "ApplicationFrameHost.exe", "rundll32.exe", "dllhost.exe" }
                        .Contains(Path.GetFileName(path), Pins.Match)) path = null;
                    app = new Pin { Path = path, AppId = id };
                    processes.Add(pid, app);
                }
                string key = app.Valid ? app.Key : "hwnd:" + handle;
                Group group;
                if (!groups.TryGetValue(key, out group))
                {
                    group = new Group { Key = key, App = app };
                    groups.Add(key, group);
                    discovered.Add(key);
                }
                group.Windows.Add(new TaskWindow { Handle = handle, Pid = pid, Title = title });
                group.Active |= handle == active;
                return true;
            }, IntPtr.Zero);

            // Keep the strip stable across changes in Z order and cache icons by live group.
            foreach (var group in groups.Values)
            {
                var old = previous.FirstOrDefault(g => Pins.Match.Equals(g.Key, group.Key));
                if (old != null && (old.Windows.Count > 0) == (group.Windows.Count > 0))
                    group.Icon = old.Icon;
                else group.Icon = Native.IconFor(group.Windows.Count == 0 ? IntPtr.Zero :
                    group.Windows[0].Handle, group.App.Path);
            }
            var order = pins.Items.Select(p => p.Key)
                .Concat(previous.Select(g => g.Key).Where(groups.ContainsKey))
                .Concat(discovered).Distinct(Pins.Match);
            previous = order.Select(key => groups[key]).ToList();
            return previous;
        }
    }
}

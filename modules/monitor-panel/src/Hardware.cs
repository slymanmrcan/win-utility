using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;

namespace MonitorPanel
{
    internal sealed class Display
    {
        internal string Id, Device, Name, WmiInstance, Error;
        internal bool Internal, Primary, Asus;
        internal int Brightness;
        internal bool Available { get { return Error == null; } }
    }

    internal static class Hardware
    {
        internal static readonly string AsusPanel = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            @"Programs\MonitorPaneli\MonitorPaneli.exe");

        internal static uint Raw(int percent, uint min, uint max)
        {
            return min + (uint)Math.Round((max - min) * Math.Max(0, Math.Min(100, percent)) / 100.0);
        }

        internal static int Percent(uint value, uint min, uint max)
        {
            return (int)Math.Round((value - min) * 100.0 / (max - min));
        }

        internal static string InstanceId(string name)
        {
            return Regex.Replace(name, @"_\d+$", "").ToUpperInvariant();
        }

        private static void Query(string table, Action<ManagementObject> visit)
        {
            using (var search = new ManagementObjectSearcher(@"root\WMI", "SELECT * FROM " + table + " WHERE Active = TRUE"))
            using (var result = search.Get())
                foreach (ManagementObject item in result)
                    using (item) visit(item);
        }

        private static void Optional(string table, Action<ManagementObject> visit)
        {
            // Drivers can omit a WMI class. DDC/CI still works independently.
            try { Query(table, visit); }
            catch (ManagementException) { }
            catch (COMException) { }
            catch (UnauthorizedAccessException) { }
        }

        private static string FriendlyName(ManagementObject item)
        {
            var words = item["UserFriendlyName"] as ushort[];
            return words == null ? "" : new string(words.Select(w => (char)w).ToArray()).Trim('\0', ' ');
        }

        internal static List<Display> Read()
        {
            var screens = Native.Screens();
            var names = new Dictionary<string, string>();
            var integrated = new HashSet<string>();
            var levels = new Dictionary<string, Display>();
            Optional("WmiMonitorID", delegate(ManagementObject item) {
                names[InstanceId((string)item["InstanceName"])] = FriendlyName(item);
            });
            Optional("WmiMonitorConnectionParams", delegate(ManagementObject item) {
                uint type = (uint)item["VideoOutputTechnology"];
                if (type == 0x80000000 || type == 6 || type == 11 || type == 13)
                    integrated.Add(InstanceId((string)item["InstanceName"]));
            });
            Optional("WmiMonitorBrightness", delegate(ManagementObject item) {
                string instance = (string)item["InstanceName"];
                string id = InstanceId(instance);
                levels[id] = new Display {
                    Id = id, Internal = true, WmiInstance = instance, Brightness = (byte)item["CurrentBrightness"]
                };
            });

            var result = new List<Display>();
            foreach (var screen in screens.OrderByDescending(s => s.Primary))
            {
                foreach (string id in screen.Ids.DefaultIfEmpty(""))
                {
                    Display display;
                    if (!levels.TryGetValue(id, out display))
                        display = new Display { Id = id, Internal = integrated.Contains(id) };
                    display.Device = screen.Device;
                    display.Primary = screen.Primary;
                    string name;
                    names.TryGetValue(id, out name);
                    display.Asus = id.StartsWith(@"DISPLAY\AUS2445\") ||
                        (id.StartsWith(@"DISPLAY\AUS") && name == "VA24EHF");
                    display.Name = display.Internal ? "Dizüstü ekranı" : display.Asus ? "ASUS VA24EHF" :
                        String.IsNullOrWhiteSpace(name) ? "Harici ekran" : name;
                    if (id.Length == 0 || screens.Sum(s => s.Ids.Count(x => x == id)) != 1)
                        display.Error = "Ekran kimliği doğrulanamadı. Yenile.";
                    else if (display.Internal && display.WmiInstance == null)
                        display.Error = "Windows parlaklık denetimini sunmuyor.";
                    else if (!display.Internal)
                    {
                        try { display.Brightness = Native.Ddc(screen, null); }
                        catch (InvalidOperationException e) { display.Error = e.Message; }
                    }
                    result.Add(display);
                }
            }
            return result;
        }

        internal static Native.Screen Resolve(List<Native.Screen> screens, Display display)
        {
            var matches = screens.Where(s => s.Ids.Contains(display.Id)).ToList();
            if (!display.Available || String.IsNullOrEmpty(display.Id) || matches.Count != 1 ||
                matches[0].Device != display.Device || (!display.Internal && matches[0].Ids.Count != 1))
                throw new InvalidOperationException("Ekran bağlantısı değişti. Yenile.");
            return matches[0];
        }

        private static int ReadLevel(string instance, out byte[] levels)
        {
            int value = -1;
            byte[] steps = null;
            Query("WmiMonitorBrightness", delegate(ManagementObject item) {
                if ((string)item["InstanceName"] != instance) return;
                steps = (byte[])item["Level"];
                value = (byte)item["CurrentBrightness"];
            });
            if (value < 0) throw new InvalidOperationException("Dizüstü ekranı bulunamadı.");
            levels = steps;
            return value;
        }

        internal static int Set(Display display, int value)
        {
            var screen = Resolve(Native.Screens(), display);
            if (!display.Internal) return Native.Ddc(screen, value);

            string instance = display.WmiInstance;
            byte[] levels;
            int previous = ReadLevel(instance, out levels);
            int target = levels == null || levels.Length == 0 ? Math.Max(0, Math.Min(100, value)) :
                levels.OrderBy(step => Math.Abs(step - value)).First();
            if (target == previous) return previous;
            bool sent = false;
            Query("WmiMonitorBrightnessMethods", delegate(ManagementObject item) {
                if (sent || (string)item["InstanceName"] != instance) return;
                using (var args = item.GetMethodParameters("WmiSetBrightness"))
                {
                    args["Timeout"] = (uint)0;
                    args["Brightness"] = (byte)target;
                    // Some WMI drivers expose no output object. Verify the actual
                    // level below instead of assuming a ReturnValue property.
                    using (item.InvokeMethod("WmiSetBrightness", args, null)) { }
                    sent = true;
                }
            });
            if (!sent) throw new InvalidOperationException("Windows parlaklığı ayarlayamadı.");
            for (int i = 0; i < 5; i++)
            {
                Thread.Sleep(50);
                int actual = ReadLevel(instance, out levels);
                if (actual == target) return actual;
            }
            throw new InvalidOperationException("Yeni parlaklık doğrulanamadı. Yenile.");
        }
    }
}

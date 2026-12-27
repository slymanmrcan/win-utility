using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32;

namespace Pruva
{
    public enum ToolAction
    {
        None, ClosePanel, StopBar, ExitWindhawk, DisablePanel, DisableBar, StartupSettings, InstalledApps, RemovePanel
    }

    public sealed class DesktopTool
    {
        public string Name, Description, CloseNote, StartupNote, RemoveNote;
        public bool Running, Detected;
        public ToolAction Close, Disable, Remove;
    }

    public sealed class DesktopTools
    {
        private readonly string local, startup, programs, panel, link, bar, cli, windhawk;
        private readonly Func<string[]> processes;
        private readonly Func<string> barStartup;
        private readonly Func<bool> hasRaycast;
        private readonly Action<ProcessStartInfo> start;
        private readonly Action closePanel;
        public readonly string Backup;

        internal static DesktopTools Open()
        {
            var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return new DesktopTools(local, Environment.GetFolderPath(Environment.SpecialFolder.Startup),
                Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), SessionProcesses,
                () => Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run", "YASB", null) as string,
                HasRaycast, command => { using (Process.Start(command)) { } }, () => CloseDock(local));
        }

        // Tests supply a private filesystem, a simulated session and recording actions.
        public DesktopTools(string localData, string startupFolder, string programFiles, Func<string[]> readSession,
            Func<string> readBarStartup, Func<bool> raycastInstalled, Action<ProcessStartInfo> launch, Action requestClose)
        {
            foreach (string path in new[] { localData, startupFolder, programFiles })
                if (String.IsNullOrEmpty(path) || !Path.IsPathRooted(path))
                    throw new IOException("Windows klasörleri bulunamadı.");
            local = localData;
            startup = startupFolder;
            programs = programFiles;
            panel = Path.Combine(local, @"Programs\Win11Kit\DesktopPanel\bin\DesktopPanel.exe");
            link = Path.Combine(startup, "Win11 Kit - Desktop Panel.lnk");
            Backup = Path.Combine(local, @"Pruva\Backups\DesktopPanel");
            bar = Path.Combine(programFiles, @"YASB\yasb.exe");
            cli = Path.Combine(programFiles, @"YASB\yasbc.exe");
            windhawk = Path.Combine(programFiles, @"Windhawk\windhawk.exe");
            processes = readSession;
            barStartup = readBarStartup;
            hasRaycast = raycastInstalled;
            start = launch;
            closePanel = requestClose;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int GetPackagesByPackageFamily(string family, ref uint count, IntPtr names,
            ref uint bufferLength, IntPtr buffer);

        private static bool HasRaycast()
        {
            uint count = 0, length = 0;
            int result = GetPackagesByPackageFamily("Raycast.Raycast_qypenmj9wpt2a", ref count, IntPtr.Zero,
                ref length, IntPtr.Zero);
            return (result == 122 || result == 0) && count > 0; // Size query, no package data needed.
        }

        private bool KnownPanel()
        {
            if (!File.Exists(panel)) return false;
            try
            {
                CheckPath(local, panel);
                return Same(AssemblyName.GetAssemblyName(panel).Name, "DesktopPanel");
            }
            catch (IOException) { return false; }
            catch (UnauthorizedAccessException) { return false; }
            catch (BadImageFormatException) { return false; }
        }

        private static string[] SessionProcesses()
        {
            int session;
            using (var current = Process.GetCurrentProcess()) session = current.SessionId;
            var names = new List<string>();
            foreach (var p in Process.GetProcesses())
                using (p)
                {
                    try { if (p.SessionId == session) names.Add(p.ProcessName); }
                    catch (InvalidOperationException) { }
                    catch (Win32Exception) { }
                }
            return names.ToArray();
        }

        private static bool Same(string a, string b)
        {
            return String.Equals(a, b, StringComparison.OrdinalIgnoreCase);
        }

        // A process name is sufficient for display, never for sending a window message.
        public static bool IsPanel(string local, string path)
        {
            if (Same(path, Path.Combine(local, @"Programs\Win11Kit\DesktopPanel\bin\DesktopPanel.exe"))) return true;
            var root = Path.Combine(local, "Pruva") + "\\";
            if (!path.StartsWith(root, StringComparison.OrdinalIgnoreCase)) return false;
            var parts = path.Substring(root.Length).Split('\\');
            return parts.Length == 4 && System.Text.RegularExpressions.Regex.IsMatch(parts[0], @"^\d+\.\d+\.\d+-[0-9A-F]{16}$") &&
                Same(parts[1], "desktop-ui") && Same(parts[2], "bin") && Same(parts[3], "DesktopPanel.exe");
        }

        private delegate bool WindowCallback(IntPtr window, IntPtr argument);
        [DllImport("user32.dll")]
        private static extern bool EnumWindows(WindowCallback callback, IntPtr argument);
        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr window, out int pid);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetWindowText(IntPtr window, StringBuilder text, int length);
        [DllImport("user32.dll")]
        private static extern bool PostMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);

        private static void CloseDock(string local)
        {
            bool sent = false;
            int session;
            using (var current = Process.GetCurrentProcess()) session = current.SessionId;
            foreach (var p in Process.GetProcessesByName("DesktopPanel"))
                using (p)
                {
                    if (sent || p.SessionId != session || !IsPanel(local, p.MainModule.FileName)) continue;
                    EnumWindows((window, ignored) => {
                        int pid;
                        GetWindowThreadProcessId(window, out pid);
                        if (pid != p.Id) return true;
                        var title = new StringBuilder(128);
                        GetWindowText(window, title, title.Capacity);
                        if (title.ToString() == "Desktop Panel" && !p.HasExited)
                            sent = PostMessage(window, 0x0010, IntPtr.Zero, IntPtr.Zero); // WM_CLOSE
                        return !sent;
                    }, IntPtr.Zero);
                }
            if (!sent) throw new IOException("Panel penceresi doğrulanamadı. Sol panelden … → Exit panel seç.");
        }

        private bool OwnLink()
        {
            return ShortcutProfile.MatchesLink(link, panel, "");
        }

        public bool OwnBarEntry()
        {
            string value = barStartup();
            return Same(value, bar) || Same(value, "\"" + bar + "\"");
        }

        public DesktopTool[] Read()
        {
            var active = new HashSet<string>(processes(), StringComparer.OrdinalIgnoreCase);
            bool legacy = KnownPanel();
            bool hasLink = File.Exists(link);
            bool ours = false;
            try { ours = hasLink && OwnLink(); }
            catch (IOException) { }
            catch (COMException) { }
            catch (UnauthorizedAccessException) { }
            bool canControl = File.Exists(cli) && File.Exists(bar);
            bool canDisable = canControl && OwnBarEntry();
            var tools = new[] {
                new DesktopTool {
                    Name = "Sol panel", Running = active.Contains("DesktopPanel"), Detected = true,
                    Description = legacy ? "Win11 Kit’in bağımsız kopyası bulundu. Pruva’daki sol panel ayrıca kullanılabilir."
                        : File.Exists(panel) ? "Bağımsız panel dosyası doğrulanamadı. Kaldırma işlemi kapalı."
                        : "Pruva’ya dahildir. Ayrı bir Win11 Kit kurulumu algılanmadı.",
                    Close = ToolAction.ClosePanel, CloseNote = "Tüm ekranlardaki sol paneli kapatır. Sabitlenen simgeler korunur.",
                    Disable = ours ? ToolAction.DisablePanel : ToolAction.None,
                    StartupNote = ours ? "Win11 Kit başlangıç kısayolunu yedeğe taşır. Açık panel çalışmaya devam eder."
                        : hasLink ? "Kısayolun hedefi doğrulanamadı. Dosya korunuyor." : "Win11 Kit başlangıç kısayolu bulunamadı.",
                    Remove = legacy && !hasLink && !active.Contains("DesktopPanel") ? ToolAction.RemovePanel : ToolAction.None,
                    RemoveNote = !legacy ? "Pruva’ya gömülü panel ayrıca kaldırılmaz. Kapatınca ekran alanı serbest kalır."
                        : hasLink ? "Bağımsız kopyayı kaldırmadan önce başlangıç kısayolunu devre dışı bırak."
                        : active.Contains("DesktopPanel") ? "Kaldırmadan önce sol paneli kapat."
                        : "Yalnızca bağımsız DesktopPanel.exe yedeğe taşınır. Ayarlar ve simgeler korunur."
                },
                new DesktopTool {
                    Name = "YASB", Running = active.Contains("yasb"), Description = "Üst çubuk  ·  YASB Reborn",
                    Detected = File.Exists(bar), Close = canControl ? ToolAction.StopBar : ToolAction.None,
                    CloseNote = canControl ? "YASB’nin kendi komutuyla üst çubuğu kapatır."
                        : "Sistem tepsisindeki YASB simgesinden çıkış yap.",
                    Disable = canDisable ? ToolAction.DisableBar : ToolAction.StartupSettings,
                    StartupNote = canDisable ? "YASB’nin otomatik başlangıcını kapatır. Mevcut oturumu etkilemez."
                        : "Windows başlangıç listesinde YASB varsa anahtarını kapat.",
                    Remove = ToolAction.InstalledApps, RemoveNote = "YASB Reborn"
                },
                new DesktopTool {
                    Name = "Raycast", Running = active.Contains("Raycast"), Detected = hasRaycast(),
                    Description = "Uygulama arama ve başlatma",
                    CloseNote = "Sistem tepsisindeki Raycast simgesine sağ tıkla ve Quit seç.",
                    StartupNote = "Raycast açıkken Ctrl + virgül ile Settings’i aç. General → Open at Login seçimini kaldır.",
                    Remove = ToolAction.InstalledApps, RemoveNote = "Raycast"
                },
                new DesktopTool {
                    Name = "Monitör Paneli", Running = active.Contains("MonitorPaneli"),
                    Detected = File.Exists(Path.Combine(local, @"Programs\MonitorPaneli\MonitorPaneli.exe")),
                    Description = "Bağımsız monitör uygulaması. Pruva’nın parlaklık penceresi ayrı çalışır.",
                    CloseNote = "Sistem tepsisindeki Monitör Paneli menüsünden çıkış yap.",
                    Disable = ToolAction.StartupSettings, StartupNote = "Windows başlangıç listesinde Monitör Paneli’ni kapat.",
                    Remove = ToolAction.InstalledApps, RemoveNote = "Monitör Paneli"
                },
                new DesktopTool {
                    Name = "AutoHotkey", Running = active.Overlaps(new[] { "AutoHotkey", "AutoHotkey64", "AutoHotkey32" }),
                    Detected = File.Exists(Path.Combine(programs, @"AutoHotkey\v2\AutoHotkey64.exe")) ||
                        File.Exists(Path.Combine(local, @"Programs\AutoHotkey\v2\AutoHotkey64.exe")),
                    Description = "Kaldırırsan kişisel betiklerin ve Pruva kısayolların çalışmaz.",
                    CloseNote = "Tepside yalnızca kapatacağın betiğin simgesine sağ tıkla ve Exit seç.",
                    Disable = ToolAction.StartupSettings, StartupNote = "Kişisel betiğini adıyla bul. Pruva profili için Kısayollar ekranını kullan.",
                    Remove = ToolAction.InstalledApps, RemoveNote = "AutoHotkey"
                },
                new DesktopTool {
                    Name = "Windhawk", Running = active.Contains("windhawk"), Description = "Windows görünümü ve modlar",
                    Detected = File.Exists(windhawk),
                    Close = File.Exists(windhawk) ? ToolAction.ExitWindhawk : ToolAction.None,
                    CloseNote = File.Exists(windhawk) ? "Windhawk’a çıkış isteği gönderir. Etkin modlar etkilenebilir."
                        : "Sistem tepsisindeki Windhawk menüsünden çıkış yap.",
                    StartupNote = "Windhawk ayarlarında Windows ile başlatma seçeneğini kapat.",
                    Remove = ToolAction.InstalledApps, RemoveNote = "Windhawk"
                }
            };
            foreach (var tool in tools)
            {
                tool.Detected |= tool.Running;
                if (!tool.Running) { tool.Close = ToolAction.None; tool.CloseNote = "Bu oturumda çalışan işlem bulunamadı."; }
                if (!tool.Detected)
                {
                    tool.Disable = ToolAction.None;
                    tool.StartupNote = "Standart kurulum algılanmadı. Özel bir konuma kurduysan uygulamanın ayarlarını kontrol et.";
                }
                if (tool.Remove == ToolAction.InstalledApps)
                    tool.RemoveNote = "Windows’ta “" + tool.RemoveNote + "” uygulamasını bul. … → Kaldır ile onayla.";
            }
            return tools;
        }

        private static void CheckPath(string root, string path)
        {
            while (true)
            {
                if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("Bağlantılı dosya veya klasör korunuyor.\n" + path);
                if (Same(root, path)) return;
                path = Path.GetDirectoryName(path);
            }
        }

        private string MoveToBackup(bool shortcut)
        {
            string source = shortcut ? link : panel;
            CheckPath(local, local);
            CheckPath(shortcut ? startup : local, source);
            string folder = local;
            foreach (var part in new[] { "Pruva", "Backups", "DesktopPanel" })
            {
                folder = Path.Combine(folder, part);
                Directory.CreateDirectory(folder);
                CheckPath(local, folder);
            }
            string destination = Path.Combine(Backup, Path.GetFileName(source) + ".bak");
            if (File.Exists(destination)) throw new IOException("Önce mevcut yedeği başka yere taşı.\n" + destination);
            if (shortcut ? !OwnLink() : File.Exists(link) || !KnownPanel())
                throw new IOException("Başlangıç kısayolu değişti. Listeyi yenile.");
            File.Move(source, destination);
            return shortcut ? "Sol panel başlangıçtan çıkarıldı. Kısayol yedeklendi."
                : "Bağımsız sol panel kaldırıldı. Uygulama dosyası yedeklendi.";
        }

        private void Command(string path, string args)
        {
            CheckPath(Path.GetDirectoryName(path), path);
            start(new ProcessStartInfo(path, args) {
                UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetDirectoryName(path)
            });
        }

        public void ShowBackup()
        {
            CheckPath(local, Backup);
            start(new ProcessStartInfo(Backup) { UseShellExecute = true });
        }

        public void ShowInstalledApps()
        {
            start(new ProcessStartInfo("ms-settings:appsfeatures") { UseShellExecute = true });
        }

        public string Execute(int index, ToolAction action)
        {
            // The user may have exited a tool or changed its login entry while reviewing.
            var tool = Read()[index];
            if (action == ToolAction.None || (tool.Close != action && tool.Disable != action && tool.Remove != action))
                throw new InvalidOperationException("Durum değişti. Listeyi yenile ve tekrar dene.");
            switch (action)
            {
                case ToolAction.StartupSettings:
                    start(new ProcessStartInfo("ms-settings:startupapps") { UseShellExecute = true });
                    return tool.StartupNote;
                case ToolAction.InstalledApps:
                    ShowInstalledApps();
                    return tool.RemoveNote;
                case ToolAction.DisablePanel: return MoveToBackup(true);
                case ToolAction.RemovePanel: return MoveToBackup(false);
                case ToolAction.ClosePanel: closePanel(); break;
                case ToolAction.StopBar: Command(cli, "stop"); break;
                case ToolAction.ExitWindhawk: Command(windhawk, "-exit"); break;
                case ToolAction.DisableBar:
                    Command(cli, "disable-autostart");
                    return "YASB’ye başlangıcı kapatma isteği gönderildi.";
                default: throw new ArgumentException("Geçersiz işlem.");
            }
            return tool.Name + " için kapatma isteği gönderildi.";
        }
    }
}

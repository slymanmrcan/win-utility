using System;
using System.Collections;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Runtime.Versioning;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Pruva")]
[assembly: AssemblyProduct("Pruva")]
[assembly: AssemblyDescription("Windows 11 için kurulum, bakım ve masaüstü araçları")]
[assembly: TargetFramework(".NETFramework,Version=v4.8")]

namespace Pruva
{
    // Single-file distribution. Only ordinary user tools need files on disk.
    public static class Package
    {
        private static readonly Assembly App = typeof(Package).Assembly;
        public static string Version { get { return App.GetName().Version.ToString(3); } }

        public static Stream OpenZip()
        {
            return App.GetManifestResourceStream("Pruva.zip");
        }

        public static Icon GetIcon(int size)
        {
            using (var stream = App.GetManifestResourceStream("Pruva.ico"))
                return new Icon(stream, size, size);
        }

        private static string ReadText(ZipArchive archive, string path)
        {
            using (var reader = new StreamReader(archive.GetEntry(path).Open(), Encoding.UTF8))
                return reader.ReadToEnd();
        }

        public static string Installer()
        {
            using (var archive = new ZipArchive(OpenZip(), ZipArchiveMode.Read))
                return ReadText(archive, "win11-kit.ps1");
        }

        public static Runspace CreateSession()
        {
            var data = new Hashtable(StringComparer.OrdinalIgnoreCase);
            using (var archive = new ZipArchive(OpenZip(), ZipArchiveMode.Read))
            {
                foreach (string file in new[] { "ayarlar/uygulamalar.json", "ayarlar/kaldirilacaklar.json" })
                    data[file.Replace('/', '\\')] = ReadText(archive, file);
            }
            data["Icon"] = GetIcon(48);
            var session = RunspaceFactory.CreateRunspace();
            session.ApartmentState = ApartmentState.STA;
            session.ThreadOptions = PSThreadOptions.UseCurrentThread;
            session.Open();
            session.SessionStateProxy.SetVariable("PruvaData", data);
            return session;
        }

        // Use only fixed relative paths, independent of archive metadata and command-line input.
        private static readonly string[] PanelFiles = {
            "desktop-layout/Open.ps1", "desktop-layout/yasb/config.yaml", "desktop-layout/yasb/styles.css",
            "desktop-ui/bin/DesktopPanel.exe", "desktop-ui/config/panel.json", "monitor-panel/bin/MonitorPanel.exe"
        };

        private static void CheckDirectory(string path)
        {
            var directory = Directory.CreateDirectory(path);
            if ((directory.Attributes & FileAttributes.ReparsePoint) != 0)
                throw new IOException("Panel klasörü bir bağlantı olamaz. " + path);
        }

        public static string PreparePanels(string root)
        {
            CheckDirectory(root);
            string id;
            using (var hash = SHA256.Create())
            using (var input = OpenZip())
                id = BitConverter.ToString(hash.ComputeHash(input), 0, 8).Replace("-", "");
            string folder = Path.Combine(root, Version + "-" + id);
            CheckDirectory(folder);
            using (var archive = new ZipArchive(OpenZip(), ZipArchiveMode.Read))
            {
                foreach (string relative in PanelFiles)
                {
                    var parts = relative.Split('/');
                    var parent = folder;
                    for (int i = 0; i < parts.Length - 1; i++)
                    {
                        parent = Path.Combine(parent, parts[i]);
                        CheckDirectory(parent);
                    }
                    string file = Path.Combine(parent, parts.Last());
                    var entry = archive.GetEntry("modules/" + relative);
                    if (!File.Exists(file))
                    {
                        using (var source = entry.Open())
                        using (var output = new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                            source.CopyTo(output);
                    }
                    if ((File.GetAttributes(file) & FileAttributes.ReparsePoint) != 0)
                        throw new IOException("Panel dosyası bir bağlantı olamaz. " + file);
                    using (var original = entry.Open())
                    using (var cached = File.OpenRead(file))
                    using (var hash = SHA256.Create())
                    {
                        if (cached.Length != entry.Length || !hash.ComputeHash(original).SequenceEqual(hash.ComputeHash(cached)))
                            throw new IOException("Panel dosyası değişmiş. Dosyayı başka bir konuma taşıyıp yeniden dene.\n" + file);
                    }
                }
            }
            return folder;
        }

        public static ProcessStartInfo PanelCommand(string tool, string folder)
        {
            string target, args = "";
            switch (tool)
            {
                case "layout":
                    target = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
                    args = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" +
                        Path.Combine(folder, @"desktop-layout\Open.ps1") + "\" -FromPruva";
                    break;
                case "dock": target = Path.Combine(folder, @"desktop-ui\bin\DesktopPanel.exe"); break;
                case "monitor": target = Path.Combine(folder, @"monitor-panel\bin\MonitorPanel.exe"); break;
                default: throw new ArgumentException("Bilinmeyen araç.");
            }
            return new ProcessStartInfo(target, args) {
                UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = Path.GetDirectoryName(target)
            };
        }
    }

    internal static class Program
    {
        private static Process setup;

        private static bool Elevated
        {
            get { return new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator); }
        }

        private static void Launch(string tool)
        {
            if (tool == "setup")
            {
                if (setup != null && !setup.HasExited)
                    throw new InvalidOperationException("Kurulum ve bakım penceresi zaten açık.");
                if (setup != null) { setup.Dispose(); setup = null; }
                setup = Process.Start(new ProcessStartInfo(Application.ExecutablePath, "--setup") {
                    UseShellExecute = true, Verb = "runas", WorkingDirectory = Environment.SystemDirectory
                });
                return;
            }
            if (Elevated) throw new InvalidOperationException("Bu araç için Pruva'yı yönetici izni olmadan aç.");
            var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Pruva");
            if (tool == "manage")
            {
                using (var form = new ToolsForm(DesktopTools.Open()))
                    form.ShowDialog(Form.ActiveForm);
                return;
            }
            if (tool == "shortcuts")
            {
                using (var form = new ShortcutForm(ShortcutProfile.Open(root)))
                    form.ShowDialog(Form.ActiveForm);
                return;
            }
            using (Process.Start(Package.PanelCommand(tool, Package.PreparePanels(root)))) { }
        }

        [STAThread]
        private static int Main(string[] args)
        {
            try
            {
                if (args.Length == 0)
                {
                    Application.EnableVisualStyles();
                    Application.SetCompatibleTextRenderingDefault(false);
                    using (var home = new Home(Launch)) Application.Run(home);
                    return 0;
                }
                if (args.Length != 1 || args[0] != "--setup" || !Elevated) return 2;

                // Never load an elevated script, catalog or module from the panel cache.
                Environment.CurrentDirectory = Environment.SystemDirectory;
                using (var session = Package.CreateSession())
                using (var shell = PowerShell.Create())
                {
                    shell.Runspace = session;
                    shell.AddScript(Package.Installer()).Invoke();
                    if (shell.HadErrors) throw new InvalidOperationException(shell.Streams.Error[0].ToString());
                }
                return 0;
            }
            catch (Exception error)
            {
                MessageBox.Show(error.GetBaseException().Message, "Pruva", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }
}

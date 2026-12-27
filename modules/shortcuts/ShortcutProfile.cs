using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;

namespace Pruva
{
    public sealed class ShortcutProfile
    {
        private const string Header = "; Pruva shortcuts v1";
        private const string ExternalHeader = Header + " external";
        private readonly string folder, list, script, link, engine;
        private readonly Action<ProcessStartInfo> launch;
        private string snapshot;
        public bool External { get; private set; }
        public bool Startup { get; private set; }
        public bool Installed { get { return File.Exists(engine); } }
        public string[] Apps { get; private set; }

        internal static ShortcutProfile Open(string root)
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string[] candidates = {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"AutoHotkey\v2\AutoHotkey64.exe"),
                Path.Combine(local, @"Programs\AutoHotkey\v2\AutoHotkey64.exe")
            };
            return new ShortcutProfile(Path.Combine(root, "Shortcuts"),
                Environment.GetFolderPath(Environment.SpecialFolder.Startup),
                candidates.FirstOrDefault(File.Exists) ?? candidates[0], Start);
        }

        // The test harness supplies isolated directories and a recording launch action.
        public ShortcutProfile(string directory, string startupFolder, string executable, Action<ProcessStartInfo> start)
        {
            if (String.IsNullOrEmpty(startupFolder) || !Path.IsPathRooted(startupFolder))
                throw new IOException("Windows başlangıç klasörü bulunamadı.");
            folder = directory;
            list = Path.Combine(folder, "apps.txt");
            script = Path.Combine(folder, "Pruva.ahk");
            engine = executable;
            launch = start;
            link = Path.Combine(startupFolder, "Pruva - Kısayollar.lnk");
            snapshot = ReadList();
            Apps = new string[0];
            if (snapshot != null)
            {
                string[] lines = snapshot.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
                if (lines.Length == 0 || (lines[0] != Header && lines[0] != ExternalHeader))
                    throw new IOException("Uygulama listesi tanınmadı. Dosya korunuyor.\n" + list);
                External = lines[0] == ExternalHeader;
                Apps = Validate(lines.Skip(1));
            }
            Startup = !External && OwnLink();
        }

        private static string[] Validate(IEnumerable<string> names)
        {
            foreach (string name in names)
                if (String.IsNullOrWhiteSpace(name) || name.Length <= 4 || name.Length > 255 ||
                    name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 ||
                    !name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                    throw new ArgumentException("Bir uygulamanın .exe dosyasını seç.");
            return names.Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToArray();
        }

        private static void CheckPath(string path)
        {
            if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
                throw new IOException("Bağlantı olan bir dosya veya klasör kullanılamaz.\n" + path);
        }

        private string ReadList()
        {
            if (!File.Exists(list)) return null;
            CheckPath(list);
            return File.ReadAllText(list, Encoding.UTF8);
        }

        private static void WriteNew(string file, string text)
        {
            using (var stream = new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            using (var writer = new StreamWriter(stream, new UTF8Encoding(true)))
                writer.Write(text);
        }

        private void PrepareScript()
        {
            string source;
            using (var reader = new StreamReader(typeof(ShortcutProfile).Assembly.GetManifestResourceStream("Pruva.ahk")))
                source = reader.ReadToEnd();
            if (!File.Exists(script)) WriteNew(script, source);
            CheckPath(script);
            if (File.ReadAllText(script) != source)
                throw new IOException("Kısayol betiği değiştirilmiş. Dosyayı yedekleyip klasörden taşı ve tekrar dene.\n" + script);
        }

        private string Arguments { get { return "\"" + script + "\""; } }

        // WScript.Shell can lose characters outside the system ANSI code page.
        // Keep IShellLinkW methods in native vtable order, including unused slots.
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        private class ShellLink { }

        [ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size, IntPtr data, int flags);
            void GetIDList(out IntPtr id);
            void SetIDList(IntPtr id);
            void GetDescription(IntPtr value, int size);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetWorkingDirectory(IntPtr value, int size);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder arguments, int size);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetHotkey(out short key);
            void SetHotkey(short key);
            void GetShowCmd(out int command);
            void SetShowCmd(int command);
            void GetIconLocation(IntPtr path, int size, out int index);
            void SetIconLocation(IntPtr path, int index);
            void SetRelativePath(IntPtr path, int flags);
            void Resolve(IntPtr window, int flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string value);
        }

        internal static bool MatchesLink(string link, string engine, string arguments)
        {
            return CheckLink(link, engine, arguments, null);
        }

        private static bool CheckLink(string link, string engine, string arguments, string createIn)
        {
            if (!File.Exists(link) && createIn == null) return false;
            var shortcut = (IShellLinkW)new ShellLink();
            var file = (IPersistFile)shortcut;
            try
            {
                if (createIn != null && !File.Exists(link))
                {
                    shortcut.SetPath(engine);
                    shortcut.SetArguments(arguments);
                    shortcut.SetWorkingDirectory(createIn);
                    shortcut.SetDescription("Pruva | Win+C, V, X, A");
                    file.Save(link, true);
                }
                CheckPath(link);
                file.Load(link, 0);
                var target = new StringBuilder(1024);
                var args = new StringBuilder(32768);
                shortcut.GetPath(target, target.Capacity, IntPtr.Zero, 0);
                shortcut.GetArguments(args, args.Capacity);
                return String.Equals(target.ToString(), engine, StringComparison.OrdinalIgnoreCase) &&
                    String.Equals(args.ToString(), arguments, StringComparison.OrdinalIgnoreCase);
            }
            finally { Marshal.ReleaseComObject(shortcut); }
        }

        // Only manage the one link that points at this profile and its interpreter.
        private bool OwnLink(bool create = false)
        {
            if (!create && !File.Exists(link)) return false;
            if (!CheckLink(link, engine, Arguments, create ? folder : null))
                throw new IOException("Aynı adlı başlangıç bağlantısı farklı bir hedefe ait. Dosya korunuyor.\n" + link);
            return true;
        }

        private static void Start(ProcessStartInfo command)
        {
            using (var process = Process.Start(command))
                if (process.WaitForExit(350) && process.ExitCode != 0)
                    throw new InvalidOperationException("AutoHotkey başlatılamadı. AutoHotkey v2 kurulumunu kontrol et.");
        }

        private void Store(string data)
        {
            if (data == snapshot) return;
            string temp = Path.Combine(folder, Guid.NewGuid().ToString("N") + ".tmp");
            WriteNew(temp, data);
            try
            {
                if (snapshot == null) File.Move(temp, list);
                else File.Replace(temp, list, null);
                snapshot = data;
            }
            finally { if (File.Exists(temp)) File.Delete(temp); }
        }

        public void Apply(string[] selected, bool startAtLogon)
        {
            string[] names = Validate(selected);
            if (startAtLogon && (External || names.Length == 0))
                throw new InvalidOperationException("Başlangıç için en az bir uygulama seç.");
            if (!External && !Installed && names.Length != 0)
                throw new InvalidOperationException("Önce AutoHotkey v2 kur.");
            if (Directory.Exists(Path.GetDirectoryName(folder))) CheckPath(Path.GetDirectoryName(folder));
            Directory.CreateDirectory(folder);
            CheckPath(folder);
            if (snapshot != ReadList() || (!External && Startup != OwnLink()))
                throw new IOException("Ayarlar değişmiş. Kısayollar ekranını kapatıp yeniden aç.");

            bool run = !External && Installed && (names.Length != 0 || File.Exists(script));
            if (run) PrepareScript();
            string data = (External ? ExternalHeader : Header) + "\n" + String.Concat(names.Select(n => n + "\n"));
            string previous = snapshot;
            Store(data);
            // An empty list replaces the running single instance with one that exits.
            try
            {
                if (run) launch(new ProcessStartInfo(engine, Arguments) {
                    WorkingDirectory = folder, UseShellExecute = false, CreateNoWindow = true
                });
            }
            catch
            {
                if (previous != data && ReadList() == data)
                {
                    if (previous != null) Store(previous);
                    else { File.Delete(list); snapshot = null; }
                }
                throw;
            }
            Apps = names;
            if (startAtLogon != Startup)
            {
                if (startAtLogon) OwnLink(true);
                else if (OwnLink()) File.Delete(link);
                Startup = startAtLogon;
            }
        }
    }
}

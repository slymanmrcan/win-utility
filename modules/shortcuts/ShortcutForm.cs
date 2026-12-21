using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Pruva
{
    public sealed class ShortcutForm : Form
    {
        private readonly ShortcutProfile profile;
        private readonly float scale;
        private readonly Panel list;
        private readonly Label count, status;
        private readonly CheckBox startup;
        private readonly Button apply;
        private readonly Font title, heading, body, small;
        private readonly Icon mark;
        private readonly Color surface = Color.FromArgb(29, 34, 45);
        private readonly Color blue = Color.FromArgb(127, 206, 255);
        private readonly Color muted = Color.FromArgb(176, 189, 209);

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int value, int size);

        public ShortcutForm(ShortcutProfile settings)
        {
            profile = settings;
            Text = "Pruva • Kısayollar";
            AutoScaleMode = AutoScaleMode.None;
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            MinimizeBox = false;
            BackColor = Color.FromArgb(16, 19, 26);
            ForeColor = Color.FromArgb(242, 246, 255);
            using (var g = CreateGraphics())
            {
                var area = Screen.FromPoint(Cursor.Position).WorkingArea;
                scale = Math.Min(g.DpiX / 96f, Math.Min((area.Height - 78) / 638f, (area.Width - 40) / 582f));
            }
            ClientSize = new Size(Dip(582), Dip(638));
            int dark = 1;
            DwmSetWindowAttribute(Handle, 20, ref dark, 4);
            mark = Package.GetIcon(48);
            Icon = mark;
            title = Face(26, true);
            heading = Face(15, true);
            body = Face(14, false);
            small = Face(13, false);
            Font = body;
            Caption("Kısayollar", title, ForeColor, 24, 16, 255, 39);
            Caption("AutoHotkey v2", heading, blue, 385, 21, 173, 30).TextAlign = ContentAlignment.MiddleRight;
            Caption("Seçtiğin uygulamalarda bu dört işlem için Win tuşunu Ctrl gibi kullan.", body, muted, 25, 55, 533, 26);
            var keys = new[] { "C", "V", "X", "A" };
            var actions = new[] { "Kopyala", "Yapıştır", "Kes", "Tümünü seç" };
            for (int i = 0; i < keys.Length; i++)
            {
                var key = Caption("Win + " + keys[i], heading, blue, 24 + 135 * i, 94, 128, 32);
                var action = Caption(actions[i], small, ForeColor, 24 + 135 * i, 126, 128, 28);
                key.BackColor = action.BackColor = surface;
                key.TextAlign = ContentAlignment.BottomCenter;
                action.TextAlign = ContentAlignment.TopCenter;
            }

            count = Caption("", heading, ForeColor, 24, 169, 260, 34);
            var clear = ActionButton("clear", "Seçimi temizle", 286, 169, 130, 34);
            clear.Click += (s, e) => { foreach (var row in Rows) row.Checked = false; };
            ActionButton("add", "+ Uygulama ekle", 423, 169, 135, 34).Click += AddFile;
            list = new Panel { Name = "apps", AccessibleName = "Uygulamalar", AutoScroll = true, BackColor = surface };
            Place(list, 24, 214, 534, 233);
            Caption("Aynı .exe adına sahip pencereler eşleşir. Tam ekranda kısayollar kapalıdır.",
                small, muted, 25, 451, 538, 26);
            startup = new CheckBox {
                Name = "startup", Text = "Windows açılınca çalıştır", Checked = profile.Startup,
                Cursor = Cursors.Hand, Font = heading, UseVisualStyleBackColor = false
            };
            Place(startup, 26, 482, 530, 32);
            if (profile.External)
            {
                startup.Visible = false;
                Caption("Kişisel profil bağlı  •  Başlangıcı mevcut profilin yönetiyor.", heading, blue, 25, 482, 530, 32);
            }
            status = Caption("", body, muted, 25, 516, 533, 43);
            var close = ActionButton("close", "Kapat", 285, 575, 124, 41);
            close.DialogResult = DialogResult.Cancel;
            CancelButton = close;
            apply = ActionButton("apply", "Uygula", 418, 575, 140, 41);
            apply.BackColor = blue;
            apply.ForeColor = BackColor;
            apply.Click += Apply;
            Populate();
            startup.CheckedChanged += (s, e) => RefreshChoice();
            RefreshChoice();
        }

        private int Dip(int n) { return (int)Math.Round(scale * n); }
        private Font Face(int size, bool bold)
        {
            return new Font(bold ? "Segoe UI Semibold" : "Segoe UI", scale * size, GraphicsUnit.Pixel);
        }

        private void Place(Control c, int x, int y, int w, int h)
        {
            c.SetBounds(Dip(x), Dip(y), Dip(w), Dip(h));
            c.TabIndex = Controls.Count;
            Controls.Add(c);
        }

        private Label Caption(string text, Font font, Color color, int x, int y, int w, int h)
        {
            var label = new Label { Text = text, Font = font, ForeColor = color,
                UseMnemonic = false, TextAlign = ContentAlignment.MiddleLeft };
            Place(label, x, y, w, h);
            return label;
        }

        private Button ActionButton(string name, string text, int x, int y, int w, int h)
        {
            var button = new Button { Name = name, Text = text, FlatStyle = FlatStyle.Flat,
                Cursor = Cursors.Hand, BackColor = surface, Font = heading, UseVisualStyleBackColor = false };
            button.FlatAppearance.BorderSize = 0;
            Place(button, x, y, w, h);
            return button;
        }

        private IEnumerable<CheckBox> Rows { get { return list.Controls.OfType<CheckBox>(); } }

        private void Populate()
        {
            var options = new Dictionary<string, string[]> {
                { "Epic Games Launcher", new[] { "EpicGamesLauncher.exe", "EpicGamesLauncherMigrate.exe" } },
                { "Brave", new[] { "brave.exe" } }, { "ChatGPT", new[] { "ChatGPT.exe" } },
                { "Dosya Gezgini", new[] { "explorer.exe" } }, { "Not Defteri", new[] { "notepad.exe" } },
                { "Google Chrome", new[] { "chrome.exe" } }, { "Microsoft Edge", new[] { "msedge.exe" } },
                { "Firefox", new[] { "firefox.exe" } }, { "Visual Studio Code", new[] { "Code.exe" } },
                { "Word", new[] { "winword.exe" } }, { "Excel", new[] { "excel.exe" } },
                { "PowerPoint", new[] { "powerpnt.exe" } }, { "Telegram", new[] { "Telegram.exe" } },
                { "Slack", new[] { "slack.exe" } }, { "Obsidian", new[] { "obsidian.exe" } }
            };
            var saved = new HashSet<string>(profile.Apps, StringComparer.OrdinalIgnoreCase);
            foreach (var pair in options.OrderByDescending(p => p.Value.Any(saved.Contains)))
                AddRow(pair.Key, pair.Value, pair.Value.Any(saved.Contains));
            foreach (var name in saved.Except(options.Values.SelectMany(v => v), StringComparer.OrdinalIgnoreCase))
                AddRow(name, new[] { name }, true);
        }

        private CheckBox AddRow(string name, string[] files, bool selected)
        {
            var row = new CheckBox {
                Name = files[0], Text = "  " + name, Tag = files, AccessibleName = name,
                AccessibleDescription = String.Join(", ", files), Cursor = Cursors.Hand,
                Checked = selected, UseMnemonic = false, AutoEllipsis = true, TabIndex = list.Controls.Count,
                BackColor = surface, UseVisualStyleBackColor = false
            };
            row.SetBounds(Dip(15), Dip(4 + list.Controls.Count * 37), Dip(485), Dip(37));
            row.CheckedChanged += (s, e) => RefreshChoice();
            list.Controls.Add(row);
            return row;
        }

        private void AddFile(object sender, EventArgs e)
        {
            using (var picker = new OpenFileDialog { Title = "Uygulama seç", Filter = "Uygulama (*.exe)|*.exe",
                CheckFileExists = true, RestoreDirectory = true })
            {
                if (picker.ShowDialog(this) != DialogResult.OK) return;
                string name = Path.GetFileName(picker.FileName);
                var row = Rows.FirstOrDefault(r => ((string[])r.Tag).Contains(name, StringComparer.OrdinalIgnoreCase));
                if (row == null)
                {
                    list.AutoScrollPosition = Point.Empty;
                    row = AddRow(name, new[] { name }, false);
                }
                row.Checked = true;
                list.ScrollControlIntoView(row);
                row.Focus();
            }
        }

        private void RefreshChoice()
        {
            int n = Rows.Count(row => row.Checked);
            count.Text = "Uygulamalar   •   " + n + " seçili";
            startup.Enabled = n > 0 && profile.Installed;
            if (n == 0) startup.Checked = false;
            status.ForeColor = muted;
            if (profile.External)
                status.Text = "Uygula ile kişisel profilinin uygulama listesi güncellenir.";
            else if (!profile.Installed)
                status.Text = "AutoHotkey v2 bulunamadı. Kurulum ve bakım → Uygulama kur bölümünden kurup bu ekranı yeniden aç.";
            else if (n == 0 && profile.Apps.Length != 0)
                status.Text = "Uygula ile bu dört kısayol ve Pruva’nın başlangıç bağlantısı kapanır.";
            else
                status.Text = "Win+V pano geçmişini açmadan yapıştırır. Pruva’yı kapatsan da AutoHotkey çalışmaya devam eder.";
            apply.Enabled = n > 0 ? profile.External || profile.Installed : profile.Apps.Length != 0 || profile.Startup;
        }

        private void Apply(object sender, EventArgs e)
        {
            try
            {
                string[] names = Rows.Where(r => r.Checked).SelectMany(r => (string[])r.Tag).ToArray();
                profile.Apply(names, startup.Checked);
                RefreshChoice();
                status.ForeColor = Color.FromArgb(105, 224, 203);
                status.Text = names.Length == 0 ? "Kısayollar kapatıldı." :
                    profile.External ? "Uygulama listesi kişisel profilin için kaydedildi." :
                    "Kısayollar etkin. Seçimlerin kaydedildi.";
            }
            catch (Exception error)
            {
                status.Text = "İşlem tamamlanamadı. Ayarları kontrol edip tekrar dene.";
                MessageBox.Show(this, error.GetBaseException().Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
                foreach (var item in new IDisposable[] { title, heading, body, small, mark })
                    if (item != null) item.Dispose();
            base.Dispose(disposing);
        }
    }
}

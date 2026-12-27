using System;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Pruva
{
    public sealed class ToolsForm : Form
    {
        private readonly DesktopTools manager;
        private readonly Func<string, bool> confirm;
        private readonly float scale;
        private readonly Icon mark;
        private readonly Font title, heading, body, small;
        private readonly Label selectedName, description, status;
        private readonly Button backups;
        private readonly Button[] rows;
        private readonly Button[] actions = new Button[3];
        private readonly Label[] notes = new Label[3];
        private readonly Timer followUp = new Timer { Interval = 1800 };
        private readonly Color surface = Color.FromArgb(29, 34, 45);
        private readonly Color muted = Color.FromArgb(176, 189, 209);
        private readonly Color blue = Color.FromArgb(127, 206, 255);
        private readonly Color coral = Color.FromArgb(255, 160, 155);
        private DesktopTool[] tools;
        private int selected, pendingIndex;
        private ToolAction pending;

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int value, int size);

        internal ToolsForm(DesktopTools source) : this(source, null) { }

        public ToolsForm(DesktopTools source, Func<string, bool> ask)
        {
            manager = source;
            confirm = ask ?? (message => MessageBox.Show(this, message, "Pruva • İşlemi onayla",
                MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) == DialogResult.Yes);
            tools = manager.Read();
            Text = "Pruva • Araçları yönet";
            AutoScaleMode = AutoScaleMode.None;
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = MinimizeBox = false;
            BackColor = Color.FromArgb(16, 19, 26);
            ForeColor = Color.FromArgb(242, 246, 255);
            using (var g = CreateGraphics())
            {
                var area = Screen.FromPoint(Cursor.Position).WorkingArea;
                scale = Math.Min(g.DpiX / 96f, Math.Min((area.Height - 78) / 560f, (area.Width - 40) / 800f));
            }
            ClientSize = new Size(Dip(800), Dip(560));
            int dark = 1;
            DwmSetWindowAttribute(Handle, 20, ref dark, 4);
            mark = Package.GetIcon(48);
            Icon = mark;
            title = Face(26, true);
            heading = Face(16, true);
            body = Face(14, false);
            small = Face(13, false);
            Font = body;
            Caption("Araçları yönet", title, ForeColor, 24, 15, 365, 40);
            Caption("Durumlar bu oturumu gösterir. Her aracı ayrı yönetebilirsin.", body, muted, 25, 55, 444, 26);
            AddButton("installed", "Yüklü uygulamalar", 485, 28, 168, 38).Click += (s, e) => {
                try
                {
                    manager.ShowInstalledApps();
                    status.Text = "Uygulamayı Windows ayarlarında bulup … → Kaldır ile onayla.";
                    status.ForeColor = blue;
                }
                catch (Exception error) { ShowError(error); }
            };
            AddButton("refresh", "Yenile", 663, 28, 113, 38).Click += (s, e) => RefreshTools();
            rows = new Button[tools.Length];
            for (int i = 0; i < rows.Length; ++i)
            {
                int index = i;
                var row = AddButton("tool" + i, "", 24, 101 + i * 64, 245, 58);
                row.Click += (s, e) => { selected = index; DisplayTool(); };
                row.Paint += (s, e) => PaintRow(row, e.Graphics, index);
                rows[i] = row;
            }
            selectedName = Caption("", heading, ForeColor, 296, 98, 480, 29);
            description = Caption("", body, muted, 296, 130, 480, 46);
            string[] labels = { "Bu oturum", "Otomatik başlangıç", "Kaldırma" };
            string[] ids = { "closeTool", "disable", "remove" };
            for (int i = 0; i < 3; i++)
            {
                int y = 187 + 101 * i;
                Caption(labels[i], heading, ForeColor, 296, y, 308, 25);
                notes[i] = Caption("", small, muted, 296, y + 24, 314, 59);
                var button = AddButton(ids[i], "", 628, y + 17, 148, 42);
                button.ForeColor = i == 2 ? coral : blue;
                button.Click += (s, e) => InvokeAction((ToolAction)button.Tag);
                actions[i] = button;
                if (i < 2) Caption("", body, muted, 296, y + 89, 480, 1).BackColor = surface;
            }
            status = Caption("", small, muted, 25, 488, 488, 58);
            status.Name = "status";
            backups = AddButton("backups", "Yedekler", 522, 499, 120, 38);
            backups.Click += (s, e) => {
                try { manager.ShowBackup(); }
                catch (Exception error) { ShowError(error); }
            };
            var done = AddButton("done", "Bitti", 653, 499, 123, 38);
            done.BackColor = blue;
            done.ForeColor = BackColor;
            done.DialogResult = DialogResult.Cancel;
            CancelButton = done;
            followUp.Tick += (s, e) => VerifyRequest();
            DisplayTool();
        }

        private int Dip(int pixels) { return (int)Math.Round(pixels * scale); }
        private Font Face(int pixels, bool bold)
        {
            return new Font(bold ? "Segoe UI Semibold" : "Segoe UI", scale * pixels, GraphicsUnit.Pixel);
        }

        private void Place(Control c, int x, int y, int w, int h)
        {
            c.SetBounds(Dip(x), Dip(y), Dip(w), Dip(h));
            c.TabIndex = Controls.Count;
            Controls.Add(c);
        }

        private Label Caption(string text, Font font, Color color, int x, int y, int w, int h)
        {
            var label = new Label { Text = text, TextAlign = ContentAlignment.MiddleLeft, ForeColor = color,
                Font = font, UseMnemonic = false };
            Place(label, x, y, w, h);
            return label;
        }

        private Button AddButton(string name, string text, int x, int y, int w, int h)
        {
            var button = new Button { Name = name, Text = text, FlatStyle = FlatStyle.Flat, BackColor = surface,
                UseVisualStyleBackColor = false, Cursor = Cursors.Hand };
            button.FlatAppearance.BorderSize = 0;
            Place(button, x, y, w, h);
            return button;
        }

        private static string State(DesktopTool tool)
        {
            return tool.Running ? "Çalışıyor" : tool.Detected ? "Kapalı" : "Bulunamadı";
        }

        private void PaintRow(Button row, Graphics g, int index)
        {
            var tool = tools[index];
            if (index == selected)
                using (var brush = new SolidBrush(blue)) g.FillRectangle(brush, 0, 0, Dip(3), row.Height);
            var flags = TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding;
            TextRenderer.DrawText(g, tool.Name, body, new Rectangle(Dip(14), 0, Dip(145), row.Height), ForeColor, flags);
            TextRenderer.DrawText(g, State(tool), small, new Rectangle(Dip(147), 0, Dip(84), row.Height),
                tool.Running ? Color.FromArgb(105, 224, 203) : muted, flags | TextFormatFlags.Right);
        }

        private void SetAction(int index, ToolAction action, string note)
        {
            var button = actions[index];
            button.Tag = action;
            button.Visible = action != ToolAction.None;
            button.Enabled = pending == ToolAction.None;
            button.Text = index == 0 ? "Kapat" : index == 2 ? (tools[selected].Detected ? "Kaldır…" : "Uygulamaları aç…") :
                action == ToolAction.StartupSettings ? "Başlangıç ayarları…" : "Devre dışı bırak";
            notes[index].Text = note;
            notes[index].Width = Dip(action == ToolAction.None ? 480 : 314);
        }

        private void DisplayTool()
        {
            for (int i = 0; i < rows.Length; i++)
            {
                rows[i].BackColor = selected == i ? Color.FromArgb(25, 52, 78) : surface;
                rows[i].AccessibleName = tools[i].Name + " • " + State(tools[i]);
                rows[i].Invalidate();
            }
            var tool = tools[selected];
            selectedName.Text = tool.Name;
            description.Text = tool.Description;
            SetAction(0, tool.Close, tool.CloseNote);
            SetAction(1, tool.Disable, tool.StartupNote);
            SetAction(2, tool.Remove, tool.RemoveNote);
            backups.Visible = Directory.Exists(manager.Backup);
            status.ForeColor = muted;
            status.Text = "Windows ayarlarında yaptığın işlemlerden sonra Yenile’ye bas.";
        }

        private void RefreshTools()
        {
            try { tools = manager.Read(); DisplayTool(); }
            catch (Exception error) { ShowError(error); }
        }

        private void ShowError(Exception error)
        {
            status.ForeColor = coral;
            status.Text = error.GetBaseException().Message;
            if (status.Text.Length > 140)
                MessageBox.Show(this, status.Text, "Pruva", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        private void InvokeAction(ToolAction action)
        {
            var tool = tools[selected];
            string effect = action == tool.Close ? tool.CloseNote : action == tool.Disable ? tool.StartupNote : tool.RemoveNote;
            if (action == ToolAction.DisablePanel || action == ToolAction.RemovePanel)
                effect += "\n\nYedek klasörü\n" + manager.Backup;
            if (action != ToolAction.InstalledApps && action != ToolAction.StartupSettings &&
                !confirm(tool.Name + "\n\n" + effect + "\n\nDevam edilsin mi?")) return;
            try
            {
                string result = manager.Execute(selected, action);
                if (action == tool.Close || action == ToolAction.DisableBar)
                {
                    pending = action;
                    pendingIndex = selected;
                    followUp.Start();
                }
                tools = manager.Read();
                DisplayTool();
                status.Text = result;
                status.ForeColor = blue;
            }
            catch (Exception error) { ShowError(error); }
        }

        private void VerifyRequest()
        {
            followUp.Stop();
            var request = pending;
            pending = ToolAction.None;
            try
            {
                tools = manager.Read();
                DisplayTool();
                var tool = tools[pendingIndex];
                bool disable = request == ToolAction.DisableBar;
                bool failed = disable ? manager.OwnBarEntry() : tool.Running;
                status.ForeColor = failed ? coral : blue;
                status.Text = disable
                    ? (failed ? "YASB başlangıç kaydı hâlâ mevcut. YASB ayarlarını kontrol et." : "YASB başlangıç kaydı artık görünmüyor.")
                    : tool.Name + (failed ? " hâlâ çalışıyor. Uygulama menüsünden çıkış yapıp listeyi yenile." : " kapandı.");
            }
            catch (Exception error) { ShowError(error); }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
                foreach (var item in new IDisposable[] { followUp, title, heading, body, small, mark })
                    if (item != null) item.Dispose();
            base.Dispose(disposing);
        }
    }
}

using System;
using System.ComponentModel;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Pruva
{
    public sealed class Home : Form
    {
        private readonly float scale;
        private readonly Font title, body, heading, symbols, tiny;
        private readonly Icon mark;
        private readonly Action<string> launch;
        private static readonly Color Blue = Color.FromArgb(127, 206, 255);
        private static readonly Color TextColor = Color.FromArgb(242, 246, 255);
        private static readonly Color Muted = Color.FromArgb(176, 189, 209);

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int value, int size);

        public Home(Action<string> launchTool)
        {
            launch = launchTool;
            Text = "Pruva";
            AutoScaleMode = AutoScaleMode.None;
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            BackColor = Color.FromArgb(16, 19, 26);
            DoubleBuffered = true;
            using (var g = CreateGraphics())
            {
                var area = Screen.FromPoint(Cursor.Position).WorkingArea;
                scale = Math.Min(g.DpiX / 96f, Math.Min((area.Height - 76) / 708f, (area.Width - 36) / 506f));
            }
            ClientSize = new Size(Dip(506), Dip(708));
            int dark = 1;
            DwmSetWindowAttribute(Handle, 20, ref dark, 4);
            mark = Package.GetIcon(64);
            Icon = mark;
            title = Face("Segoe UI Semibold", 32);
            heading = Face("Segoe UI Semibold", 17);
            body = Face("Segoe UI", 14);
            tiny = Face("Segoe UI", 13);
            symbols = Face("Segoe Fluent Icons", 21);
            AddTool("setup", "Kurulum ve bakım", "Uygulamalar, Windows ayarları ve temizlik", "\uEA18", Blue);
            AddTool("layout", "Masaüstü düzeni", "YASB üst çubuğu ve sol panel", "\uE770", Color.FromArgb(105, 224, 203));
            AddTool("dock", "Sol panel", "Açık pencereler ve sabitlenen uygulamalar", "\uE8A9", Color.FromArgb(186, 163, 254));
            AddTool("monitor", "Ekran parlaklığı", "Her ekranın ışığını ayrı ayarla", "\uE706", Color.FromArgb(255, 205, 111));
            AddTool("shortcuts", "Kısayollar", "Win+C, V, X ve A için uygulamaları seç", "\uE765", Color.FromArgb(255, 159, 183));
            AddTool("manage", "Araçları yönet", "Kapat, başlangıçta devre dışı bırak veya kaldır", "\uE713", Blue);
        }

        private int Dip(float pixels) { return (int)Math.Round(scale * pixels); }

        private Font Face(string family, int pixels)
        {
            return new Font(family, scale * pixels, GraphicsUnit.Pixel);
        }

        private void LabelAt(Graphics g, string text, Font font, Color color, int x, int y, int w, int h, bool center = false)
        {
            var bounds = new Rectangle(Dip(x), Dip(y), Dip(w), Dip(h));
            var flags = TextFormatFlags.SingleLine | TextFormatFlags.NoPadding | TextFormatFlags.VerticalCenter |
                TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
            if (center) flags |= TextFormatFlags.HorizontalCenter;
            TextRenderer.DrawText(g, text, font, bounds, color, flags);
        }

        private void Box(Graphics g, Color color, int x, int y, int w, int h, int radius)
        {
            int d = Dip(radius * 2);
            using (var path = new GraphicsPath())
            using (var brush = new SolidBrush(color))
            {
                path.AddArc(Dip(x), Dip(y), d, d, 180, 90);
                path.AddArc(Dip(x + w) - d, Dip(y), d, d, 270, 90);
                path.AddArc(Dip(x + w) - d, Dip(y + h) - d, d, d, 0, 90);
                path.AddArc(Dip(x), Dip(y + h) - d, d, d, 90, 90);
                path.CloseFigure();
                g.FillPath(brush, path);
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            // Soft contour lines carry the sail mark across the header.
            for (int n = 0; n < 22; ++n)
            {
                using (var pen = new Pen(Color.FromArgb(102 - n * 4, 86, 174, 255), scale))
                    g.DrawBezier(pen, Dip(214 + n * 3), Dip(-12), Dip(343), Dip(184 - n * 4),
                        Dip(406), Dip(-72 + n * 4), Dip(520), Dip(34 + n * 4));
            }
            g.DrawIcon(mark, new Rectangle(Dip(25), Dip(25), Dip(62), Dip(62)));
            LabelAt(g, "Pruva", title, TextColor, 101, 18, 140, 46);
            LabelAt(g, "Windows 11 araçları", body, Muted, 103, 61, 185, 24);
            LabelAt(g, "Yalnızca kurulum ve bakım yönetici izni ister.", tiny, Muted, 28, 656, 360, 32);
            LabelAt(g, "v" + Package.Version, tiny, Blue, 411, 656, 74, 32, true);
        }

        private void AddTool(string name, string caption, string detail, string glyph, Color accent)
        {
            var button = new Button {
                Name = name, AccessibleName = caption, AccessibleDescription = detail, TabIndex = Controls.Count,
                FlatStyle = FlatStyle.Flat, Cursor = Cursors.Hand, UseVisualStyleBackColor = false
            };
            button.FlatAppearance.BorderSize = 0;
            button.SetBounds(Dip(24), Dip(110 + Controls.Count * 91), Dip(458), Dip(81));
            button.Paint += (sender, e) => {
                var g = e.Graphics;
                g.Clear(BackColor);
                g.SmoothingMode = SmoothingMode.AntiAlias;
                bool hover = button.ClientRectangle.Contains(button.PointToClient(Cursor.Position));
                bool primary = name == "setup";
                Color border = primary ? Color.FromArgb(55, 95, 142) : Color.FromArgb(47, 55, 70);
                Color fill = primary ? Color.FromArgb(25, 45, 70) : Color.FromArgb(29, 34, 45);
                Box(g, button.Focused ? accent : border, 0, 0, 457, 80, 15);
                Box(g, hover ? Color.FromArgb(40, 54, 73) : fill, 1, 1, 455, 78, 14);
                Box(g, Color.FromArgb(30, accent), 16, 18, 44, 44, 12);
                LabelAt(g, glyph, symbols, accent, 16, 18, 44, 44, true);
                LabelAt(g, caption, heading, TextColor, 76, 13, 330, 26);
                LabelAt(g, detail, body, Muted, 76, 40, 330, 24);
                LabelAt(g, "\uE76C", symbols, hover || primary ? accent : Muted, 410, 22, 34, 36, true);
            };
            button.GotFocus += (sender, e) => button.Invalidate();
            button.LostFocus += (sender, e) => button.Invalidate();
            button.Click += (sender, e) => {
                try { launch(name); }
                catch (Win32Exception error)
                {
                    if (error.NativeErrorCode != 1223) ShowError(error.Message);
                }
                catch (Exception error) { ShowError(error.GetBaseException().Message); }
            };
            Controls.Add(button);
        }

        private void ShowError(string message)
        {
            MessageBox.Show(this, message, "Pruva", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                foreach (var item in new IDisposable[] { title, body, heading, symbols, tiny, mark })
                    if (item != null) item.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}

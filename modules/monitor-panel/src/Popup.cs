using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;

namespace MonitorPanel
{
    internal sealed class Popup
    {
        internal readonly Window Window;
        private readonly StackPanel rows;
        private readonly TextBlock status;
        private readonly Button reload;
        private readonly Func<List<Display>> read;
        private readonly Func<Display, int, int> set;
        private readonly DispatcherTimer topology = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(450) };
        private readonly Dictionary<Display, Action<int?, string>> report = new Dictionary<Display, Action<int?, string>>();
        private readonly Dictionary<Display, int> pending = new Dictionary<Display, int>();
        private Native.Rect work;
        private bool loading, rescan, busy, closing, openAsus;
        private int generation;

        [STAThread]
        public static void Main()
        {
            var app = new Application();
            var popup = new Popup(Hardware.Read, Hardware.Set);
            popup.Connect();
            app.Run(popup.Window);
        }

        internal Popup(Func<List<Display>> read, Func<Display, int, int> set)
        {
            this.read = read;
            this.set = set;
            using (var stream = typeof(Popup).Assembly.GetManifestResourceStream("Popup.xaml"))
                Window = (Window)XamlReader.Load(stream);
            rows = (StackPanel)Window.FindName("Rows");
            status = (TextBlock)Window.FindName("Status");
            reload = (Button)Window.FindName("Reload");
            reload.Click += delegate { Refresh(); };
            ((Button)Window.FindName("Close")).Click += delegate { Dismiss(); };
            Window.PreviewKeyDown += delegate(object sender, KeyEventArgs e) {
                if (e.Key == Key.Escape) Dismiss();
                if (e.Key == Key.F5) Refresh();
            };
        }

        private void Connect()
        {
            work = Native.WorkArea();
            Window.SourceInitialized += delegate {
                HwndSource.FromHwnd(new WindowInteropHelper(Window).Handle).AddHook(Messages);
                Native.Place(Window, work);
            };
            Window.ContentRendered += delegate { Native.Place(Window, work); };
            Window.Loaded += delegate {
                Window.Activate();
                Refresh();
            };
            Window.Deactivated += delegate { Dismiss(); };
            Window.Closing += delegate(object sender, System.ComponentModel.CancelEventArgs e) {
                if (closing) return;
                if (busy)
                {
                    e.Cancel = true;
                    Window.Dispatcher.BeginInvoke(new Action(Dismiss));
                    return;
                }
                closing = true;
                topology.Stop();
            };
            topology.Tick += delegate {
                topology.Stop();
                work = Native.WorkArea();
                Native.Place(Window, work);
                Refresh();
            };
        }

        private IntPtr Messages(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (msg == 0x007E || (msg == 0x0219 && wParam.ToInt64() == 7)) // Display or device tree change.
            {
                generation++;
                pending.Clear();
                rows.IsEnabled = false;
                topology.Stop();
                if (!closing) topology.Start();
            }
            if (msg == 0x02E0) // Reposition after WPF applies the new DPI.
                Window.Dispatcher.BeginInvoke(new Action(delegate { Native.Place(Window, work); }));
            return IntPtr.Zero;
        }

        private void Dismiss()
        {
            if (closing) return;
            closing = true;
            topology.Stop();
            Window.Hide();
            if (!busy) Finish();
        }

        private void Finish()
        {
            if (openAsus)
            {
                try { Process.Start(new ProcessStartInfo(Hardware.AsusPanel) { UseShellExecute = false }); }
                catch (Exception)
                {
                    MessageBox.Show("ASUS paneli açılamadı. Monitör Paneli kurulumunu kontrol et.", "Win11 Kit");
                }
            }
            Window.Close();
        }

        internal async void Refresh()
        {
            if (closing) return;
            if (busy || loading) { rescan = true; return; }
            int current = generation;
            rescan = false;
            loading = true;
            rows.IsEnabled = reload.IsEnabled = false;
            status.Text = "Ekranlar aranıyor…";
            try
            {
                var displays = await Task.Run(read);
                if (!closing && current == generation) Render(displays);
            }
            catch (Exception)
            {
                rows.Children.Clear();
                status.Text = "Okunamadı. Tekrar yenile.";
            }
            finally
            {
                loading = false;
                reload.IsEnabled = true;
                rows.IsEnabled = !topology.IsEnabled;
                if (rescan && !topology.IsEnabled) Refresh();
            }
        }

        internal void Render(List<Display> displays)
        {
            rows.Children.Clear();
            report.Clear();
            status.Text = displays.Count == 0 ? "Ekran bulunamadı" : displays.Count + " ekran bağlı";
            foreach (Display display in displays) AddCard(display, displays.Count(d => d.Asus) == 1);
        }

        private void AddCard(Display display, bool uniqueAsus)
        {
            var card = (Border)((DataTemplate)Window.FindResource("Screen")).LoadContent();
            rows.Children.Add(card);
            var slider = (Slider)card.FindName("Level");
            var value = (TextBlock)card.FindName("Value");
            var error = (TextBlock)card.FindName("Error");
            var title = (TextBlock)card.FindName("Title");
            var detail = (TextBlock)card.FindName("Detail");
            var button = (Button)card.FindName("Advanced");
            var stand = (System.Windows.Shapes.Path)card.FindName("Stand");
            var frame = (Border)card.FindName("Frame");
            var wallpaper = (Border)card.FindName("Wallpaper");
            var accent = display.Internal ? Color.FromRgb(111, 216, 201) : Color.FromRgb(120, 179, 255);
            slider.Foreground = frame.BorderBrush = stand.Stroke = new SolidColorBrush(accent);
            wallpaper.Background = new LinearGradientBrush(accent, display.Internal ?
                Color.FromRgb(28, 118, 139) : Color.FromRgb(89, 94, 196), 78);
            if (display.Internal)
            {
                frame.Margin = new Thickness(4, 4, 4, 8);
                stand.Data = Geometry.Parse("M1 30 H40 L37 31 H4 Z");
            }
            title.Text = display.Name;
            title.ToolTip = display.Name;
            detail.Text = "Ekran " + display.Device.Replace(@"\\.\DISPLAY", "") +
                (display.Primary ? "  ·  Ana ekran" : display.Internal ? "  ·  Dahili" : "  ·  Harici");
            AutomationProperties.SetName(slider, title.Text + " " + detail.Text + " parlaklığı");
            button.Visibility = display.Asus && uniqueAsus && File.Exists(Hardware.AsusPanel)
                ? Visibility.Visible : Visibility.Collapsed;
            button.Click += delegate { openAsus = true; Dismiss(); };

            bool updating = false;
            report[display] = delegate(int? level, string message) {
                updating = true;
                if (level.HasValue)
                {
                    slider.Value = level.Value;
                    value.Text = "%" + level.Value;
                }
                else value.Text = "—";
                error.Text = message;
                error.Visibility = String.IsNullOrEmpty(message) ? Visibility.Collapsed : Visibility.Visible;
                slider.Visibility = level.HasValue ? Visibility.Visible : Visibility.Collapsed;
                updating = false;
            };
            report[display](display.Available ? (int?)display.Brightness : null, display.Error);
            slider.ValueChanged += delegate {
                if (updating || closing || loading || !rows.IsEnabled || !display.Available) return;
                int requested = (int)Math.Round(slider.Value);
                value.Text = "%" + requested;
                error.Visibility = Visibility.Collapsed;
                pending[display] = requested;
                Flush();
            };
            slider.PreviewMouseWheel += delegate(object sender, MouseWheelEventArgs e) {
                slider.Value += Math.Sign(e.Delta);
                e.Handled = true;
            };
        }

        internal bool Busy { get { return busy; } }

        // Only the dispatcher touches the queue. One device call runs at a time,
        // with at most one newer value per screen waiting during a drag.
        private async void Flush()
        {
            if (busy) return;
            busy = true;
            while (pending.Count > 0)
            {
                var entry = pending.First();
                var display = entry.Key;
                pending.Remove(display);
                int? actual = null;
                string message = null;
                try
                {
                    actual = await Task.Run(() => set(display, entry.Value));
                }
                catch (Exception e)
                {
                    message = e is InvalidOperationException ? e.Message : "Parlaklık ayarlanamadı. Yenile.";
                }
                if (!pending.ContainsKey(display) && !closing) report[display](actual, message);
            }
            busy = false;
            if (closing) Finish();
            else if (rescan && !topology.IsEnabled) Refresh();
        }
    }
}

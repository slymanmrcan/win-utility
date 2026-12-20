using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;

namespace DesktopPanel
{
    internal sealed class PanelWindow : Window
    {
        private readonly Controller owner;
        private readonly StackPanel strip = new StackPanel();
        private readonly Dictionary<string, Button> buttons = new Dictionary<string, Button>(Pins.Match);
        private Display display;
        private AppBar appBar;
        private readonly bool offscreen;
        private IntPtr handle;
        private Point down;
        private Button dragSource;
        private readonly Border divider;
        private readonly ScrollViewer scroller;
        internal Display Monitor { get { return display; } }

        private static Brush ColorOf(string key) { return (Brush)Application.Current.Resources[key]; }

        private static TextBlock Glyph(string text, int size)
        {
            return new TextBlock {
                FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"),
                Text = text, FontSize = size, HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }

        private static Border Divider()
        {
            return new Border { Height = 1, Width = 25, Background = ColorOf("Line"),
                                Margin = new Thickness(0, 6, 0, 6) };
        }

        private static void Try(Action action)
        {
            try { action(); }
            catch (Exception error)
            {
                MessageBox.Show(error.Message, "Desktop Panel", MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }

        private static void Shell(ushort key)
        {
            if (!Native.ShellShortcut(key))
                throw new InvalidOperationException("Release any modifier keys and try again.");
        }

        private static void Open(string uri)
        {
            Process.Start(new ProcessStartInfo(uri) { UseShellExecute = true });
        }

        private static Button Tool(string label, FrameworkElement content, int height, Action action)
        {
            var button = new Button { Content = content, ToolTip = label, Height = height };
            AutomationProperties.SetName(button, label);
            button.Click += (s, e) => Try(action);
            return button;
        }

        private static void AddItem(ContextMenu menu, string text, Action action)
        {
            var item = new MenuItem { Header = text, IsEnabled = action != null };
            if (action != null) item.Click += (s, e) => Try(action);
            menu.Items.Add(item);
        }

        private ContextMenu PanelMenu()
        {
            var menu = new ContextMenu();
            AddItem(menu, "Desktop Panel   /   Preview", null);
            AddItem(menu, "Windows settings", () => Open("ms-settings:"));
            AddItem(menu, "Exit panel", () => Close());
            return menu;
        }

        internal PanelWindow(Controller controller, Display screen, bool test)
        {
            owner = controller;
            offscreen = test;
            display = screen;
            Title = "Desktop Panel";
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            ShowActivated = false;
            Topmost = !test;
            UseLayoutRounding = true;
            Background = ColorOf("Surface");
            WindowStartupLocation = WindowStartupLocation.Manual;
            Width = owner.Config.WidthDip;
            Height = 420;
            Left = -30000;
            Top = -30000;
            var layout = new DockPanel { Margin = new Thickness(0, 6, 0, 6) };
            var top = new StackPanel();
            DockPanel.SetDock(top, Dock.Top);
            var mark = new UniformGrid { Columns = 2, Rows = 2, Width = 22, Height = 22,
                                         HorizontalAlignment = HorizontalAlignment.Center };
            for (int i = 0; i < 4; i++)
                mark.Children.Add(new Border { Margin = new Thickness(0.7), CornerRadius = new CornerRadius(0.8),
                                              Background = ColorOf("Accent") });
            top.Children.Add(Tool("Start", mark, 42, () => Shell(0)));
            if (owner.Config.Search != "off")
            {
                bool raycast = owner.Config.Search == "raycast";
                top.Children.Add(Tool(raycast ? "Raycast" : "Search", Glyph("\uE721", 19), 38, () => {
                    if (raycast) Pin.OpenAppId("Raycast.Raycast_qypenmj9wpt2a!Raycast");
                    else Shell(0x53);
                }));
            }
            top.Children.Add(Divider());
            layout.Children.Add(top);

            var bottom = new StackPanel();
            DockPanel.SetDock(bottom, Dock.Bottom);
            bottom.Children.Add(Divider());
            bottom.Children.Add(Tool("Focus system tray", Glyph("\uE70E", 15), 32, () => Shell(0x42)));
            bottom.Children.Add(Tool("Sound", Glyph("\uE767", 17), 34, () => Open("ms-settings:sound")));
            bottom.Children.Add(Tool("Network", Glyph("\uE701", 17), 34, () => Open("ms-settings:network-status")));
            bottom.Children.Add(Tool("Power and battery", Glyph("\uE83F", 18), 34, () => Open("ms-settings:powersleep")));
            bottom.Children.Add(Tool("Settings", Glyph("\uE713", 18), 36, () => Open("ms-settings:")));
            var more = Tool("Panel menu / Exit", Glyph("\uE712", 17), 30, () => ShowMenu(PanelMenu()));
            bottom.Children.Add(more);
            layout.Children.Add(bottom);

            divider = Divider();
            scroller = new ScrollViewer {
                VerticalScrollBarVisibility = ScrollBarVisibility.Hidden,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Content = strip
            };
            scroller.PreviewMouseWheel += (s, e) => {
                scroller.ScrollToVerticalOffset(scroller.VerticalOffset - Math.Sign(e.Delta) * 44);
                e.Handled = true;
            };
            layout.Children.Add(scroller);
            Content = new Border { Background = Background, BorderBrush = ColorOf("Line"),
                                   BorderThickness = new Thickness(0,0,1,0), Child = layout };
            ContextMenu = PanelMenu();
            PreviewKeyDown += (s, e) => { if (e.Key == Key.Escape) Close(); };
            SourceInitialized += (s, e) => {
                handle = new WindowInteropHelper(this).Handle;
                HwndSource.FromHwnd(handle).AddHook(Messages);
                // Put the HWND on its monitor before negotiating the edge.
                Place();
                if (!offscreen && owner.Config.ReserveSpace) appBar = new AppBar(handle);
            };
            Closing += (s, e) => { if (appBar != null) appBar.Dispose(); };
        }

        internal void Place(Display current = null)
        {
            if (current != null) display = current;
            Box? strip = appBar == null ? null : appBar.Reserve(display, display.PanelWidth(owner.Config));
            Box area = display.Placement(owner.Config, strip);
            Box actual;
            if (!offscreen && Native.GetWindowRect(handle, out actual) && actual.Equals(area)) return;
            Native.SetWindowPos(handle, IntPtr.Zero, offscreen ? -30000 : area.Left,
                offscreen ? -30000 : area.Top, area.Right - area.Left, Math.Max(1, area.Bottom - area.Top),
                0x14); // SWP_NOZORDER | SWP_NOACTIVATE
        }

        private IntPtr Messages(IntPtr hwnd, int message, IntPtr w, IntPtr l, ref bool handled)
        {
            // WM_DISPLAYCHANGE, WM_DPICHANGED, WM_SETTINGCHANGE and shell restart.
            if (message == 0x0002 && appBar != null) appBar.Dispose(); // WM_DESTROY
            if ((appBar != null && appBar.NeedsLayout(message, w)) ||
                message == 0x7E || message == 0x2E0 || message == 0x1A || message == Native.TaskbarCreated)
                owner.Schedule(true);
            return IntPtr.Zero;
        }

        private void ShowMenu(ContextMenu menu)
        {
            menu.Placement = PlacementMode.MousePoint;
            menu.PlacementTarget = this;
            menu.IsOpen = true;
        }

        private ContextMenu AppMenu(Group group)
        {
            var menu = new ContextMenu();
            AddItem(menu, group.App.Label, null);
            foreach (var task in group.Windows) AddItem(menu, task.Title, () => task.Switch(false));
            if (group.App.Valid)
            {
                AddItem(menu, "Launch", group.App.Launch);
                AddItem(menu, group.Pinned ? "Unpin" : "Pin to panel",
                    () => owner.Edit(group.App, group.Pinned ? -1 : owner.Pinned.Items.Count));
            }
            AddItem(menu, "Exit panel", () => Close());
            return menu;
        }

        private Button AppButton()
        {
            var item = new Button { Height = 44, AllowDrop = true };
            item.Click += (s, e) => Try(() => {
                var group = (Group)item.Tag;
                if (group.Windows.Count == 0) group.App.Launch();
                else if (group.Windows.Count == 1) group.Windows[0].Switch(group.Active);
                else ShowMenu(AppMenu(group));
            });
            item.ContextMenu = new ContextMenu();
            item.ContextMenuOpening += (s, e) => item.ContextMenu = AppMenu((Group)item.Tag);
            item.PreviewMouseLeftButtonDown += (s, e) => {
                down = e.GetPosition(this);
                dragSource = item;
            };
            item.PreviewMouseLeftButtonUp += (s, e) => dragSource = null;
            item.PreviewMouseMove += (s, e) => {
                if (dragSource != item || e.LeftButton != MouseButtonState.Pressed) return;
                var group = (Group)item.Tag;
                if (!group.Pinned || Math.Abs(e.GetPosition(this).Y - down.Y) < SystemParameters.MinimumVerticalDragDistance) return;
                dragSource = null;
                item.ReleaseMouseCapture();
                Try(() => DragDrop.DoDragDrop(item, new DataObject("DesktopPanel.Pin", group.Key), DragDropEffects.Move));
            };
            item.DragOver += (s, e) => {
                e.Effects = ((Group)item.Tag).Pinned && e.Data.GetDataPresent("DesktopPanel.Pin", false)
                    ? DragDropEffects.Move : DragDropEffects.None;
                e.Handled = true;
            };
            item.Drop += (s, e) => Try(() => {
                var target = (Group)item.Tag;
                if (!target.Pinned) return;
                string key = e.Data.GetData("DesktopPanel.Pin", false) as string;
                var pins = owner.Pinned.Items;
                var pin = pins.FirstOrDefault(p => Pins.Match.Equals(p.Key, key));
                int dest = pins.FindIndex(p => Pins.Match.Equals(p.Key, target.Key));
                if (pin != null && dest >= 0 && pins.IndexOf(pin) != dest) owner.Edit(pin, dest);
            });
            return item;
        }

        private static void SetGroup(Button item, Group group)
        {
            var old = item.Tag as Group;
            item.Tag = group;
            if (old != null && old.Active == group.Active && old.Icon == group.Icon &&
                old.Label == group.Label && old.Windows.Count == group.Windows.Count) return;
            item.ToolTip = group.Label;
            AutomationProperties.SetName(item, group.Label);
            item.Background = group.Active ? ColorOf("Selected") : Brushes.Transparent;
            var face = new Grid { Height = 44 };
            if (group.Icon != null)
            {
                var image = new Image { Source = group.Icon, Width = 25, Height = 25 };
                RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.HighQuality);
                face.Children.Add(image);
            }
            else face.Children.Add(Glyph("\uECAA", 21));
            if (group.Windows.Count != 0)
                face.Children.Add(new Border {
                    Width = group.Active ? 3 : 4, Height = group.Active ? 21 : 4,
                    CornerRadius = new CornerRadius(2), Margin = new Thickness(1,0,0,0),
                    HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center,
                    Background = ColorOf(group.Active ? "Accent" : "Idle")
                });
            item.Content = face;
        }

        internal void Refresh(List<Group> groups)
        {
            var order = new List<UIElement>();
            bool pinned = false;
            foreach (var group in groups)
            {
                if (pinned && !group.Pinned) order.Add(divider);
                pinned = group.Pinned;
                Button item;
                if (!buttons.TryGetValue(group.Key, out item)) buttons.Add(group.Key, item = AppButton());
                SetGroup(item, group);
                order.Add(item);
            }
            foreach (var key in buttons.Keys.Where(k => groups.All(g => !Pins.Match.Equals(k, g.Key))).ToArray())
                buttons.Remove(key);
            if (!strip.Children.Cast<UIElement>().SequenceEqual(order))
            {
                strip.Children.Clear();
                foreach (var element in order) strip.Children.Add(element);
            }
        }
    }
}

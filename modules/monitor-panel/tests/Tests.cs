using System;
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace MonitorPanel
{
    internal static class Tests
    {
        private static void Check(bool ok, string label)
        {
            if (!ok) throw new InvalidOperationException("FAIL " + label);
            Console.WriteLine("PASS " + label);
        }

        private static Display Sample(bool laptop, int level)
        {
            return new Display {
                Internal = laptop, Asus = !laptop, Primary = !laptop,
                Device = laptop ? @"\\.\DISPLAY1" : @"\\.\DISPLAY2",
                Name = laptop ? "Dizüstü ekranı" : "ASUS VA24EHF",
                Id = laptop ? "A" : "B", Brightness = level
            };
        }

        private static bool Refused(List<Native.Screen> screens, Display target)
        {
            try { Hardware.Resolve(screens, target); return false; }
            catch (InvalidOperationException) { return true; }
        }

        private static void Devices()
        {
            Check(Hardware.Raw(50, 20, 180) == 100 && Hardware.Percent(100, 20, 180) == 50 &&
                Hardware.Raw(-1, 0, 255) == 0 && Hardware.Raw(120, 0, 255) == 255, "DDC bounds and scaling");
            Check(Native.InstanceId(@"\\?\DISPLAY#TST0000#5&2&UID7#{GUID}") ==
                Hardware.InstanceId(@"DISPLAY\TST0000\5&2&UID7_0"), "WMI and monitor interface identity");
            var target = Sample(false, 72);
            var first = new Native.Screen { Device = target.Device, Ids = { "B" } };
            var screens = new List<Native.Screen> { first };
            Check(Hardware.Resolve(screens, target) == first, "resolve by device and instance");
            first.Ids[0] = "C";
            Check(Refused(screens, target), "reject a different monitor on the same output");
            first.Ids.Add("B");
            Check(Refused(screens, target), "reject ambiguous mirrored output");
            first.Ids.Remove("C");
            screens.Add(new Native.Screen { Device = "other", Ids = { "B" } });
            Check(Refused(screens, target), "reject duplicate identity");
            screens.Clear();
            Check(Refused(screens, target), "reject disconnected monitor");
        }

        private static void WaitFor(Popup popup)
        {
            var limit = DateTime.UtcNow.AddSeconds(4);
            while (popup.Busy && DateTime.UtcNow < limit)
                Dispatcher.CurrentDispatcher.Invoke(DispatcherPriority.Background, new Action(delegate { Thread.Sleep(1); }));
            Check(!popup.Busy, "queue drained");
        }

        private static void Interaction()
        {
            var external = Sample(false, 72);
            var laptop = Sample(true, 99);
            var unavailable = Sample(false, 0);
            unavailable.Error = "DDC/CI";
            var samples = new List<Display> { external, laptop, unavailable };
            var calls = new List<string>();
            var popup = new Popup(() => samples, delegate(Display display, int value) {
                calls.Add(display.Id + value);
                if (value == 6) throw new InvalidOperationException("Unable to read back");
                return value == 56 ? 55 : value;
            });
            popup.Render(samples);
            var rows = (StackPanel)popup.Window.FindName("Rows");
            var first = (Border)rows.Children[0];
            var second = (Border)rows.Children[1];
            var third = (Border)rows.Children[2];
            var a = (Slider)first.FindName("Level");
            var b = (Slider)second.FindName("Level");
            Check(a.Value == 72 && b.Value == 99 && !popup.Busy && calls.Count == 0, "no writes on load");
            Check(((Slider)third.FindName("Level")).Visibility == Visibility.Collapsed &&
                ((Button)first.FindName("Advanced")).Visibility == Visibility.Collapsed, "unavailable and ambiguous controls");
            a.Value = 50;
            a.Value = 51;
            a.Value = 56;
            b.Value = 80;
            WaitFor(popup);
            Check(calls.Count == 3 && calls[0] == "B50" && calls.Contains("B56") && calls.Contains("A80"),
                "coalesce drag without mixing displays");
            Check(a.Value == 55 && b.Value == 80, "readback does not trigger another write");
            a.Value = 6;
            WaitFor(popup);
            Check(((TextBlock)first.FindName("Error")).Visibility == Visibility.Visible && b.Value == 80,
                "failure isolated to affected card");
            popup.Window.Close();
        }

        private static void Preview(bool live)
        {
            var displays = live ? Hardware.Read() : new List<Display> { Sample(false, 72), Sample(true, 99) };
            foreach (var display in displays)
                Console.WriteLine("{0} {1}: {2}", display.Device, display.Name,
                    display.Available ? display.Brightness + "%" : display.Error);
            var popup = new Popup(() => displays, (d, v) => { throw new Exception("Unexpected write"); });
            popup.Render(displays);
            var content = (FrameworkElement)popup.Window.Content;
            content.Measure(new Size(popup.Window.Width, double.PositiveInfinity));
            content.Arrange(new Rect(0, 0, popup.Window.Width, content.DesiredSize.Height));
            content.UpdateLayout();
            var bitmap = new RenderTargetBitmap((int)content.ActualWidth, (int)content.ActualHeight, 96, 96, PixelFormats.Pbgra32);
            bitmap.Render(content);
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using (var file = File.Create(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Preview.png")))
                encoder.Save(file);
            Check(!popup.Busy && content.ActualHeight > 60, "rendered off-screen without writes");
            popup.Window.Close();
        }

        [STAThread]
        public static int Main(string[] args)
        {
            try
            {
                new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext());
                Devices();
                Interaction();
                Preview(args.Length == 1 && args[0] == "--probe");
                return 0;
            }
            catch (Exception e)
            {
                Console.Error.WriteLine(e);
                return 1;
            }
        }
    }
}

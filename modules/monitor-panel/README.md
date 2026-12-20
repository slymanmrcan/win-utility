# Monitor Panel

A standalone Windows 11 x64 WPF flyout for adjusting individual displays. It runs as the
current user on .NET Framework 4.8. It does not install anything or register for startup.

## Use

Double-click `Open.bat` to open the panel on the pointer's display. The release ZIP comes
prebuilt. A source checkout builds on first launch. Use `Build.bat` to rebuild after
editing the sources. The executable in `bin\MonitorPanel.exe` contains
its own UI resources and can be copied by itself.

- Drag a slider, use its arrow keys or scroll over it. Each card has a separate target.
- F5 reads all levels again. Display changes also schedule a fresh scan.
- Escape, the close button and switching to another window dismiss the popup.
- **ASUS denetimleri** opens the existing VA24EHF controller for profiles, FreeSync, color,
  contrast and other vendor controls. This optional shortcut appears only with a single
  matching monitor and an existing `%LOCALAPPDATA%\Programs\MonitorPaneli\MonitorPaneli.exe`.
  The controller and its vendor tools remain separate. They are not required for brightness.

## Optional YASB shortcut

YASB is configured separately. Back up its configuration before editing it. Add
`monitorpanel` to the desired bar's widget list and use this entry under `widgets`.
Replace the sample launch value with the absolute path of the built executable. Use
a path without spaces for the YASB 2.0.9 application launcher.

```yaml
  monitorpanel:
    type: "yasb.applications.ApplicationsWidget"
    options:
      class_name: "monitorpanel"
      label: "{data}"
      tooltip: true
      app_list:
        - icon: "\uE706"
          name: "Win11 Kit · Ekran parlaklığı"
          launch: 'C:\Tools\MonitorPanel.exe'
```

Use `.monitorpanel .label { font-family: "Segoe Fluent Icons"; color: #ffd17c; }`
in the bar stylesheet. Reload YASB to apply. Restore the backed-up configuration and
stylesheet and reload YASB to undo. The panel itself never edits the bar.

## Device access

The panel joins monitor interface IDs to active WMI instances. Windows supplies
the levels for built-in panels through `WmiMonitorBrightness`. Writes target the
corresponding `WmiMonitorBrightnessMethods` instance and read back the new value.
External monitors use the physical monitor APIs in `dxva2.dll`. DDC/CI must be supported
and enabled on the monitor and available through any adapter or dock. An inaccessible
control shows a message. Mirrored outputs with ambiguous physical handles are not written.

Reads and writes run off the UI thread. Requests are serialized and intermediate drag
values coalesced per display. Each write checks the display path again. A topology change
drops queued writes. No physical handles are retained between operations.

## Verification

Run `Build.bat`, `Build.bat test`, then `bin\MonitorTests.exe`. Tests use simulated writes,
check device matching, coalescing, error handling and readback, and render a sample
to `bin\Preview.png`. Use `bin\MonitorTests.exe --probe` to render real monitor readings.
Neither mode writes to hardware. Actual brightness changes require separate user approval.

Implementation references include Microsoft's [WMI brightness method](https://learn.microsoft.com/en-us/windows/win32/wmicoreprov/wmisetbrightness-method-in-class-wmimonitorbrightnessmethods),
[monitor enumeration](https://learn.microsoft.com/en-us/windows/win32/api/physicalmonitorenumerationapi/nf-physicalmonitorenumerationapi-getphysicalmonitorsfromhmonitor),
[brightness range](https://learn.microsoft.com/en-us/windows/win32/api/highlevelmonitorconfigurationapi/nf-highlevelmonitorconfigurationapi-getmonitorbrightness)
and [YASB's launcher](https://github.com/amnweb/yasb/blob/v2.0.9/src/core/widgets/yasb/applications.py).

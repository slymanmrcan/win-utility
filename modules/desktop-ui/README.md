# Desktop Panel preview

Double-click **Preview.bat** on x64 Windows 11 as a regular user. The release ZIP contains a prebuilt panel. A source checkout builds it with the installed .NET Framework 4.8 compiler. No SDK, external packages, administrator access, service or installer is needed. You can also run `bin\DesktopPanel.exe` directly. Keep the module directory together.

**Exit** from the bottom ellipsis menu or right-click the panel and choose **Exit panel**. Escape also exits while the panel has focus. Closing one panel closes them all. Remove the module folder to remove the preview. Only explicit pin edits write `state/pins.json`. Delete that file while closed to restore the default File Explorer pin.

## Controls

- The optional `--raycast` switch routes search to Raycast for this process only. The
  [layout launcher](../desktop-layout/README.md) passes it when the package is present.
  Running the preview normally keeps the configured search provider.
- Click a single-window app to switch, minimize or restore. A grouped button offers a window list. Right-click a supported app to pin or unpin. Drag one pinned icon onto another to reorder. Scroll through long lists.
- The blue line marks the active group. Dots mark other running apps. Both displays share one list.
- Minimized windows stay in the list. The panel skips tool and non-activating windows even if they request a taskbar button. An owned window still needs `WS_EX_APPWINDOW` to appear separately. Pins remain available when no windows qualify.
- Start, Search and the tray arrow request Windows shortcuts. Sound, network, battery and settings open Windows settings pages. The tray arrow focuses the existing notification area. Custom keyboard mappings may intercept shortcuts.
- Edit `config/panel.json` while closed. WidthDip accepts 48–56, TopInsetPx accepts 0–256 physical pixels, Monitors accepts "all" or "primary", Search accepts "windows", "raycast" or "off", and HideOnFullscreen is a boolean. Raycast uses the packaged app ID recorded in the handover notes.

## Isolation and limitations

The supplied configuration sets `"ReserveSpace": true`. Each visible monitor gets a Windows AppBar registration while the panel runs. Maximized windows that respect the Windows work area start at its right edge. A 52 DIP panel takes 52 physical pixels at 100% and 65 at 125%. The panel respects the larger of the existing top inset and the configured YASB inset. Manually positioned windows can still overlap the strip. Fullscreen applications can cover the display.

Exit the panel to release all reservations. Set `ReserveSpace` to `false` and relaunch to get the original overlay behavior. Older configurations without this key keep overlay mode. If the shell rejects registration the panel falls back to an overlay. No persistent taskbar, Explorer, YASB, keyboard or startup settings are changed. No DLL injection or polling service is involved. The standalone launcher never invokes the main installer.

Window events trigger coalesced enumeration. Display and taskbar messages recalculate placement. Fullscreen detection compares the foreground window bounds with each monitor. Protected or shared-host windows may have limited icons, grouping or activation. Pinning stores only the executable or packaged app identity. Command-line arguments and document paths are omitted. The prototype does not manage auto-start or installer integration.

## Verification

Run from this directory in Windows PowerShell:

```powershell
.\tests\Test-Defaults.ps1
.\Build.bat test
.\bin\PanelTests.exe --measure
```

The default test parses the installer without executing it. The panel test uses temporary pin data and non-activating off-screen windows. Omit `--measure` to skip the minute-long sample. The sample image in `bin\PanelSample.png` uses sample groups and local shell icons.

One 60-second off-screen run on two displays at 120 and 96 DPI used 0.017% CPU averaged across 12 logical processors, 76.0 MiB working set and 61.6 MiB private bytes. This includes the test harness. Visible rendering, interactive switching, keyboard shortcuts, Explorer restart, GPU load, anti-cheat compatibility and game frame times still need interactive testing.

Two optional live checks use a transparent test window on each configured display. Keep the desktop out of fullscreen mode during these checks.

- With Desktop Panel closed, run `bin\PanelTests.exe --appbar`. It temporarily reserves space, checks a maximized window on each monitor, then verifies the original work areas return after exit.
- With Desktop Panel running with matching configuration, use `bin\PanelTests.exe --check-running` to compare the real panel bounds, work areas and maximized test windows without registering a second panel.

Both checks passed with YASB and an auto-hidden bottom taskbar on 96 and 120 DPI displays. Before installer integration, still verify pinning, reordering, Explorer restart and fullscreen transitions in actual use.

### Interactive check (CL-007)

Use a separate copy of the module with an empty `state/` directory to avoid writing personal pins.
Only one copy can run per session. Leave an existing panel in place until the user is ready to
close it. Record the commit, display scales and results in [TASKS.md](../../TASKS.md).

1. Note the original work areas, top bar and native taskbar behavior. Launch the preview.
   Maximize a window on each display and check both edges against the panel and top bar.
2. Pin two running apps. Drag one over the other, check the order on both displays, then
   exit and reopen the preview. The order should survive. Unpin the test apps.
3. Switch a window from windowed to borderless fullscreen and back on each monitor.
   Only the covered panel should hide. The panel should return without a gap or double inset.
4. Exit from one panel. Confirm both panels close, the original work areas return, and the
   top bar and native taskbar still behave as before. Record any untested steps separately.

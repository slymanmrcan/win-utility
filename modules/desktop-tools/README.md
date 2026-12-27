# Desktop tools

**Araçları yönet** is a standard-user action in the Pruva EXE. It never invokes
setup, extracts panels or starts a tool while inspecting it. The editable ZIP
does not include this dialog. Only the requested action runs after confirmation.
Changing Windows settings through a linked page requires a separate choice there.

## Detection and actions

The list uses current-session process names for running status, plus default
paths and the Raycast [package family](https://learn.microsoft.com/windows/win32/api/appmodel/nf-appmodel-getpackagesbypackagefamily)
for closed applications. A custom installation may be missed. Running status
does not predict the next sign-in. Refresh after changing a setting elsewhere.

- **Sol panel** sends WM_CLOSE to one Desktop Panel window owned by a current
  session process under a versioned Pruva cache or the legacy installation below.
  Closing it releases the other panels through the normal shutdown handler.
  For a separate ZIP or source build, use **… → Exit panel** on the panel itself.
- **YASB** uses the [YASB CLI](https://github.com/amnweb/yasb/wiki/CLI) under
  Program Files. Stop and disable-autostart are independent. The latter requires
  the current user's Run value named YASB to match the default executable without
  arguments. To undo, enable autostart in YASB. Other registrations use Windows
  Startup settings. Pruva does not change the YASB profile.
- **Raycast** uses its tray menu and [Open at Login](https://manual.raycast.com/settings).
  Its scheduled task is left to the application.
- **Monitör Paneli** is a separate tray app. Pruva's bundled brightness flyout
  dismisses on loss of focus. **AutoHotkey** can host unrelated personal scripts.
  The dialog provides per-script exit instructions and opens Windows Startup.
- **Windhawk** supports the installed executable's documented `-exit` option.
  The application manages its own startup. Pruva does not stop its service.

Third-party removal opens [Installed apps](https://learn.microsoft.com/windows/apps/develop/launch/launch-settings-app).
The user selects the named application and confirms removal in Windows. Pruva
never runs registry uninstall strings, force-kills processes or changes WinRust.

## Independent panel and recovery

The legacy executable is `%LOCALAPPDATA%\Programs\Win11Kit\DesktopPanel\bin\DesktopPanel.exe`.
Disable moves only the current user's `Win11 Kit - Desktop Panel.lnk` from Startup
when the link target matches that path and its arguments are empty. Remove moves
only the DesktopPanel assembly after the session process and startup link are gone.
Blocked states include an unexpected target, existing backup or reparse point.
Pruva leaves the embedded panel, pins, configuration, old backups and brightness
tools in place.

Use **Yedekler** to open `%LOCALAPPDATA%\Pruva\Backups\DesktopPanel`.
To undo a move, restore the EXE first and optionally the link to the user's
Startup folder, removing the trailing `.bak` from each restored name. Preserve
any newer file in the target directory before restoring.

## Verification

[Tests](../../tests/Test-DesktopTools.ps1) exercise the packaged types with a
temporary profile, off-screen form, recorded commands and a simulated process
list. No installed application, user startup entry or real process is changed.
Live checks are tracked in [CX-016](../../TASKS.md).

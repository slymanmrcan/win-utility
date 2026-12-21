# Optional desktop layout

Click **Masaüstü düzeni** in Pruva or run `Masaustu.bat` from the extracted ZIP as a regular Windows 11 x64 user. Keep
the folder writable and together. The launcher requires YASB at its default
`%ProgramFiles%\YASB\yasb.exe` path. The installer can select Raycast and YASB
together or separately. The launcher also works with existing installations.

The release includes both panel executables. A source checkout builds them with
their own build scripts. The launcher refuses an elevated session and asks the
user to exit any running YASB or Desktop Panel in the same session. It never
stops processes, creates startup entries or installs packages.

## How it works

- The bar reads the included `yasb/config.yaml` and `yasb/styles.css`. Its process
  receives [YASB_CONFIG_HOME](https://github.com/amnweb/yasb/blob/v2.0.9/src/settings.py)
  so the existing user profile stays untouched. The YASB log stays in that folder.
- The bar reserves the top edge and hides on fullscreen. Its sun opens the
  [brightness panel](../monitor-panel/README.md). YASB 2.0.9
  [splits commands before starting a shell](https://github.com/amnweb/yasb/blob/v2.0.9/src/core/widgets/yasb/applications.py).
  A single variable reference expands to a quoted absolute executable path in
  that shell, including when the extracted directory has spaces.
- The [dock](../desktop-ui/README.md) uses its own settings and pin storage.
  The launcher passes `--raycast` only for the registered Raycast package family.
  The default search without that override is Windows. Keyboard mappings and
  the native taskbar remain unchanged.

Exit the dock via its ellipsis menu and YASB from the system tray. Launch YASB
normally to return to your existing configuration. If the bar fails, inspect
`yasb/yasb.log`. If the dock fails after the bar starts, exit the bar manually
before retrying. The panels never start the installer.

## Checks

`tests/Test-DesktopLayout.ps1` at the repository root checks package arguments
against a mock and constructs launch plans without starting any process.
Verify the tray exit, fullscreen transitions, Raycast and the sun button
interactively on a spare desktop before any automatic integration.

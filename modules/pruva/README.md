# Pruva for Windows 11 x64

Double-click `Pruva.exe` as a regular user. Windows PowerShell 5.1 and .NET
Framework 4.8 are required. No separate runtime, installer or adjacent files
are needed. The in-box compiler builds the EXE as part of
[`scripts/Build-Release.ps1`](../../docs/releases.md).

## Launch behavior

- **Kurulum ve bakım** requests elevation for a second instance of the same EXE.
  Cancelling UAC leaves the home window open. The elevated instance runs the
  embedded installer with the Windows PowerShell engine on an STA thread.
  It reads the script and both catalogs from its own archive. To customize
  catalogs, use the editable ZIP and `Baslat.bat`.
- **Masaüstü düzeni** starts the separate [desktop layout](../desktop-layout/README.md).
  It requires YASB. The launcher passes `-FromPruva` so errors appear in a
  dialog and no source build runs.
- **Sol panel** and **Ekran parlaklığı** open the bundled panels individually.
  These actions and the desktop layout refuse an elevated home window.
  Exiting the home window leaves the tools running until you close them.
- **Kısayollar** opens the [per-app shortcut manager](../shortcuts/README.md)
  as a regular user. It uses the optional AutoHotkey v2 installation. Applying
  a profile does not require panel files, YASB or elevation.
- **Araçları yönet** opens [desktop tools](../desktop-tools/README.md).
  Inspect running status, close supported tools, manage startup or continue
  removal in Windows. Independent panel backups stay under
  `%LOCALAPPDATA%\Pruva\Backups\DesktopPanel`. Preserve them before deleting Pruva data.

Panel actions materialize six files under
`%LOCALAPPDATA%\Pruva\<version>-<package ID>\`. Paths are fixed. Each launch
compares their contents to the embedded files. If a file changed, back it up
and move it out of that folder to let Pruva restore the original on the next
launch. Pins and YASB logs stay in that build's folder. Setup logs are under
`%LOCALAPPDATA%\Pruva\kayitlar`. Back up desired pins and logs before removing
the EXE and its data. Removing them does not undo previously selected installs
or system changes.

## Verification

The [EXE test](../../tests/Test-Pruva.ps1) checks version and icon, the embedded
archive, catalog and script bytes, sample WinForms views, simulated home actions,
command construction, cache reuse, pin preservation and changed files. It never
elevates, executes the installer or launches real panels. Keep the desktop
checks and live worker checks separate as described in [TASKS.md](../../TASKS.md).

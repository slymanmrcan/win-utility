# Per-application shortcuts

The **Kısayollar** dialog is part of the regular-user Pruva EXE. The ZIP's
installer can install AutoHotkey v2. It does not configure a keyboard profile.
The manager looks for `AutoHotkey\v2\AutoHotkey64.exe` under Program Files
and LocalAppData\Programs. No interpreter is bundled.

## Behavior

- Opening the dialog only reads the settings. New profiles have no selected
  applications or sign-in entry. Changes take effect on **Uygula**.
- The four mappings send Ctrl+C, Ctrl+V, Ctrl+X and Ctrl+A. Native Win shortcuts,
  including clipboard history, are displaced only in matching windows. There
  is no clipboard access, input history collection or background polling in the profile.
- **+ Uygulama ekle** keeps only the file name. All programs with the same
  executable name match. The Epic row covers the launcher and its migration
  process. The Explorer rule matches only CabinetWClass. The client rectangle
  must not cover an entire monitor. Do not select a game or an executable
  shared by unrelated programs. Windowed games inside a selected browser
  cannot be distinguished from its other tabs.
- Applying starts the embedded script from `%LOCALAPPDATA%\Pruva\Shortcuts`.
  The UTF-8 file `apps.txt` has the header `; Pruva shortcuts v1` followed by
  one executable name per line. The fixed script reads these as data.
  A changed script blocks launch. Move it out of the directory to restore
  the embedded copy on next apply. A launch exception restores the prior list.
- The optional startup action creates **Pruva - Kısayollar.lnk** in the
  current user's Startup folder, targeting AutoHotkey with the quoted path
  of `Pruva.ahk`. It uses [IShellLinkW](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nn-shobjidl_core-ishelllinkw)
  for Unicode paths. Clearing the option and applying removes only that matching
  link. The link can be disabled separately in Windows. Clearing the app
  list and applying replaces the running instance with one that exits.
  To uninstall, do this before removing the profile folder and the EXE.

## Custom profiles

An existing keyboard script is never imported or edited by Pruva. Avoid
enabling two scripts for the same combinations. For a custom AutoHotkey
profile that already handles these keys, the list can be managed independently
by using the header `; Pruva shortcuts v1 external` in a separate initial
`apps.txt` at the path above. Configure the custom script to read the names
as data on demand and manage startup itself. In this mode Apply writes only
the list, including an empty list to clear the selections. No script or link
is created. Disable any standalone Pruva profile before switching modes.

## Verification

[The EXE test](../../tests/Test-Shortcuts.ps1) uses a temporary Startup folder,
a simulated launch action and off-screen controls. It requires no AutoHotkey
installation. For an optional engine check copy `Pruva.ahk` to an isolated
folder, create `apps.txt` with the standard header, `EpicGamesLauncher.exe`
and `explorer.exe` on separate lines, then run AutoHotkey v2 with
`/Validate Pruva.ahk` and `Pruva.ahk --check` there. Both should exit with
code 0. Never run the fixture against an active user profile.

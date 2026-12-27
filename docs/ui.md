# Pruva UI

The [single-file launcher](../modules/pruva/README.md) has six keyboard-accessible
actions. Only setup opens the elevated installer. Both delivery formats use the same
WinForms view. The native host supplies its icon and catalogs in `$PruvaData`.

Codex maintains the installer screens and the standalone desktop panel. The two have
different jobs. A person preparing a PC needs to see what will change and how to recover.
A person using the PC every day needs quick access to windows without losing screen space
or interrupting a game.

## Desktop tools

CX-016 opens [Araçları yönet](../modules/desktop-tools/README.md) from the home
window. Selecting a row shows running status, sign-in options and removal scope.
Closing and disabling are separate decisions. Direct actions default to No and
recheck their target. After sending an exit request the view checks the session
again. External actions identify where to finish and offer manual refresh.
The portable panel has separate backup and recovery instructions. There is no
installer selection, worker event or elevation involved.

## Shortcuts

CX-014 opens [Kısayollar](../modules/shortcuts/README.md) directly from the home window.
The dialog shows four fixed mappings, an application checklist and an opt-in login
checkbox. Only Apply saves a selection. Closing it discards pending edits. The dialog
does not start setup or share the installer selection or worker state.

## Installer

Keep the Turkish selection, confirmation, progress and result screens in one responsive
WinForms window. Show the effect of an option next to its checkbox. Preserve the user's
choices across tabs. Use text and symbols alongside color so a warning or failure is
recognizable even without color. Keep the run log accessible when a step fails.

The graphite sidebar uses the desktop panel's blue focus color and active marker.
The installer draws its own WinForms controls and ships independently. Section counts
include filtered rows. App cards wrap with the window width. System options use a single
column to keep warnings readable. Both layouts use native checkboxes with the same
underlying records. Search matches names and notes in the current section and combines
with the selected-only filter. Changing sections clears both filters. Bulk actions affect
only matching rows in the active section, including those below the scroll position.

### Selection review

CX-013 separates **Bu sekmeyi incele** from **Tüm sekmeleri incele**. The first includes
only the active tab. Both count all checked rows in scope, including filtered results.
An empty scope disables its review button. The review names each choice and shows counts
before **Başlat** becomes available after the double-click interval. **Geri dön** or Esc
discards the snapshot and preserves the selections and filter. No scope persists between reviews.

### Checking the view without running the installer

From the repository root, run `powershell.exe -NoProfile -STA -File .\tests\Test-InstallerUI.ps1`.
The harness loads an explicit list of functions from the parsed script, supplies sample
device data and reads the real option definitions. It checks defaults, resets, navigation,
Ctrl+F, filtering, both review scopes, sample progress and all five restore point outcomes.
`tmp/InstallerReview.png` and `tmp/InstallerReviewAll.png` show both scopes. Inspect
`tmp/InstallerResult.png` for the compact result footer with a confirmed point.
The main views are in `tmp/Installer.png` and `tmp/InstallerSmall.png`.
`tmp/InstallerFilter.png` shows long names and `tmp/InstallerCompact.png` shows the narrow grid.
Add `-Show` for the interactive demo. Only the production entry point binds the real
worker, log file and restart actions. The preview does not test elevation or any system changes.

### Data exchanged with the worker

The main runspace builds the controls in the `PENCERE` section of
[`win11-kit.ps1`](../win11-kit.ps1). `New-UiSelection` snapshots the choices on review.
Excluded sections have empty arrays. The restore toggle remains editable in review.
`Start-Isler` receives the reviewed object on confirmation and sets only its log path.
`$IsciKodu` works in a separate runspace. `Update-Ilerleme` handles UI updates on the form timer.

| Direction | Values | Meaning for the UI |
|---|---|---|
| Definitions → form | `ad`, `not`, `secili`, optional `kategori` | Use the supplied names, notes, defaults and category. “Önerilenler” restores the supplied defaults for visible rows on that tab. |
| Form → worker | `$Secim.Kur`, `Kaldir` | Send the selected records. One installation row can expand into several winget IDs, so confirmation counts can differ from progress steps. |
| Form → worker | `$Secim.Hiz`, `Temiz` | Send the original `ad` strings. The worker matches them against `Get-Tanimlar`. Keep display formatting out of these values. |
| Form → worker | `$Secim.GeriYukleme`, `Log` | Pass the restore point request and log path. A request alone does not establish that a restore point exists. |
| Worker → form | `$Sync.GeriYuklemeNoktasi` | CL-012 reads the [worker outcome](system.md#outcomes) in `Show-UiResult`. Only `olusturuldu` offers `rstrui`. For `istenmedi` and `olusturulamadi`, explain why there is no point and refer to the log. For `vazgecildi`, mention that System Protection may now be enabled. A missing key means the result is unknown. |
| Worker → form | `$Sync.Adim`, `Toplam`, `Durum`, `Kuyruk` | Show progress and drain queued `Tur` / `Metin` messages. Types are `baslik`, `bilgi`, `tamam`, `uyari` and `hata`. |
| Both ways | `$Sync.Soru`, `Cevap` | Ask once while the answer is null. Send a Boolean back. False is a complete answer. |
| Worker → form | `$Sync.Bitti`, `Iptal`, `HataSayisi`, `YenidenBaslat` | After the worker exits, drain the queue and distinguish unexpected exit, cancellation, errors and success. Reboot requires separate confirmation. |

When changing an option, check its initial state, reset behavior, confirmation count and
worker selection together. Record changes to this table and the corresponding worker behavior
under the same task ID. See [the task board](../TASKS.md) for the system handoff.

## Desktop layout

CX-010 adds a shortcut above the unfiltered app list when there is one single-ID card
each for Raycast and YASB. **İkisini ekle** checks those two cards. **Sadece bu ikisi**
also unchecks the other app cards. Both preserve the other three tabs and the restore point
preference. The selected indicator follows the two checkboxes. The result shows desktop
guidance only if both app cards were included in the review. Counts and the worker use
the existing cards once each. See [package sources](system.md#run-order).

In the EXE, the preset points back to **Masaüstü düzeni** on the home window.
In the ZIP, after a completed run with both selected, even if an install failed, **Masaustu.bat
dosyasını göster** selects the launcher in Explorer. Cancellation, missing results and
missing files hide the button. The installer never runs the panel or its build. The
[separate launcher](../modules/desktop-layout/README.md) checks its prerequisites.
The UI test saves the selection and compact result in `tmp/InstallerLayout.png` and
`tmp/InstallerLayoutResult.png`.

## Desktop panel

Keep the left strip narrow and familiar to people who use a dock. Start and search stay at
the top, pins and running windows share the middle, and system shortcuts and exit stay at
the bottom. Use a graphite surface, the app's icon, a blue line for the active group and a
dot for other running groups. Keep the order stable when focus changes.

- Scale the width in logical pixels. Measure the top bar inset in physical pixels. A
  maximized window should meet the panel edge exactly once on each display.
- Hide on the display covered by a fullscreen app and return when it leaves fullscreen.
  Preserve the native taskbar, top bar, keyboard mappings and the user's pins.
- Prefer window events and brief feedback on interaction. Measure idle CPU and memory
  separately for the test harness and a visible panel. Verify games in actual use.

See the [panel guide](../modules/desktop-ui/README.md) for controls, limits and checks.
CL-007 covers interactive verification. CL-009 tracks the separate installer decision.

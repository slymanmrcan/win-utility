# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- The Pruva EXE now has an **Araçları yönet** screen for six desktop tools.
  It separates exit, sign-in and removal actions, backs up the independent
  Win11 Kit panel and opens Windows Settings for third-party removal.

## [1.4.0] - 2026-12-21

### Added

- The Pruva home window now offers per-application Win+C, Win+V, Win+X and Win+A
  mappings with AutoHotkey v2. Application selection and sign-in startup are opt-in.
  Clearing the list and applying stops the profile and removes its own login link.
- A linked personal profile can use the same application list while keeping its
  own startup entry and running a single AutoHotkey instance.

## [1.3.1] - 2026-12-21

### Fixed

- Installer tabs keep independent selections. The desktop preset affects only app cards.
  Filtered bulk actions preserve choices outside the results.
- The primary review includes only the current tab. Reviewing all tabs requires a
  separate action. Both paths list the exact choices before Start in the same window.

## [1.3.0] - 2026-12-21

### Added

- Pruva, formerly Win11 Kit, now ships as a single x64 Windows executable with a
  multi-resolution sail icon. Its home window offers setup, the desktop layout,
  the standalone dock and brightness controls. Only setup requests elevation.
- The editable ZIP remains available. Both downloads have SHA-256 files. The EXE
  uses embedded catalogs and keeps its run logs under `%LOCALAPPDATA%\Pruva`.

## [1.2.0] - 2026-12-21

### Added

- 22 optional app cards, including Raycast via the Microsoft Store source and YASB
  via the WinGet community catalog. The nine preselected app cards stay the same.
- A desktop preset can add both apps or select only those two. The standalone
  `Masaustu.bat` launcher pairs the left panel with an isolated YASB top bar, a
  brightness shortcut and Raycast search when available.
- Community conduct and reporting guidance, README badges and screenshots of the
  installer and both standalone panels. The Windows package includes the screenshots.
- Turkish GitHub forms for bugs, feature requests, questions and documentation
  corrections, with links from the README and labels for each report type.
- A project-specific pull request template, contribution guide and security reporting instructions.
- Mock tests for how the installer reports failed steps, run by the release script.

### Fixed

- The installer marks an option as failed when a registry value, service or scheduled task in
  it could not be changed, instead of reporting it as done. A warning names each failed step.
- Service lines in the run log show the state Windows reports after the change. Their undo
  command restores a delayed automatic start and starts a service that was running.
- The repair option checks the exit codes of `DISM /RestoreHealth` and `sfc /scannow`, and
  DISM's "restart required" code no longer counts as an error.
- The desktop panel filters out tools and non-activating windows that request a taskbar
  button, including the Raycast background helper.

## [1.1.0] - 2026-12-21

### Added

- MIT license and the first public Windows x64 release.
- [Windows build and release workflow](docs/releases.md) with isolated tests, both compiled
  panels, an allowlisted ZIP and a SHA-256 checksum.
- Standalone [Monitor Panel](modules/monitor-panel/README.md) with per-display brightness
  controls, automatic discovery, an optional shortcut to the VA24EHF controls and an
  example YASB sun button.
- The worker reports the restore point outcome in `$Sync.GeriYuklemeNoktasi` (`istenmedi`,
  `olusturuldu`, `olusturulamadi`, `vazgecildi`) for the UI to use.
- [System worker notes](docs/system.md): startup, option sources and defaults, run order, how
  results are reported, restore point outcomes, log and undo, with review findings for the
  restore point step.
- Mock tests for the restore point step (`tests/Test-RestorePoint.ps1`). They read the installer
  as data and change nothing on the machine. They describe the CX-003 behaviour.
- [UI goals and data flow](docs/ui.md), with responsibilities for the WinForms screens,
  desktop panel and system worker, plus a Turkish guide to the standalone panel.
- Shared multi-agent workflow: `AGENTS.md` (common rules), `CLAUDE.md` (Claude Code notes),
  `TASKS.md` (task board), this changelog, a root `.gitignore` and a `.gitattributes` that sets
  line endings without renormalizing existing files.
- Read-before-write for settings: registry, service, scheduled task, power plan and hibernation
  changes log the previous value (`old -> new`, or that it did not exist) and an undo command;
  values that already match are left alone.
- Run summary showing how many settings changed and how many were already set.
- Progress bar and colour-coded log (green = done, red = failed) in the main window, plus
  Restart and Open log buttons.
- Standalone WPF desktop panel preview in `modules/desktop-ui`, built with the in-box
  .NET Framework 4.8 compiler, with panel tests and a check of the installer defaults
  (`tests/Test-Defaults.ps1`).
- Win11 Kit installer: `Baslat.bat` launcher, WinForms selection window, winget app installs,
  built-in app removal, speed-up and cleanup options, "Win11 Kit öncesi" restore point and run
  logs in `kayitlar/`; app lists in `ayarlar/*.json`.

### Changed

- The run summary shows the `rstrui` undo hint only when a restore point was created, and says
  so when a run has none. The cancel message no longer claims that nothing changed.
- The WinForms installer now uses the desktop panel's graphite palette, a section sidebar,
  responsive app cards, live counts, search, a selected-only filter and a matching progress view. A standalone UI test can
  display a sample run without invoking the installer.
- Scheduled tasks are disabled with `Disable-ScheduledTask` instead of `schtasks`.
- Unchecked by default: background Store apps (can stop Phone Link notifications), Everything
  and WizTree.
- README explains the `~`, `+` and `=` log markers and how to undo a single setting.
- The installer's work runs in a background runspace so the window stays responsive; console
  output was replaced by the in-window log and the console is hidden after elevation. The first packaged version is 1.1.0.
- The launcher prints a message while the installer opens; README usage steps updated.
- Unchecked by default: removal of the Xbox app, Xbox Game Bar, new Outlook and Mail, and Phone
  Link; the "reduce visual effects" and Game Mode / Game DVR options.

### Fixed

- The installer result footer shows recovery instructions only for a confirmed restore
  point. Cancelling now explains that System Protection may have been enabled.
- The restore point step puts `SystemRestorePointCreationFrequency` back with its original data
  and type (or deletes it only if it did not exist), no longer counts it as a changed setting,
  and reports `[OK]` only when Windows lists a new restore point.
- Desktop Panel now reserves its width on each monitor so maximized windows stay clear of the panel. The supplied configuration enables `ReserveSpace`. Exit releases the space. Set it to `false` to use the previous overlay mode.

### Removed

- Local logs, pin data and reference machine notes are excluded from release packages.

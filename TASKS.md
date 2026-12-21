# TASKS.md

Shared task board. Rules for using it are in `AGENTS.md`.

- **The ID prefix shows who created the entry**, not who does the work: `CL-` Claude, `CX-` Codex,
  `U-` user. Two branches then never pick the same ID. The assignee goes in the Agent column.
- Move a row between sections as its status changes. Keep edits to your own rows.
- This file reaches the other agent only after a merge to `main`; check their remote branches too.

## Backlog

| ID | Description | Agent | Branch | Affected Modules | Status |
|---|---|---|---|---|---|
| CL-011 | Windows PowerShell 5.1 checks including CX-003 passed. Restore point mocks 14/14, six defaults and installer UI tests passed. The [real-run checks](docs/system.md#pending-windows-checks) remain pending explicit approval. | Codex | `codex/restore-result-ui` | installer | Live checks pending |
| CL-014 | Windows checks for CL-013. CI run 50706651286 on 651e8f5 passed `scripts\Build-Release.ps1` with Windows PowerShell 5.1: failure reporting mocks 23/23, restore point mocks 14/14, defaults, installer UI tests and both builds. The [real-run checks](docs/system.md#pending-windows-checks) for delayed services, SFC and DISM codes remain pending explicit approval. | Codex | — | installer | Live checks pending |
| CL-007 | Interactive desktop panel check before any integration: both displays with the real YASB and native taskbar, pin and reorder two apps, windowed and borderless fullscreen transitions, then exit and confirm the original desktop is intact. Listed in `modules/desktop-ui/README.md`. | Codex | — | desktop-ui | Backlog |
| CL-009 | Decide whether and how the installer integrates the desktop panel. Depends on CL-007. Auto-start or startup entries need the user's explicit approval. | Unassigned (user decision) | — | installer, desktop-ui | Backlog |
| CL-010 | Review the `my-config.txt` handover note with the user: separate general principles from settings specific to that laptop, and decide which parts (Mac-style shortcuts, search tool choice, taskbar theme) belong in this repo. Read-before-write logging and several opt-out defaults already follow it (CL-002, CL-004). | Unassigned (user decision) | — | installer, project structure | Backlog |

## In Progress

| ID | Description | Agent | Branch | Affected Modules | Status |
|---|---|---|---|---|---|
| — | No task in progress. | — | — | — | — |

## Ready for Review

| ID | Description | Agent | Branch | Affected Modules | Status |
|---|---|---|---|---|---|
| — | No task awaiting review. | — | — | — | — |

## Completed

Entries before CL-005 describe development before the first public release. Where the history does not show which
agent did the work, the Agent column says "Unrecorded".

| ID | Description | Agent | Branch | Affected Modules | Status |
|---|---|---|---|---|---|
| CX-012 | [Pruva v1.3.0](CHANGELOG.md#130---2026-12-21) ships a [single EXE](modules/pruva/README.md) with a sail icon and four home actions. Only setup requests elevation. The [host](docs/system.md#startup) supplies embedded catalogs and icon in `$PruvaData`. The [UI](docs/ui.md) directs EXE users back to the home window. No worker contract or default changes. On 69ee6c3, standalone startup, 48 embedded cards, ZIP, UI, mock and panel checks passed, along with [Windows CI](https://github.com/slymanmrcan/win-utility/actions/runs/50812447692). Real UAC, installs, desktop launch and brightness changes remain unverified. | Codex | `codex/pruva-exe` | launcher, installer, desktop layout, release | Completed |
| CX-011 | Prepare [Win11 Kit v1.2.0](CHANGELOG.md#120---2026-12-21) from cabf20f. Align installer and preview versions, sample screenshot, download instructions and [release checks](docs/releases.md). No changes to system operations or defaults. Live checks remain under CX-010, CL-011 and CL-014. | Codex | `codex/release-1-2-0` | build, distribution | Completed |
| CX-010 | 22 optional cards. [UI preset](docs/ui.md#desktop-layout) checks Raycast and YASB together and reveals the [manual launcher](modules/desktop-layout/README.md). [Worker](docs/system.md#run-order) routes Raycast to msstore, with no JSON, default, `$Secim` or `$Sync` schema change. All 57 IDs resolved. Windows PowerShell 5.1 release tests, YAML validation, both builds and 20-file package checks passed on a04ba0e. [Windows CI](https://github.com/slymanmrcan/win-utility/actions/runs/50806905983) passed. Live installs, dock search, brightness click, AppBar alignment and exit with this profile remain unverified. CL-007 and CL-009 remain open for direct integration. No auto-start. | Codex | `codex/desktop-preset` | installer, ayarlar, desktop layout, desktop-ui, build | Completed |
| CL-013 | Fixed KI-007 in the worker. A `Set-Reg`, service or scheduled task failure now shows a `[!]` line and marks its option `[HATA]`, once per option. The service log shows the state Windows reports, and the undo command restores a delayed start and restarts a running service. DISM `/RestoreHealth` and SFC exit codes are checked, and DISM 3010 sets `YenidenBaslat`. No `$Sync` field, option, default or JSON field changed. Added [`tests/Test-FailureReporting.ps1`](tests/Test-FailureReporting.ps1) (23 mock scenarios) to the release script. Nothing was tested on macOS. The mocks passed in CI before the merge; live checks in CL-014. | Claude | `claude/failure-reporting` (merged, deleted) | installer worker, tests | Completed |
| CX-009 | [Dock window filter](modules/desktop-ui/README.md#controls) excludes tool and non-activating windows even with `WS_EX_APPWINDOW`. Both builds and off-screen tests passed on 3727801. Backed up and updated the installed panel with user approval. Verified the Raycast helper disappeared, minimized windows stayed listed, hidden windows stayed hidden and both displays passed `--check-running` at 96 and 120 DPI. Interactive switching remains in CL-007. | Codex | `codex/dock-window-filter` | desktop-ui | Completed |
| CX-008 | Community code of conduct, README navigation, live badges and three sample screenshots included in the Windows package. See [the screenshot guide](docs/releases.md#readme-screenshots). Repository description, topics and private vulnerability reporting are separate administrator settings. | Codex | `codex/community-profile` | community, docs, build | Completed |
| CX-007 | Four Turkish GitHub forms, chooser, pull request template and contribution and security guides merged in 79a1a7d. Verified the GitHub previews of all 15 fields, both chooser links and the community checklist. No issue submitted. | Codex | `codex/community-templates` | community, docs | Completed |
| CX-006 | First public release v1.1.0. MIT license, Windows CI, isolated tests, version checks, ZIP and checksum. Reviewed tracked files and metadata, excluded local state and the handover note from downloads. See [the release guide](docs/releases.md). No live installer run. | Codex | `codex/public-release` | build, distribution | Completed |
| CL-012 | The result footer reads `$Sync.GeriYuklemeNoktasi` and shows recovery instructions only for a confirmed point. See [the UI data table](docs/ui.md). Tests cover all four outcomes, a missing key, restart visibility and compact layout. No worker change. | Codex | `codex/restore-result-ui` | installer UI | Completed |
| CX-005 | Standalone [Monitor Panel](modules/monitor-panel/README.md). Builds, simulated writes, live detection and authorized one-step changes passed on the VA24EHF and built-in display. Both levels were restored and verified. The local YASB target was launched directly and both AppBar alignment checks passed. Physical hot-plug, clicking the sun and the advanced shortcut remain interactive checks. | Codex | `codex/monitor-panel` | monitor-panel | Completed |
| CX-003 | Fixed `New-GeriYuklemeNoktasi` (KI-006, findings in [the restore point notes](docs/system.md#review-findings-ki-006-cx-003)). `SystemRestorePointCreationFrequency` gets its original data and kind back, or is deleted only if it was absent; it bypasses `Set-Reg`, so the summary no longer counts it. A point counts as created only without a `Checkpoint-Computer` warning and with a new `SequenceNumber`. The worker sets `$Sync.GeriYuklemeNoktasi` (`istenmedi`, `olusturuldu`, `olusturulamadi`, `vazgecildi`); `Start-Isler` and the form are unchanged, as the user decided. The summary shows the `rstrui` hint only for `olusturuldu`; the cancel text no longer claims nothing changed. Checked on macOS before the merge: BOM and CRLF intact, the 14 mock scenarios traced by hand, not run. Windows checks moved to CL-011, the form follow-up to CL-012. | Claude | `claude/system-docs` (merged, deleted) | installer worker | Completed |
| CX-002 | Wrote [the system worker notes](docs/system.md): startup, option sources and defaults, run order, how results are reported, restore point outcomes, log and undo. No option, default or JSON field changed. Windows checks in CL-011. Pending Windows checks are listed at the end of the notes. | Claude | `claude/system-docs` (merged, deleted) | installer, ayarlar | Completed |
| CX-004 | Graphite WinForms installer with responsive cards, selection filter, sidebar counts and progress. Windows PowerShell 5.1 defaults and UI tests passed. The CX-003 mock suite initially reported 14 failures on two revisions, including a success message without a new restore point. Worker and defaults unchanged. Live elevation, installation, restore and restart untested. | Codex | `codex/installer-ui` | installer UI | Completed |
| CX-001 | Documented [UI goals and worker data](docs/ui.md), assigned UI and system ownership in AGENTS.md and added panel usage to the Turkish guide. System follow-up in CX-002 and CX-003. | Codex | `codex/ui-handoff` | UI, project structure | Completed |
| CL-008 | Optional per-monitor AppBar reservation. Verified release on exit during development. Rechecked defaults, both builds, off-screen tests and running panel alignment with YASB at 96 and 120 DPI. Interactive checks remain in CL-007. | Codex | `codex/panel-appbar` | desktop-ui | Completed |
| CL-006 | Windows PowerShell 5.1 defaults, production and test builds, and off-screen panel tests passed on the original workflow baseline. | Codex | `codex/panel-appbar` | installer, desktop-ui | Completed |
| CL-005 | Shared multi-agent workflow: `AGENTS.md`, `CLAUDE.md`, `TASKS.md`, `CHANGELOG.md`, `.gitignore`, `.gitattributes`. Merged into `main` with the user's approval. | Claude | `claude/project-workflow` | project structure | Completed |
| CL-004 | Read-before-write for settings: registry, services, scheduled tasks (`Disable-ScheduledTask`), power plan and hibernation log `old -> new` with undo commands; run summary counts changed vs. already-set values; background Store apps, Everything and WizTree unchecked by default; README explains the log markers. | Claude | `main` | installer, ayarlar, README | Completed |
| CL-003 | Win11 Kit 1.1: work runs in a background runspace with a progress bar and colour-coded log in the same window, Restart and Open log buttons, hidden console after elevation. | Unrecorded | `main` | installer, README | Completed |
| CL-002 | Standalone WPF desktop panel preview in `modules/desktop-ui` with build script and tests; installer opt-outs: Xbox app, Game Bar, Outlook/Mail and Phone Link removals and the visual effects and Game Mode options unchecked. | Codex | Unrecorded | desktop-ui, installer, ayarlar | Completed |
| CL-001 | Initial Win11 Kit 1.0: WinForms selection window, winget install list, built-in app removal, speed-up and cleanup options, restore point, run logs. | Unrecorded | `main` | installer, ayarlar, README | Completed |

## Known Issues

| ID | Description | Affected Modules | Status |
|---|---|---|---|
| KI-001 | Maximized windows respect the panel when ReserveSpace is enabled. Freely positioned windows can still overlap it. | desktop-ui | Fixed in CL-008 |
| KI-002 | Protected or shared-host windows may show limited icons, grouping or activation in the panel. | desktop-ui | Open |
| KI-003 | Not yet tested interactively: visible rendering, switching, keyboard shortcuts, Explorer restart, GPU load, anti-cheat compatibility, game frame times. | desktop-ui | Open (see CL-007) |
| KI-004 | Claude works on macOS and cannot run Windows PowerShell 5.1 or build desktop-ui; Windows-only checks depend on Codex or the user. | all | Accepted |
| KI-005 | `Baslat.bat` and `win11-kit.ps1` are stored with CRLF in Git, all other text files with LF. `.gitattributes` leaves this as it is on purpose: renormalizing would rewrite both files and needs its own task and the user's approval. | installer | Accepted |
| KI-006 | Static review of the earlier installer found that restore point cleanup unconditionally removes `SystemRestorePointCreationFrequency`, even if it existed before the run. The final log also suggests recovery when the user skips the point or continues after failure. No live installer run. | installer | Fixed in CX-003; Windows checks in CL-011 |
| KI-007 | Some failures are not counted or shown: a `Set-Reg` write failure only warns and the option still shows `[OK]`; `Disable-Servis` silences errors and logs the change anyway; the exit codes of `DISM /RestoreHealth` and `sfc` are not checked; a service undo restores plain automatic start instead of a delayed one. Found by static review for CX-002; see [how results are reported](docs/system.md#how-results-are-reported). | installer | Fixed in CL-013; live checks in CL-014 |

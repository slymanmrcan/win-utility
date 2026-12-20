# AGENTS.md

Shared working rules for every AI agent in this repository (OpenAI Codex, Claude Code and others).
Agent-specific notes live in their own files (for example `CLAUDE.md`) and must not repeat or
contradict these rules. Change a shared rule here, in one place.

## Team and machines

| Agent | Machine | Branch prefix | Default areas |
|---|---|---|---|
| Claude Code | Mac mini M4 (macOS) | `claude/` | system operations, installer worker, optimization, project structure |
| OpenAI Codex | Windows 11 | `codex/` | installer UI, desktop panel, window management, UI performance and Windows checks |

### UI and system handoff

- Codex owns the WinForms screens and interactions in the `PENCERE` section of
  `win11-kit.ps1`, plus `modules/desktop-ui/`. See [UI goals and data flow](docs/ui.md).
- Claude owns the launcher, elevation, detection, option definitions and defaults,
  `ayarlar/`, `$Ortak`, `$IsciKodu`, system changes, logging and undo. Claude documents
  those operations and their failure cases in `docs/system.md` (tracked in `TASKS.md`).
- For work that crosses the boundary, record the related task ID, fields or events that
  change, expected UI behavior and pending Windows checks in `TASKS.md`. Link the matching
  technical notes. The receiving agent records the tested commit and results there.
- Check remote branches for work on the same file. Coordinate overlapping edits through
  the user, especially changes to `Start-Isler`, `$Secim`, `$Sync` or the shared option names.

Talk to the user in Turkish. Write code, code comments, commit messages and technical
documentation in English.

## Project

**Win11 Kit** is a one-click setup, cleanup and speed-up tool for low-end Windows 11 PCs.
The user ticks options in a window and presses Start; the tool does the rest and logs every change.

| Path | Role |
|---|---|
| `Baslat.bat` | Launcher. Runs `win11-kit.ps1` with `powershell.exe -NoProfile -ExecutionPolicy Bypass`. |
| `win11-kit.ps1` | The installer: a single Windows PowerShell 5.1 script. Self-elevates, shows a WinForms window in the main runspace and runs the work in a background runspace (`$IsciKodu`); both sides talk through the `$Sync` hashtable. Version is in `$Surum`. |
| `ayarlar/uygulamalar.json` | Apps to install with winget: `kategori`, `ad`, `winget[]`, `secili`, `not`. |
| `ayarlar/kaldirilacaklar.json` | Built-in apps to remove: `ad`, `paketler[]`, optional `winget_kaldir[]`, `secili`, `not`. |
| `modules/desktop-ui/` | Standalone WPF desktop panel preview. Self-contained; see its `README.md`. |
| `modules/monitor-panel/` | Standalone brightness control. Default tests use simulated hardware writes. |
| `scripts/Build-Release.ps1` | Windows tests and packaging. See [release checks](docs/releases.md). |
| `tests/` | Installer tests. They load parts of `win11-kit.ps1` as data and never run the installer or change Windows settings. |
| `README.md` | End-user guide, in Turkish. |
| `my-config.txt` | Handover note from one specific laptop. Reference only: its device-specific decisions are not defaults, and it grants no permission to change any machine. |
| `kayitlar/` | Run logs written by the installer at runtime. Not tracked. |

Installer behaviour that must be kept:

- A restore point named "Win11 Kit öncesi" is created before any change.
- Every setting change goes through the read-before-write helpers (`Set-Reg`, `Disable-Servis`,
  `Disable-Gorev`, power plan and hibernation code): read the current value, skip it if it already
  matches, otherwise write it and log `old -> new` (or that it did not exist) plus an undo command.
- Options that are risky, conflict with the user's tools, or depend on the device default to
  unchecked (`secili = $false` / `"secili": false`).
- Deliberately untouched: Windows Defender, Windows Update, Edge (only its background running is
  disabled), Microsoft Store, App Installer (winget), Calculator, Photos, Notepad, Paint and the
  Snipping Tool. Do not add options that disable or remove these without the user's request.

## Technology and dependency constraints

- **Installer:** Windows PowerShell 5.1 and WinForms only. No PowerShell 7-only syntax (`??`, `?.`,
  ternary `? :`, `&&`/`||` pipeline chains, `ForEach-Object -Parallel`), no PSGallery modules.
- **desktop-ui:** C# compiled by the in-box .NET Framework 4.8 `csc.exe` through `Build.bat`.
  That compiler supports C# 5 only. No .NET SDK, NuGet packages, project files or external DLLs.
- No new dependencies, frameworks, package managers, CI/CD pipelines, `develop`/`staging` branches
  or required pull-request process unless the user asks for them.
- Keep the repo usable by copying the folder to a Windows PC and double-clicking a `.bat` file.

### Encoding and line endings

`.gitattributes` handles line endings; never renormalize the whole repository.

| Files | Rule |
|---|---|
| `*.ps1` | Keep the existing encoding. `win11-kit.ps1` is UTF-8 **with BOM** and CRLF: PowerShell 5.1 reads BOM-less files as the ANSI code page and breaks Turkish characters. New `.ps1` files: ASCII only, or UTF-8 with BOM. |
| `*.bat`, `*.cmd` | CRLF, ASCII text only (`cmd.exe` mangles UTF-8). |
| `*.cs`, `*.json`, `*.md`, `*.xaml`, `*.manifest` | UTF-8 without BOM, LF. |

After editing a `.ps1` or `.bat` file, check that the BOM and line endings did not change:
`git diff` shows line 1 changed if the BOM was lost, and every line changed if the line endings were.

## Module boundaries

- **Installer** (`Baslat.bat`, `win11-kit.ps1`, `ayarlar/`) must not call, build or depend on
  `modules/desktop-ui` until an integration task in `TASKS.md` says so.
- **desktop-ui** never invokes the installer and never changes Explorer, the taskbar, keyboard
  profiles, startup entries or other system settings. Its runtime files stay in its own `bin/`
  and `state/` folders.
- **Cross-module contract:** `modules/desktop-ui/tests/Test-Defaults.ps1` parses the installer as
  data and expects these defaults to stay unchecked:
  - removals: `Microsoft.GamingApp`, `Microsoft.XboxGamingOverlay`, `Microsoft.YourPhone`,
    `Microsoft.OutlookForWindows`;
  - settings containing `MenuShowDelay` and `AutoGameModeEnabled` (each in exactly one option).

  Changing those defaults or renaming those keys needs the test updated in the same change, and
  the owning agent told through the user.
- New features go in their own module folder under `modules/` when they are separable.

## Windows safety

Do not do any of the following unless the user explicitly asks for it in the current task:

- Run `Baslat.bat` or `win11-kit.ps1`, or any real install, uninstall, cleanup or repair.
- Change registry values, services, scheduled tasks, power plans, restore points, Appx packages
  or any other Windows setting on the user's machine.
- Add system services, scheduled tasks, startup entries or auto-start behaviour, in the tool or
  on the machine.

Safe without asking: reading files, parsing scripts without running them
(`[System.Management.Automation.Language.Parser]::ParseFile`), validating JSON, building
desktop-ui and running its tests (they use temporary pin data and off-screen windows).

## Git workflow

Light GitHub Flow. `main` must always work. Never develop directly on `main`.

Before starting any task:

1. Read `AGENTS.md`, `TASKS.md` and the docs of the module you will touch.
2. `git status` — do not overwrite or discard uncommitted changes you did not make.
3. `git fetch --prune origin`
4. `git branch -a -vv` — check local and remote branches.
5. `git log --oneline --graph --all -20` — review recent commits, including the other agent's.
6. Check whether another branch is already changing the same files
   (`git diff --stat origin/main...origin/<branch>`).
7. New task with a clean working tree: `git switch -c <prefix>/<short-topic> origin/main`.
8. Continuing a task: switch to its existing branch and fast-forward it if the remote moved.

Branch names: agent prefix plus a short descriptive topic, one branch per independent task —
for example `claude/installer`, `claude/optimization`, `codex/desktop-ui`, `codex/window-management`.

### Working alongside the other agent

- Never commit to, rebase or rewrite the other agent's branch. Build on it only when the user asks.
- Read the current version of a shared file before editing it; keep edits small and in the
  relevant section to reduce merge conflicts.
- Do not rewrite or reformat work that already exists just to match your style.
- `TASKS.md` lives on each branch: your updates reach the other agent only after a merge to
  `main`. Check the other agent's remote branches for their latest status.

### Allowed without asking

Check status, fetch, fast-forward pull (`git pull --ff-only`), create your own feature branch,
edit files in the task's scope, build and test, commit your own work, push your own branch,
delete your own branch once it is merged into `main`.

### Needs the user's explicit approval

- Merging or pushing to `main`
- Force push, `git reset --hard`, or any history rewrite
- Deleting another agent's branch
- Changing the user's Windows settings, running real install/uninstall operations, or adding
  services or startup apps (see Windows safety)

### Finishing a task

1. Review the diff (`git diff origin/main...HEAD`) and remove unrelated changes.
2. Run the checks below that apply; say which ones could not run on your machine.
3. Update `TASKS.md`, add an `Unreleased` entry to `CHANGELOG.md` for notable changes, and update
   `README.md` when user-visible behaviour changes.
4. Stage only the task's files (`git add <paths>`; never a blind `git add -A`).
5. Commit with a simple Conventional Commits message in English:
   `feat:`, `fix:`, `docs:`, `refactor:`, `perf:`, `test:`, `chore:`.
6. `git push -u origin <branch>` and confirm the remote matches
   (`git ls-remote origin <branch>` equals `git rev-parse HEAD`).
7. Tell the user the branch name and commit hash. Ask before anything is merged into `main`.
8. Once the user approves, merge into `main`, push it and confirm the remote matches. Then delete
   the branch right away without asking again: `git branch -d <branch>` and
   `git push origin --delete <branch>`. Confirm with `git ls-remote --heads origin`.

## Testing and verification

| Change | Check |
|---|---|
| `win11-kit.ps1`, `ayarlar/*.json` | On Windows: `powershell -NoProfile -File modules\desktop-ui\tests\Test-Defaults.ps1` — parses the installer without running it and checks the contract defaults. Check that the BOM and CRLF are intact. |
| `ayarlar/*.json` | Valid JSON with the existing fields (`jq . <file>` or `python3 -m json.tool <file>`). New winget IDs exist (`winget show --id <Id>` on Windows). |
| `modules/desktop-ui` | From the module folder on Windows: `.\Build.bat`, `.\Build.bat test`, `.\bin\PanelTests.exe`. Add `--measure` only for performance work (takes a minute). |
| `.bat`, `.gitattributes` | `git ls-files --eol <paths>` shows the expected line endings; `git status` lists no unexpected files. |

Behaviour that cannot be checked without changing the machine (real installs, registry writes,
interactive panel use) is reported as unverified and recorded in `TASKS.md`.

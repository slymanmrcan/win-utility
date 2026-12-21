# Win11 Kit system worker

Claude maintains the launcher, elevation, detection, option definitions and defaults,
`ayarlar/`, `$Ortak`, `$IsciKodu`, system changes, logging and undo. This note describes how
those parts work today and how they fail. It complements [the UI notes](ui.md), which cover the
screens and the values the form exchanges with the worker.

The review covered [`win11-kit.ps1`](../win11-kit.ps1) without running it, including a second
pass on the restore point step after the CX-003 fix. Items marked *unverified* are listed
under [Pending Windows checks](#pending-windows-checks).

## Startup

CX-012 adds a [Pruva.exe host](../modules/pruva/README.md). Its setup child receives
the script, icon and catalogs from embedded resources. It skips the console and
recursive unblocking steps and puts logs in `%LOCALAPPDATA%\Pruva\kayitlar`.
The worker keeps the existing restore point and power plan names for compatibility.
The table below describes the editable ZIP.

| Step | Where | What happens | Failure |
|---|---|---|---|
| Launch | `Baslat.bat` | Checks that `win11-kit.ps1` is next to it, then runs `powershell.exe -NoProfile -ExecutionPolicy Bypass -File`. | Script missing (zip not extracted): prints a hint, exits with code 1. |
| Elevate | top of the script | Without administrator rights it starts itself again with `-Verb RunAs` and a hidden window; the first copy exits. | UAC refused: message box, exit. Nothing has changed. |
| Prepare | top of the script | Hides the console and runs `Unblock-File` on every file under the folder. | Errors are ignored; the console stays visible if it cannot be hidden. |
| Detect | `Get-SistemBilgisi` | Reads CPU, RAM, Windows edition and version, laptop (a `Win32_Battery` instance exists), system disk type and free space. | Each value falls back on its own (`?`, `bilinmiyor`, `0`). |
| Load options | `Get-Tanimlar`, `Read-Json` | Builds the speed-up and cleanup options for this device and reads both JSON lists. | Missing or invalid JSON: an error box names the file and the program exits before the window opens. |

Detection drives three defaults. A desktop with a UPS that reports a battery counts as a laptop
*(unverified)*. A disk type other than `HDD` or `SSD` becomes `bilinmiyor` and counts as not HDD.

## Options and defaults

| Tab | Source | Fields | Default |
|---|---|---|---|
| Uygulama kur | `ayarlar/uygulamalar.json` | `kategori`, `ad`, `winget[]`, `secili`, `not` | `secili` from the file, 9 of 48 checked. |
| Gereksizleri kaldır | `ayarlar/kaldirilacaklar.json` | `ad`, `paketler[]` (Appx name patterns, `*` allowed), optional `winget_kaldir[]`, `secili`, `not` | `secili` from the file: 15 of 24 checked. |
| Hızlandırma | `Get-Tanimlar` in `$Ortak` | `ad`, `secili`, `not`, `islem` (script block) | In code, below. |
| Temizlik ve bakım | `Get-Tanimlar` in `$Ortak` | as above | In code, below. |
| Restore point | `$chkGeri` in the window | — | Checked. |

`winget_kaldir` is used only by the OneDrive entry. Options that are risky, conflict with the
user's tools or depend on the device stay unchecked (see `AGENTS.md`).
`modules/desktop-ui/tests/Test-Defaults.ps1` enforces part of this: the Xbox app, Game Bar,
Phone Link and Outlook removals, and the options containing `MenuShowDelay` and
`AutoGameModeEnabled`, must stay unchecked.

### Speed-up options

The worker runs selected options in this order.

| Option (`ad`) | Default | Changes |
|---|---|---|
| Güç planını Yüksek Performans yap | desktop on, laptop off | Copies Ultimate Performance (or High Performance) once as "Win11 Kit Performans" and activates it; later runs reuse it. |
| Görsel efektleri azalt | off | 8 HKCU values, including `MenuShowDelay`, `UserPreferencesMask` and transparency. |
| Oyun Modu açık, arka plan oyun kaydı (Game DVR) kapalı | off | 4 HKCU values, HKLM policy `AllowGameDVR`. |
| Mağaza uygulamalarının arka planda çalışmasını kapat | off | 2 HKCU values. |
| Edge'in arka planda çalışmasını kapat | on | HKLM Edge policies `StartupBoostEnabled`, `BackgroundModeEnabled`. |
| Telemetri / veri toplamayı kapat | on | 3 HKLM values, 1 HKCU value, services `DiagTrack` and `dmwappushservice`, 6 scheduled tasks. |
| Reklamları, önerileri ve kendiliğinden uygulama yüklemeyi kapat | on | 14 `ContentDeliveryManager` values, HKLM `CloudContent` policy, 5 more HKCU values. |
| Başlat aramasında Bing / web sonuçlarını kapat | on | 3 HKCU values. |
| Widget'ları (haber paneli) kapat | on | HKLM policy `AllowNewsAndInterests`. |
| Copilot ve Recall'u kapat | on | HKCU and HKLM Copilot policies, `DisableAIDataAnalysis`, the taskbar button. |
| Güncellemeleri başka PC'lere internetten dağıtmayı kapat | on | HKLM policy `DODownloadMode` = 0. |
| Hazırda bekletmeyi kapat | desktop on, laptop off | `powercfg /hibernate off` (also turns off Fast Startup). |
| SysMain servisini kapat | on only for HDD | Service `SysMain`. |
| Windows Arama dizinlemesini kapat | off | Service `WSearch`. |
| Fare hızlandırmasını kapat | off | 3 HKCU mouse values. |
| Dosya uzantılarını göster, Gezgin "Bu Bilgisayar"da açılsın | on | 2 HKCU values. |
| Eski (Win10 tarzı) sağ tık menüsü | off | Creates the HKCU `{86ca1aa0-…}\InprocServer32` key with an empty default value. |
| Görev çubuğunu sadeleştir | off | 2 HKCU values. |

### Cleanup and maintenance options

| Option (`ad`) | Default | Changes |
|---|---|---|
| Kurulu tüm programları güncelle (winget) | off | `winget upgrade --all --silent`. |
| Geçici dosyaları sil | on | Empties `%TEMP%`, `%SystemRoot%\Temp` and `%LOCALAPPDATA%\CrashDumps`; locked files stay. |
| Windows Update önbelleğini temizle | on | Stops `wuauserv` and `bits`, empties `SoftwareDistribution\Download`, starts both again, clears the Delivery Optimization cache. |
| Geri Dönüşüm Kutusunu boşalt | off | Empties the Recycle Bin. |
| Windows bileşen deposunu küçült (DISM) | off | `DISM /StartComponentCleanup`. |
| Bozuk sistem dosyalarını onar (DISM + SFC) | off | `DISM /RestoreHealth`, then `sfc /scannow`, also when DISM failed. |
| Bitince Görev Yöneticisi'nde "Başlangıç" sekmesini aç | on | Opens Task Manager on the Startup tab. |

## Run order

`Start-Isler` (UI) takes the [reviewed selection](ui.md#selection-review), sets the log path
and starts `$IsciKodu` in its own runspace. Omitted tabs arrive as empty arrays. The worker then:

1. Loads `$Ortak` and builds the selected lists in definition order, not click order. Sets
   `$Sync.Toplam` to restore point (0 or 1) + removals + speed-ups + winget IDs + cleanup items.
2. Writes the header: date and hardware to the window and log, computer name and marker legend
   to the log only.
3. **Restore point**, if requested; otherwise `$Sync.GeriYuklemeNoktasi` = `istenmedi`. A `$false`
   result sets `$Sync.Iptal` and ends the run before any other change. See
   [Restore point](#restore-point).
4. **Removals** (`Invoke-Kaldirma`). Reads installed packages for all users and provisioned
   packages once. For each option it removes matching packages for all users (falling back to
   the current user), removes the provisioned copies so new accounts do not get them, and runs
   `winget uninstall` for `winget_kaldir` IDs. The Game Bar option also redirects the
   `ms-gamebar`, `ms-gamebarservices` and `ms-gamingoverlay` protocols to `systray.exe`, which
   stops the "you need an app to open this link" prompt when a game starts.
5. **Speed-up settings** (`Invoke-Ayarlar`).
6. **App installs** (`Invoke-Kurulum`) calls `winget install --id <id> --exact --silent`
   with the agreement flags. Raycast (`9PFXXSHC64H3`) uses `--source msstore`.
   All other IDs, including YASB (`AmN.yasb`), keep `--source winget`. A Store error
   counts once, shows a product link and leaves the remaining queue intact. CX-010
   preserves the existing JSON fields, defaults, selection and progress contracts.
   [Desktop layout](ui.md#desktop-layout) uses ordinary cards and a separate launcher.
7. **Cleanup and maintenance** (`Invoke-Ayarlar`), then the free space gained, if any.
8. **Summary**: failed steps, reboot need, changed and already-set counts. The `rstrui` undo hint
   only if a restore point was created; otherwise a line saying this run has none.
9. `finally`: copies `HataSayisi` and `YenidenBaslat` to `$Sync`, fills the progress bar and sets
   `Bitti`. If the worker failed before `$Durum` existed, `HataSayisi` is 1.

### How results are reported

| Situation | Window and log | Counted in `HataSayisi` |
|---|---|---|
| An option's script block throws | `[HATA] <ad>: <message>` | yes |
| `Set-Reg` cannot write a value | `[!]` with the value and the reason. The option's other values are still written, then the option ends with `[HATA] <ad>: N adım yapılamadı (uyarılara bak)` instead of `[OK]`. | yes, once per option |
| `Disable-Servis` cannot set the start type to Disabled | `[!]` with the reason; the service is not stopped and no `~` line is logged. The option ends with `[HATA]`. | yes, once per option |
| `Disable-Servis` disabled the service but cannot stop it now | `[!]`: the service does not start again after a restart. The `~` line shows the state Windows reports, such as `Disabled / Running`. The option ends with `[OK]`. | no: the setting that lasts is in place |
| A scheduled task cannot be disabled | `[!]` with the task and the reason; the option ends with `[HATA]` | yes, once per option |
| The Game Bar link fix of a removal cannot write a value | `[!]` per value, then `[HATA] <ad>: tamamen kaldırılamadı` | yes |
| An Appx package cannot be removed | warning per package, then `[HATA] <ad>: tamamen kaldırılamadı` | yes |
| winget exit code | `Get-WingetSonuc`: success, "already installed" and "no update" are `[OK]`; "reboot required" is `[OK]` and sets `YenidenBaslat`; anything else is `[HATA]` with the hex code | yes, for failures |
| winget is missing | one `[HATA]` per lookup; opens the Store page for App Installer; installs are skipped | yes |
| DISM exit code (`/StartComponentCleanup`, `/RestoreHealth`) | `Get-DismSonuc`: 0 is `[OK]`; 3010 is `[OK]` and sets `YenidenBaslat`; anything else is `[HATA]` with the hex code and the path of `dism.log` | yes, for failures |
| `sfc /scannow` exit code | 0 is `[OK]`; any other code is `[HATA]` with the code and the path of `CBS.log`. SFC runs even after a DISM failure, and one `[HATA]` line names both. Microsoft documents no other SFC codes, so a successful repair may also show as `[HATA]` *(unverified)*. | yes |
| Temporary files, Windows Update cache, Recycle Bin | best effort: locked files and service stop or start failures are skipped silently, and the option ends with `[OK]` | no |
| Unexpected exception in the worker | `[HATA] Beklenmeyen hata: …` | yes |

A failed sub-step counts once for its option, however many values failed, so `HataSayisi`
stays a count of options. The summary's restart line covers DISM as well as installs:
`Bazı işlemler yeniden başlatınca tamamlanacak.` Until KI-007 was fixed, the `Set-Reg`, service,
scheduled task, DISM `/RestoreHealth` and SFC failures were not counted, and DISM 3010 counted
as an error. The cleanup rows that are still not counted are best effort on purpose.

[`tests/Test-FailureReporting.ps1`](../tests/Test-FailureReporting.ps1) loads `Invoke-Ayarlar`,
`Invoke-Kaldirma`, the helpers they call and both DISM options, and replaces every registry,
service, scheduled task, Appx, DISM and SFC command with an in-memory mock. It rewrites
`Dism.exe` and `sfc.exe` to the mocks before loading, so neither program can run, and refuses
to run if the code calls a command it does not mock. Its 23 scenarios cover:

- registry writes that succeed, are denied or are already set, and a failed option that does
  not mark the next one;
- services with delayed, plain automatic and manual start, a start type that cannot change, a
  service that cannot be stopped, one that is already off and one that does not exist;
- a scheduled task that can and cannot be disabled;
- DISM `/RestoreHealth` with SFC: success, restart, a DISM failure, an SFC failure and both;
- DISM `/StartComponentCleanup`: success, restart and failure;
- the Game Bar link fix during a removal, written and denied.

Each scenario checks the window lines by kind, the errors counted, the `Degisen` and `Ayni`
counters, `YenidenBaslat`, the log lines and undo commands, and the order of the service and
program calls.

If the window is closed during a run, the user confirms, then `[Environment]::Exit(0)` ends the
process and the worker at once. No cleanup or `finally` block runs.

## Restore point

`New-GeriYuklemeNoktasi` runs before any other change. Since the CX-003 fix:

1. It reads `SystemRestorePointCreationFrequency` under
   `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore`: whether it exists, its data
   and its kind. It logs `RPSessionInterval` from the same key as System Protection's previous
   state (1 when on, 0 when off *(unverified)*). If the key cannot be read, the step leaves the
   frequency value alone.
2. `Enable-ComputerRestore -Drive C:\` turns System Protection on for the system drive.
3. It notes the highest restore point `SequenceNumber` from `Get-ComputerRestorePoint`.
4. It writes the frequency value as DWORD 0, so Windows does not refuse a second point within
   24 hours, unless it already is DWORD 0. The write bypasses `Set-Reg`, so the summary counters
   leave it out. Before `Checkpoint-Computer` runs, a log line (`~`, `+` or `=`) names the value
   and its previous state. If the write fails, a warning says so and the step still tries.
5. `Checkpoint-Computer -Description 'Win11 Kit öncesi' -RestorePointType MODIFY_SETTINGS`, with
   its warnings collected.
6. The point counts as created only if `Checkpoint-Computer` gave no warning and Windows now
   lists a higher `SequenceNumber`.
7. `finally`: if step 4 wrote the value, the original data and kind go back, or the value is
   deleted if it did not exist. This happens before the user is asked anything. If it fails, a
   warning names the previous state.
8. Without a new point, the user is asked whether to continue without one.

### Outcomes

| Case | Window and log | Returns | `$Sync.GeriYuklemeNoktasi` | New restore point |
|---|---|---|---|---|
| Not requested | no restore point section | not called | `istenmedi`, set by the worker | no |
| Created | `[OK] Geri yükleme noktası oluşturuldu` | `$true` | `olusturuldu` | yes |
| Failed or refused, user continues | warning with the reason, then "continuing without a restore point" | `$true` | `olusturulamadi` | no |
| Failed or refused, user cancels | warning, then `Vazgeçildi; seçilen işlemlerin hiçbiri yapılmadı.` A second warning follows if System Protection was not known to be on: it may have been turned on and was left on. | `$false`, and the worker sets `Iptal` | `vazgecildi` | no |
| The worker ended before deciding | — | — | `$null` | unknown |
| Window closed during the step | process ends | — | unchanged | unknown |

A 24-hour refusal counts as failed whether it arrives as an error or as a warning. The final
summary prints the `rstrui` → "Win11 Kit öncesi" hint only for `olusturuldu`; otherwise it says
this run has no restore point and points to the log for single settings.

`Start-Isler` does not create the key: the user chose a worker-only change, and the form belongs
to Codex. A missing key in the synchronized hashtable reads as `$null`, which matches the "ended
before deciding" row.

| `$Sync.GeriYuklemeNoktasi` | Meaning | Recovery instructions the UI can show |
|---|---|---|
| `$null` | the worker ended before deciding | none |
| `istenmedi` | restore point box unchecked | none |
| `olusturuldu` | a new point was verified | `rstrui` → "Win11 Kit öncesi" |
| `olusturulamadi` | creation failed or was refused; the user continued | this run has no restore point; undo single settings from the log |
| `vazgecildi` | creation failed; the user cancelled (`Iptal` is also set) | the run stopped before other changes |

`$Secim.GeriYukleme` only says that a point was requested; use the key above to show recovery
instructions.

### Review findings (KI-006, CX-003)

Static review found these issues before the CX-003 fix.

1. **The original value was lost.** The step deleted the value even if it existed before, also
   when `Enable-ComputerRestore` failed before anything was written. *Fixed:* the value gets its
   data and kind back, and is not written at all when step 2 fails.
2. **The log and counts misled.** `Set-Reg` counted the temporary value as a changed setting, or
   logged `=` for a value that was then deleted. *Fixed:* the write bypasses `Set-Reg`; the log
   describes the temporary change and its restore.
3. **The UI had no reliable outcome.** *Fixed in the worker:* `$Sync.GeriYuklemeNoktasi`. The form
   does not read it yet (Codex).
4. **A missing point could be reported as created.** A 24-hour refusal that arrives as a warning
   does not trigger `-ErrorAction Stop`. *Fixed:* a warning or an unchanged `SequenceNumber` means
   no point. Whether Windows raises an error or a warning is still *unverified*.
5. **The cancel message overstated.** "Hiçbir şey değiştirilmedi" ignored System Protection being
   turned on. *Fixed in the worker:* new wording and a System Protection warning. The form's own
   `Durduruldu. Hiçbir şey değiştirilmedi.` is unchanged (Codex).
6. **Closing the window during the step** skipped the cleanup. *Narrowed:* the value is restored
   before the question, so only a close during `Checkpoint-Computer` leaves DWORD 0 behind, and
   the log line written before it names the previous state. `[Environment]::Exit(0)` skips
   `finally`, so the worker cannot close this gap.

Not done, because it needs the user's decision: turning System Protection off again.
`Disable-ComputerRestore` deletes existing restore points.

### Test scenarios

[`tests/Test-RestorePoint.ps1`](../tests/Test-RestorePoint.ps1) reads the installer as data, loads
`New-GeriYuklemeNoktasi` with the `$Ortak` helpers it calls, and replaces the registry, System
Restore and window commands with in-memory mocks. It refuses to run if the step calls a command
it does not mock. Each scenario starts with an existing restore point from the last 24 hours, so
`Checkpoint-Computer` succeeds only while the frequency value is DWORD 0. The mock raises the
24-hour refusal as a warning, the case that `-ErrorAction Stop` does not catch.

| Starting value | Created | Fails, user continues | Fails, user cancels |
|---|---|---|---|
| absent | ✓ | ✓ | ✓ |
| DWORD 0 | ✓ | ✓ | ✓ |
| DWORD 120 | ✓ | ✓ | ✓ |
| String `1440` | ✓ | ✓ | ✓ |

Two more scenarios: DWORD 120 when System Protection cannot be enabled and the user cancels; an
absent value when the registry write is denied, the 24-hour limit applies and the user continues.

Each scenario checks that:

1. only the restore point key is touched, and the step does not throw;
2. the step returns a single Boolean: `$true` to continue, `$false` after a cancel;
3. the key's values, including data and kind, are the same before and after;
4. a new point exists exactly when one is expected, and the value was DWORD 0 when it was made;
5. `[OK]` appears only when a new point exists, and the user is asked only when none was made;
6. `$Sync.GeriYuklemeNoktasi` matches the table above;
7. the summary counters (`Degisen`, `Ayni`) do not change;
8. the log names the value before `Checkpoint-Computer` runs, so it can be undone by hand.

Before the fix, Codex ran the suite on Windows on two revisions. All 14 scenarios failed,
as predicted from the code (CX-004). After the fix, all 14 mock scenarios passed on
Windows PowerShell 5.1 (CL-011). Live restore point creation remains unverified.

## Log

- File: `kayitlar\win11kit_<yyyyMMdd_HHmmss>.txt` next to the script, or `%TEMP%` if that folder
  cannot be created. UTF-8 with CRLF line endings, appended line by line; write errors are ignored.
- `Yaz` sends a line to both the window and the file: `==== heading ====`, `[OK]`, `[!]`,
  `[HATA]` or plain information.
- `Kayit` writes setting detail to the file only:

| Marker | Meaning |
|---|---|
| `=` | already had the wanted value; untouched |
| `~` | changed: `old [type] -> new [type]`, or a service, task, power plan or hibernation state with an undo command |
| `+` | did not exist before; delete it to undo |
| `.` | the scheduled task does not exist on this system |

A value, service or scheduled task that could not be changed appears as a `[!]` line, with the
reason, in both the window and the log.

The summary counts changed and already-set values from `Set-Reg`, `Disable-Servis`,
`Disable-Gorev` and the hibernation option. The power plan, removals, installs and cleanup are
not counted.

## Undo

| Change | How to undo | Notes |
|---|---|---|
| The whole run | `rstrui` → "Win11 Kit öncesi" | Only if a point was created this run; the summary says whether one was. Deleted files do not come back. |
| Registry value, `~` line | Write the old value and type back (`regedit` or `Set-ItemProperty`). | |
| Registry value, `+` line | Delete the value. | A key that `Set-Reg` created stays, empty. |
| Classic context menu | Delete the `{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}` key, then restart Explorer. | Deleting only the value the log names may not be enough *(unverified)*. |
| Service | Run the command from the `~` line. It restores the start type and, if the service was running, starts it with `Start-Service`. | Windows PowerShell 5.1 reports a delayed automatic start as `Automatic`. The worker reads `DelayedAutostart` from the service's registry key, logs `Automatic (Delayed Start)` and writes `sc.exe config <name> start= delayed-auto` as the undo command. `WSearch` is usually delayed *(unverified)*. |
| Scheduled task | Run the `Enable-ScheduledTask` command from the log. | |
| Power plan | `powercfg /setactive <GUID>` from the "Önceki etkin güç planı" line. | The "Win11 Kit Performans" plan stays; `powercfg /delete <GUID>` removes it. |
| Hibernation | `powercfg /hibernate on` | |
| Removed apps | Reinstall from Microsoft Store. | Removed package names are not logged. Provisioned copies are removed too. |
| OneDrive | `winget install Microsoft.OneDrive` | |
| Installed apps | Uninstall from Settings or with `winget uninstall`. | Not logged beyond `[OK]`. |
| Cleanup | Not possible. | Temporary files, the Windows Update cache and the Recycle Bin are deleted. After component cleanup, superseded updates can no longer be uninstalled. |

## Handoff to Codex

- No option, default or JSON field changed in CX-002 or CX-003.
- The worker now sets `$Sync.GeriYuklemeNoktasi` ([values](#outcomes)). The form does not read it
  yet. Show `rstrui` recovery steps only for `olusturuldu`. `Start-Isler` was left unchanged; add
  the key there as `$null` if it should be listed with the others, and add it to the data table in
  [the UI notes](ui.md).
- The form's cancel text `Durduruldu. Hiçbir şey değiştirilmedi.` has the problem the worker's
  text had (finding 5): System Protection may have been turned on.
- The worker's summary already shows the `rstrui` hint only after a verified point.
- The KI-007 fix (CL-013) changes no `$Sync` field or event kind. The same run can now report a
  higher `HataSayisi`, more `uyari` lines appear inside the speed-up and cleanup sections, and
  `YenidenBaslat` can also come from DISM. The form needs no change.

## Pending Windows checks

These checks passed on Windows before the public release and run again in CI.

- `powershell -NoProfile -File tests\Test-RestorePoint.ps1` runs, refuses nothing and reports
  14 passed.
- `powershell -NoProfile -File modules\desktop-ui\tests\Test-Defaults.ps1` still passes.
- `powershell -NoProfile -File tests\Test-InstallerUI.ps1` still passes (it parses the edited
  installer).

`scripts\Build-Release.ps1` and CI also run
`powershell -NoProfile -File tests\Test-FailureReporting.ps1`. On the KI-007 commit (651e8f5,
CI run 50706651286) it refused nothing and reported 23 passed, and the three checks above still
passed.

They need a real run and the user's explicit approval:

- `Checkpoint-Computer` within 24 hours of another point with the frequency value absent: error or
  warning?
- A run with the frequency value present (for example DWORD 1440): afterwards it has the same
  data and kind, and the log shows the `~` line and the restore line.
- Right after `Checkpoint-Computer` returns, `Get-ComputerRestorePoint` lists the new point, so
  the step reports `[OK]`.
- `RPSessionInterval` is 1 with System Protection on and 0 with it off.
- System Protection off before a run that the user cancels: is it on afterwards?
- System Restore turned off by policy: does `Enable-ComputerRestore` throw?
- A desktop with a UPS: does `Win32_Battery` mark it as a laptop?
- `WSearch` with a delayed start: the log shows `Automatic (Delayed Start)`, and after the undo
  command from the log the start type is delayed again.
- `sfc /scannow` exit code on a healthy system (0?) and after it repaired files: does a
  successful repair return a non-zero code, which the option would show as `[HATA]`?
- `DISM /RestoreHealth` without a repair source returns a non-zero code such as `0x800F081F`,
  the option shows `[HATA]` with that code, and SFC still runs.

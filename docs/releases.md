# Windows releases

The same script runs locally and on GitHub Actions. Use a Git checkout on Windows x64 with
Windows PowerShell 5.1 and .NET Framework 4.8. No additional PowerShell modules are required.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-Release.ps1
```

The build checks tracked paths, some common token and user profile patterns, JSON syntax,
launcher encoding and the installer BOM. These checks cannot detect every secret. Review
the staged diff and commit author before pushing. Choose a commit address you are
comfortable publishing. Do not post unredacted logs or share a ZIP of a working directory.

The script tests defaults, mocked restore points, failure reporting, catalog routing,
the desktop launch plan and off-screen WinForms views. It then builds both WPF programs
and runs their isolated tests. The ZIP includes `Masaustu.bat`, its standalone PowerShell
launcher and the [YASB profile](../modules/desktop-layout/README.md). Live installation, brightness
writes, startup changes and AppBar registration are outside this workflow. A fixed list
of runtime files goes into the ZIP. Every entry is compared to its input before the script
writes the SHA-256 file. The handover note stays in Git and is excluded from archives.
The executables are unsigned. Independent builds can differ, so check a downloaded ZIP
against the checksum published with that same build.

## README screenshots

Keep the three images in `docs/screenshots/` so the README also works in the Windows ZIP.
When the UI changes, run the build above and inspect these sample renders before copying
them. Check for personal information and local paths. Never use live monitor probe output
or a screenshot of a personal desktop.

| Sample render after a normal build | Published filename |
|---|---|
| `tmp/Installer.png` | `installer.png` |
| `modules/desktop-ui/bin/PanelSample.png` | `desktop-panel.png` |
| `modules/monitor-panel/bin/Preview.png` | `monitor-panel.png` |

Rebuild the package after replacing an image. The script verifies the tracked PNG
signatures and compares all three archived files against the checked-in samples.

## Publish

1. On a feature branch, update the three-part `$Surum` value, the UI sample version,
   changelog and release documentation. Run the build and inspect the ZIP in `dist`.
2. Push the branch and wait for the Windows job. Follow the approval rules in
   [AGENTS.md](../AGENTS.md) to merge and push the tested commit to `main`.
3. With release approval, create an annotated tag matching the installer version
   (for example `v1.1.0`) at the current `origin/main` commit. Push that one tag.
4. Check the release and download both assets. Verify the ZIP digest with
   `Get-FileHash -Algorithm SHA256`. Never move a published tag to replace its assets.

Branch pushes, pull requests to main and manual runs only build and upload an artifact.
A matching version tag triggers a separate publish job with write permission. It validates
the checksum and the current main commit before creating a release. The publish job runs
without a source checkout. The build job has read-only repository access.

# Contributing to Win11 Kit

Use the [issue forms](https://github.com/slymanmrcan/win-utility/issues/new/choose) for
bugs, feature requests, questions and documentation fixes. Turkish and English are welcome.
Follow the [code of conduct](CODE_OF_CONDUCT.md) when participating in the project.
Search [existing issues](https://github.com/slymanmrcan/win-utility/issues) first.
For a suspected vulnerability, follow the [security policy](SECURITY.md).

## Send a change

1. Fork the repository if needed. Start a focused branch from the latest `main`.
2. Keep the installer compatible with Windows PowerShell 5.1. Both WPF panels use
   C# 5 and the .NET Framework 4.8 compiler. Keep the panels independent of the installer.
3. Preserve the installer's UTF-8 BOM and CRLF line endings. Keep batch files ASCII
   with CRLF. Write user-facing text in Turkish and technical notes in English.
4. Explain the change, link the related issue if one exists and report your checks in
   the pull request. Mention any change to defaults and how users can undo it.

## Check your work

From a Git checkout on Windows x64, run the same checks as CI with Windows PowerShell.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Build-Release.ps1
```

The [build script](docs/releases.md) checks source files, runs installer tests with
sample data, builds both panels and tests them off screen. It does not run the installer.
For documentation changes, check the links and preview the Markdown. If you cannot run
Windows tests locally, describe what you checked and review the CI results.

Do not repeat a removal, cleanup or repair just to reproduce a report. Only share the
relevant log lines after removing user names, computer names, personal paths and secrets.
Keep local logs, pins, binaries and screenshots with personal information out of commits.

# CLAUDE.md

@AGENTS.md

The shared rules imported above from `AGENTS.md` apply in full. Change shared rules in
`AGENTS.md`, never here; this file holds only what is specific to Claude Code.

## Claude Code specifics

- You run on the user's Mac mini M4. Your branches use the `claude/` prefix.
- Reply to the user in Turkish. Code, commit messages and technical docs stay in English.
- macOS has no Windows PowerShell 5.1 and no .NET Framework `csc.exe`, so you cannot run
  `Test-Defaults.ps1`, build desktop-ui or exercise the installer here. Run the checks that work
  on macOS (JSON validity, line endings and BOM, review for PowerShell 5.1 compatibility), then
  list the Windows checks as pending in your report and in `TASKS.md`.
- PowerShell 7 (`pwsh`) is not a stand-in for 5.1: it accepts syntax that 5.1 rejects. If it is
  installed, a `pwsh` parse is only a first check.
- Change existing files with Edit rather than rewriting them with Write, so the BOM and CRLF of
  `win11-kit.ps1` and `Baslat.bat` survive. Verify after every edit to those files:

  ```bash
  head -c3 win11-kit.ps1 | xxd -p                # efbbbf means the BOM is still there
  git ls-files --eol win11-kit.ps1 Baslat.bat    # expect i/crlf w/crlf
  git diff --stat                                # only the lines you meant to change
  ```

- Finder creates `.DS_Store` files on this Mac. They are ignored; never stage them.
- Keep the `Co-Authored-By` trailer Claude Code adds to commits: it shows which commits are yours.

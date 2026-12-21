# Called by Test-Pruva.ps1. No real Startup folder, live shortcut process or keyboard input.
param([Parameter(Mandatory=$true)][string]$Work)
$ErrorActionPreference = 'Stop'
# Use Turkish and CJK characters together to expose lossy ANSI conversions.
$suffix = ' ' + [char]0x131 + [char]0x5feb
$directory = Join-Path $Work ('Shortcut data' + $suffix)
$startup = Join-Path $Work ('Fake Startup' + $suffix)
[void][IO.Directory]::CreateDirectory($startup)
$engine = Join-Path $Work ('Fake AutoHotkey64' + $suffix + '.exe')
[IO.File]::WriteAllText($engine, 'test')
$commands = [Collections.Generic.List[Diagnostics.ProcessStartInfo]]::new()
$record = [Action[Diagnostics.ProcessStartInfo]]{ param($command) $commands.Add($command) }
function Read-ShortcutSample {
    return [Pruva.ShortcutProfile]::new($directory,$startup,$engine,$record)
}
function Assert-Refused([scriptblock]$Operation) {
    $blocked = $false
    try { & $Operation } catch { $blocked = $true }
    if (!$blocked) { throw 'An invalid or conflicting shortcut change was accepted.' }
}

$model = Read-ShortcutSample
if ($model.Startup -or $model.External -or $model.Apps.Count -or (Test-Path $directory)) { throw 'Unsafe shortcut defaults' }
Assert-Refused { $model.Apply(@(),$true) }
Assert-Refused { $model.Apply(@('..\untrusted.exe'),$false) }
Assert-Refused { $model.Apply(@("one.exe" + [char]10 + "another.exe"),$false) }
Assert-Refused { $model.Apply(@('wrong.ahk'),$false) }

$form = [Pruva.ShortcutForm]::new($model)
try {
    $form.StartPosition = 'Manual'
    $size = $form.ClientSize
    $form.FormBorderStyle = 'None'
    $form.ClientSize = $size
    $form.Location = [Drawing.Point]::new(-30000,-30000)
    $form.ShowInTaskbar = $false
    $form.Show()
    [Windows.Forms.Application]::DoEvents()
    $rows = $form.Controls['apps'].Controls
    $apply = $form.Controls['apply']
    $toggle = $form.Controls['startup']
    if ($apply.Enabled -or $toggle.Checked -or $toggle.Enabled) { throw 'Empty selection should not start a profile' }
    foreach ($name in 'EpicGamesLauncher.exe','explorer.exe','brave.exe') { $rows[$name].Checked = $true }
    if (!$apply.Enabled -or !$toggle.Enabled -or $toggle.Checked) { throw 'Opt-in startup or selection failed' }
    [Windows.Forms.Application]::DoEvents()
    $bitmap = [Drawing.Bitmap]::new($form.ClientSize.Width,$form.ClientSize.Height)
    try {
        $form.DrawToBitmap($bitmap,$form.ClientRectangle)
        $bitmap.Save((Join-Path $PSScriptRoot '..\tmp\PruvaShortcuts.png'),[Drawing.Imaging.ImageFormat]::Png)
    } finally { $bitmap.Dispose() }
    $apply.PerformClick()
    if ($commands.Count -ne 1 -or @(Get-ChildItem -LiteralPath $startup).Count) { throw 'Unexpected startup side effect' }
    $toggle.Checked = $true
    $apply.PerformClick()
    $again = Read-ShortcutSample
    if (!$again.Startup -or $again.Apps.Count -ne 4 -or 'EpicGamesLauncherMigrate.exe' -notin $again.Apps) {
        throw 'Shortcut choice or startup link did not round-trip'
    }
    $foreignFolder = Join-Path $Work 'Another profile'
    Assert-Refused { [Pruva.ShortcutProfile]::new($foreignFolder,$startup,$engine,$record) }
    if (!(Read-ShortcutSample).Startup) { throw 'Conflicting profile damaged the existing link' }
    $cmd = $commands[0]
    $script = Join-Path $directory 'Pruva.ahk'
    $list = Join-Path $directory 'apps.txt'
    if ($cmd.FileName -ne $engine -or $cmd.Arguments -cne ('"' + $script + '"') -or $cmd.UseShellExecute -or $cmd.Verb) {
        throw 'Expected an unelevated AutoHotkey command with a quoted script path'
    }
    if ([IO.File]::ReadAllText($script) -cne [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\modules\shortcuts\Pruva.ahk'))) {
        throw 'Embedded AutoHotkey script differs'
    }
    $form.Controls['clear'].PerformClick()
    if ($toggle.Checked -or !$apply.Enabled) { throw 'Cannot deactivate the profile' }
    $apply.PerformClick()
    if ($commands.Count -ne 3 -or (Read-ShortcutSample).Apps.Count -or @(Get-ChildItem -LiteralPath $startup).Count) {
        throw 'Deactivation did not reload the empty profile and remove its link'
    }
    Assert-Refused { $again.Apply(@('old.exe'),$false) }
} finally { $form.Dispose() }

$model.Apply(@('Sample editor.exe','sample EDITOR.exe'),$false)
if ((Read-ShortcutSample).Apps.Count -ne 1) { throw 'Duplicate executable was saved' }
$fail = [Action[Diagnostics.ProcessStartInfo]]{ throw 'Simulated launch error' }
$failed = [Pruva.ShortcutProfile]::new($directory,$startup,$engine,$fail)
Assert-Refused { $failed.Apply(@('bad.exe'),$true) }
if ((Read-ShortcutSample).Apps[0] -ne 'Sample editor.exe' -or @(Get-ChildItem -LiteralPath $startup).Count) {
    throw 'Launch failure changed profile data or startup'
}
[IO.File]::AppendAllText($script,'; modified')
Assert-Refused { $model.Apply(@('new.exe'),$false) }
if ((Read-ShortcutSample).Apps[0] -ne 'Sample editor.exe') { throw 'Changed script affected selected apps' }
$offline = [Pruva.ShortcutProfile]::new($directory,$startup,(Join-Path $Work 'absent.exe'),$record)
Assert-Refused { $offline.Apply(@('new.exe'),$false) }

[IO.File]::WriteAllLines($list,@('; Pruva shortcuts v1 external','custom.exe'))
$external = Read-ShortcutSample
$before = $commands.Count
$external.Apply(@('second.exe'),$false)
Assert-Refused { $external.Apply(@('second.exe'),$true) }
if (!$external.External -or (Read-ShortcutSample).Apps[0] -ne 'second.exe' -or $before -ne $commands.Count) {
    throw 'External profile should only change its data file'
}
[IO.File]::WriteAllText($list,'unrelated')
Assert-Refused { Read-ShortcutSample }
Write-Output 'PASS shortcut form, embedded script, application scope, opt-in link in temporary folder, reload and conflicts'

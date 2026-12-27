# Check the shipped EXE via its public types. Never invoke Main, elevation, the installer or a panel.
param([Parameter(Mandatory=$true)][string]$Tag)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$work = Join-Path $root ('tmp\Pruva test ' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$copy = Join-Path $work 'Pruva.exe'
Copy-Item -LiteralPath (Join-Path $root 'dist\Pruva.exe') -Destination $copy
$assembly = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($copy))
if ($assembly.EntryPoint.Name -ne 'Main' -or 'v' + [Pruva.Package]::Version -ne $Tag) { throw 'Wrong EXE version' }
Add-Type -AssemblyName System.Drawing
$icon = [Drawing.Icon]::ExtractAssociatedIcon($copy)
if (!$icon) { throw 'No shell icon' }
$icon.Dispose()
$stream = [Pruva.Package]::OpenZip()
try {
    $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
    if ($hash -ne (Get-FileHash -LiteralPath (Join-Path $root "dist\Pruva-$Tag-windows-x64.zip")).Hash) { throw 'Embedded ZIP differs' }
} finally { $stream.Dispose() }
if ([Pruva.Package]::Installer() -cne [IO.File]::ReadAllText((Join-Path $root 'win11-kit.ps1'))) { throw 'Embedded installer differs' }
Write-Output 'PASS executable metadata, embedded archive and installer text'

# Exercise the real Windows PowerShell host with only the sample UI functions.
$session = [Pruva.Package]::CreateSession()
$preview = [PowerShell]::Create()
try {
    $data = $session.SessionStateProxy.GetVariable('PruvaData')
    foreach ($key in 'ayarlar\uygulamalar.json','ayarlar\kaldirilacaklar.json') {
        if ($data[$key] -cne [IO.File]::ReadAllText((Join-Path $root $key))) { throw "Embedded catalog differs: $key" }
    }
    $preview.Runspace = $session
    [void]$preview.AddCommand((Join-Path $PSScriptRoot 'Test-InstallerUI.ps1')).AddParameter('OutputDirectory', (Join-Path $root 'tmp\embedded'))
    $preview.Invoke()
    if ($preview.HadErrors) { throw ($preview.Streams.Error -join [Environment]::NewLine) }
} finally { $preview.Dispose(); $session.Dispose() }
Write-Output 'PASS in-process PowerShell host with sample data only'

$clicks = [Collections.Generic.List[string]]::new()
$launcher = [Pruva.Home]::new([Action[string]]{ param($name) $clicks.Add($name) })
try {
    $launcher.StartPosition = 'Manual'
    $size = $launcher.ClientSize
    $launcher.FormBorderStyle = 'None'
    $launcher.ClientSize = $size
    $launcher.Location = [Drawing.Point]::new(-30000,-30000)
    $launcher.ShowInTaskbar = $false
    $launcher.Show()
    [Windows.Forms.Application]::DoEvents()
    $bitmap = [Drawing.Bitmap]::new($launcher.ClientSize.Width,$launcher.ClientSize.Height)
    try {
        $launcher.DrawToBitmap($bitmap, $launcher.ClientRectangle)
        $bitmap.Save((Join-Path $root 'tmp\PruvaHome.png'), [Drawing.Imaging.ImageFormat]::Png)
    } finally { $bitmap.Dispose() }
    $bottom = 0
    foreach ($button in $launcher.Controls) {
        if (!$button.AccessibleName -or $button.Top -lt $bottom -or $button.Bottom -ge $launcher.ClientSize.Height) {
            throw 'Home actions overlap or have missing labels'
        }
        $bottom = $button.Bottom
        $button.PerformClick()
    }
    if (($clicks -join ',') -ne 'setup,layout,dock,monitor,shortcuts,manage') { throw 'Home actions are not distinct' }
} finally { $launcher.Dispose() }
Write-Output 'PASS off-screen home, accessible labels and six simulated actions'

$cache = Join-Path $work 'Panel files'
try {
    & (Join-Path $PSScriptRoot 'Test-Shortcuts.ps1') -Work $work
    & (Join-Path $PSScriptRoot 'Test-DesktopTools.ps1') -Work $work
    $folder = [Pruva.Package]::PreparePanels($cache)
    $entries = @(Get-ChildItem -LiteralPath $folder -Recurse -File)
    if ($entries.Count -ne 6) { throw 'Unexpected cache files' }
    foreach ($entry in $entries) {
        $relative = $entry.FullName.Substring($folder.Length+1)
        if ((Get-FileHash -LiteralPath $entry.FullName).Hash -ne (Get-FileHash -LiteralPath (Join-Path $root "modules\$relative")).Hash) {
            throw "Wrong panel file: $relative"
        }
    }
    foreach ($tool in 'layout','monitor','dock') {
        $cmd = [Pruva.Package]::PanelCommand($tool,$folder)
        if ($cmd.UseShellExecute -or $cmd.Verb -or !(Test-Path -LiteralPath $cmd.FileName)) { throw 'Invalid panel command' }
        if ($tool -eq 'layout' -and !$cmd.Arguments.Contains(('"' + $folder + '\desktop-layout\Open.ps1" -FromPruva'))) {
            throw 'Layout path with spaces'
        }
    }
    $state = Join-Path $folder 'desktop-ui\state'
    [void][IO.Directory]::CreateDirectory($state)
    [IO.File]::WriteAllText((Join-Path $state 'pins.json'),'[]')
    if ([Pruva.Package]::PreparePanels($cache) -ne $folder -or [IO.File]::ReadAllText((Join-Path $state 'pins.json')) -ne '[]') {
        throw 'Lost panel state'
    }
    $target = Join-Path $folder 'desktop-layout\Open.ps1'
    [IO.File]::AppendAllText($target,'# modified test file')
    $blocked = $false
    try { [void][Pruva.Package]::PreparePanels($cache) } catch [IO.IOException] { $blocked = $true }
    if (!$blocked) { throw 'Modified panel file accepted' }
    Write-Output 'PASS isolated panel files, standard-user commands, state preservation and change detection'
} finally {
    $scratch = [IO.Path]::GetFullPath($work)
    $prefix = [IO.Path]::GetFullPath((Join-Path $root 'tmp\Pruva test '))
    if ($scratch.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) -and
        [IO.Path]::GetFileName($scratch) -match '^Pruva test [a-f0-9]{32}$') {
        Remove-Item -LiteralPath $scratch -Recurse -Force
    }
}

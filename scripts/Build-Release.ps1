#Requires -Version 5.1
# Build with the Windows PowerShell and .NET Framework shipped with Windows.
# Only isolated tests run here. Never invoke the installer or live panel switches.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) {
    throw 'Use the 64-bit Windows PowerShell 5.1 (powershell.exe).'
}
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$screenshots = @(
    'docs/screenshots/pruva.png',
    'docs/screenshots/shortcuts.png',
    'docs/screenshots/installer.png',
    'docs/screenshots/desktop-panel.png',
    'docs/screenshots/monitor-panel.png'
)

function Invoke-CheckedProgram([string]$File, [string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$File failed with exit code $LASTEXITCODE" }
}

function Get-ReleaseTag {
    $path = Join-Path $root 'win11-kit.ps1'
    $bytes = [IO.File]::ReadAllBytes($path)
    $text = [IO.File]::ReadAllText($path)
    if ([BitConverter]::ToString($bytes,0,3) -ne 'EF-BB-BF' -or $text -match '(?<!\r)\n|\r(?!\n)') {
        throw 'win11-kit.ps1 must keep its UTF-8 BOM and CRLF line endings.'
    }
    $versions = [regex]::Matches($text, '(?m)^\$Surum\s*=\s*''(\d+\.\d+\.\d+)''\s*$')
    if ($versions.Count -ne 1) { throw 'Expected one three-part installer version.' }
    $tag = 'v' + $versions[0].Groups[1].Value
    if ($env:GITHUB_REF_TYPE -eq 'tag' -and $env:GITHUB_REF_NAME -cne $tag) {
        throw "Tag must match the installer version $tag."
    }
    return $tag
}

function Test-SourceFiles {
    $files = @(git -C $root ls-files)
    if ($LASTEXITCODE -ne 0) { throw 'Build from a Git checkout.' }
    foreach ($file in $files) {
        if ($file -match '(^|/)(state|bin|obj|kayitlar|dist|tmp|\.ssh|\.aws)/|(^|/)(\.env(\..*)?|id_rsa|id_ed25519|pins\.json)$|\.(pfx|p12|key|pem|log|bundle|exe|dll|zip)$') {
            throw "Unexpected local or binary file in Git: $file"
        }
        if ($file -in $screenshots) {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $root $file))
            if ($bytes.Length -lt 8 -or [BitConverter]::ToString($bytes,0,8) -ne '89-50-4E-47-0D-0A-1A-0A') {
                throw "Invalid PNG signature: $file"
            }
            continue
        }
        if ($file -eq 'modules/pruva/Pruva.ico') {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $root $file))
            if ([BitConverter]::ToString($bytes,0,4) -ne '00-00-01-00') { throw 'Invalid Pruva icon.' }
            continue
        }
        $text = [IO.File]::ReadAllText((Join-Path $root $file))
        if ($text -match '(?i)-----BEGIN (?:[\w ]+ )?PRIVATE KEY-----|\bgh[pousr]_[a-z0-9]{30,}|github_pat_[a-z0-9_]{40,}|\b(?:AKIA|ASIA)[A-Z0-9]{16}\b|[a-z]:[\\/]+Users[\\/]+[^\\/\s]+|/(?:Users|home)/[\w.-]+/') {
            throw "Review possible credentials or a private profile path in $file."
        }
        if ($file -match '\.json$') { $null = ConvertFrom-Json -InputObject $text -ErrorAction Stop }
        if ($file -match '\.(cmd|bat)$' -and ($text -cmatch '[^\x00-\x7f]' -or $text -match '(?<!\r)\n|\r(?!\n)')) {
            throw "Expected ASCII and CRLF in $file."
        }
    }
    Write-Output 'PASS tracked file checks, JSON and launcher encoding'
}

function New-ReleaseZip([string]$Tag) {
    # A fixed list keeps logs, test programs, local handovers and user pins out.
    $files = @(
        'LICENSE', 'README.md', 'Baslat.bat', 'win11-kit.ps1', 'modules/pruva/Pruva.ico',
        'Masaustu.bat', 'modules/desktop-layout/Open.ps1',
        'modules/desktop-layout/yasb/config.yaml', 'modules/desktop-layout/yasb/styles.css',
        'ayarlar/uygulamalar.json', 'ayarlar/kaldirilacaklar.json',
        'modules/desktop-ui/README.md', 'modules/desktop-ui/Preview.bat',
        'modules/desktop-ui/config/panel.json', 'modules/desktop-ui/bin/DesktopPanel.exe',
        'modules/monitor-panel/README.md', 'modules/monitor-panel/Open.bat',
        'modules/monitor-panel/bin/MonitorPanel.exe'
    ) + $screenshots
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $out = Join-Path $root 'dist'
    [void][IO.Directory]::CreateDirectory($out)
    $name = "Pruva-$Tag-windows-x64.zip"
    $zip = Join-Path $out $name
    $temp = Join-Path $out ([guid]::NewGuid().ToString('N') + '.tmp')
    $archive = [IO.Compression.ZipFile]::Open($temp, 'Create')
    try {
        foreach ($file in $files) {
            $path = Join-Path $root $file
            if ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing to package a link: $file"
            }
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $path, $file)
        }
    } finally { $archive.Dispose() }
    $archive = [IO.Compression.ZipFile]::OpenRead($temp)
    try {
        if ($archive.Entries.Count -ne $files.Count) { throw 'Unexpected ZIP file count.' }
        foreach ($file in $files) {
            $entry = $archive.GetEntry($file)
            if (!$entry -or !$entry.Length) { throw "Missing or empty entry: $file" }
            $stream = $entry.Open()
            try { $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
            finally { $stream.Dispose() }
            if ($hash -ne (Get-FileHash -LiteralPath (Join-Path $root $file) -Algorithm SHA256).Hash) {
                throw "ZIP content mismatch: $file"
            }
        }
    } finally { $archive.Dispose() }
    Move-Item -LiteralPath $temp -Destination $zip -Force
    $digest = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$zip.sha256", "$digest  $name" + [char]10, [Text.Encoding]::ASCII)
    Write-Output "PASS $name ($($files.Count) files, SHA-256 $digest)"
}

function New-PruvaExecutable([string]$Tag) {
    $compiler = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $engine = [Management.Automation.PowerShell].Assembly.Location
    $version = $Tag.Substring(1)
    $attributes = '[assembly: System.Reflection.AssemblyVersion("' + $version + '.0")]'
    [void][IO.Directory]::CreateDirectory((Join-Path $root 'tmp'))
    [IO.File]::WriteAllText((Join-Path $root 'tmp\PruvaVersion.cs'), $attributes, [Text.Encoding]::ASCII)
    $exe = 'dist\Pruva.exe'
    $zip = "dist\Pruva-$Tag-windows-x64.zip"
    Invoke-CheckedProgram $compiler @(
        '/nologo', '/noconfig', '/warnaserror', '/optimize+', '/platform:x64', '/codepage:65001',
        '/target:winexe', "/out:$exe", '/win32manifest:modules\pruva\app.manifest',
        '/win32icon:modules\pruva\Pruva.ico', '/resource:modules\pruva\Pruva.ico,Pruva.ico',
        "/resource:$zip,Pruva.zip", "/r:$engine",
        '/r:System.dll,System.Core.dll,System.Drawing.dll,System.Windows.Forms.dll,System.IO.Compression.dll',
        '/resource:modules\shortcuts\Pruva.ahk,Pruva.ahk',
        'modules\shortcuts\ShortcutForm.cs', 'modules\shortcuts\ShortcutProfile.cs',
        'modules\desktop-tools\DesktopTools.cs', 'modules\desktop-tools\ToolsForm.cs',
        'modules\pruva\Program.cs', 'modules\pruva\Home.cs', 'tmp\PruvaVersion.cs'
    )
    Invoke-CheckedProgram 'powershell.exe' @('-NoProfile', '-NonInteractive', '-STA', '-ExecutionPolicy', 'Bypass',
        '-File', 'tests\Test-Pruva.ps1', '-Tag', $Tag)
    $digest = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText((Join-Path $root "$exe.sha256"), "$digest  Pruva.exe" + [char]10, [Text.Encoding]::ASCII)
    Write-Output "PASS Pruva.exe $Tag (SHA-256 $digest)"
}

Push-Location -LiteralPath $root
try {
    $tag = Get-ReleaseTag
    Test-SourceFiles
    foreach ($suite in 'modules\desktop-ui\tests\Test-Defaults.ps1', 'tests\Test-RestorePoint.ps1', 'tests\Test-FailureReporting.ps1',
        'tests\Test-DesktopLayout.ps1', 'tests\Test-InstallerUI.ps1') {
        Invoke-CheckedProgram 'powershell.exe' @('-NoProfile', '-NonInteractive', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $suite)
    }
    foreach ($name in 'desktop-ui', 'monitor-panel') {
        $module = Join-Path $root "modules\$name"
        $test = if ($name -eq 'desktop-ui') { 'PanelTests.exe' } else { 'MonitorTests.exe' }
        Invoke-CheckedProgram (Join-Path $module 'Build.bat')
        Invoke-CheckedProgram (Join-Path $module 'Build.bat') @('test')
        Invoke-CheckedProgram (Join-Path $module "bin\$test")
    }
    New-ReleaseZip $tag
    New-PruvaExecutable $tag
} finally { Pop-Location }

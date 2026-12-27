# Invoked from Test-Pruva.ps1 with a disposable profile. No real login links or app commands.
param([Parameter(Mandatory=$true)][string]$Work)
$ErrorActionPreference = 'Stop'
$local = Join-Path $Work 'Fake Local'
$startup = Join-Path $Work 'Fake Login'
$programs = Join-Path $Work 'Fake Programs'
$panel = Join-Path $local 'Programs\Win11Kit\DesktopPanel\bin\DesktopPanel.exe'
$pins = Join-Path $local 'Programs\Win11Kit\DesktopPanel\state\pins.json'
$bar = Join-Path $programs 'YASB\yasb.exe'
$cli = Join-Path $programs 'YASB\yasbc.exe'
$windhawk = Join-Path $programs 'Windhawk\windhawk.exe'
$commands = [Collections.Generic.List[Diagnostics.ProcessStartInfo]]::new()
$sample = @{ Running = @('DesktopPanel','yasb','Raycast','AutoHotkey64','windhawk')
    Startup = ('"' + $bar + '"'); Closed = 0; Confirm = $false; Prompts = 0 }
$manager = [Pruva.DesktopTools]::new($local,$startup,$programs,
    [Func[string[]]]{ return ,([string[]]$sample.Running) },
    [Func[string]]{ return $sample.Startup },
    [Func[bool]]{ return $false },
    [Action[Diagnostics.ProcessStartInfo]]{ param($command) $commands.Add($command) },
    [Action]{ $sample.Closed++ })

function Assert-BlockedAction([int]$Index, [string]$Action) {
    $blocked = $false
    try { [void]$manager.Execute($Index,$Action) } catch { $blocked = $true }
    if (!$blocked) { throw "Accepted an invalid operation $Index $Action" }
}
$empty = $manager.Read()
if ($empty.Count -ne 6 -or $empty[0].Remove -ne 'None' -or $empty[0].Disable -ne 'None' -or
    (Test-Path $local) -or $commands.Count) { throw 'Inspection changed the profile or enabled bundled removal' }
$monitor = Join-Path $local 'Programs\MonitorPaneli\MonitorPaneli.exe'
foreach ($file in $panel,$pins,$cli,$bar,$windhawk,$monitor) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    [IO.File]::WriteAllText($file,'fixture')
}
if ($manager.Read()[2].Detected -ne $true -or !$manager.Read()[3].Detected) { throw 'Session or installation missed' }
$sample.Running = @()
Assert-BlockedAction 0 RemovePanel
if ($manager.Read()[2].Detected) { throw 'Missing package shown as installed' }
$sample.Running = @('DesktopPanel','yasb','Raycast','AutoHotkey64','windhawk')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '..\modules\desktop-ui\bin\DesktopPanel.exe') -Destination $panel -Force
$panelHash = (Get-FileHash -LiteralPath $panel).Hash
[void][IO.Directory]::CreateDirectory($startup)
$link = Join-Path $startup 'Win11 Kit - Desktop Panel.lnk'
$shell = New-Object -ComObject WScript.Shell
function Set-SampleLink([string]$Target, [string]$Arguments) {
    $item = $shell.CreateShortcut($link)
    $item.TargetPath = $Target
    $item.Arguments = $Arguments
    $item.Save()
}
$cache = Join-Path $local 'Pruva\1.4.0-0123456789ABCDEF\desktop-ui\bin\DesktopPanel.exe'
if (![Pruva.DesktopTools]::IsPanel($local,$panel) -or ![Pruva.DesktopTools]::IsPanel($local,$cache) -or
    [Pruva.DesktopTools]::IsPanel($local,$cache.Replace('Pruva','Pruva-other')) -or
    [Pruva.DesktopTools]::IsPanel($local,$cache.Replace('desktop-ui','another')) -or
    [Pruva.DesktopTools]::IsPanel($local,$cache.Replace('1.4.0-0123456789ABCDEF','user'))) {
    throw 'Window close allowed an unexpected executable or missed an owned panel'
}

Set-SampleLink $panel ''
if ($manager.Read()[0].Disable -ne 'DisablePanel') { throw 'Missed the independent panel link' }
Set-SampleLink $bar ''
Assert-BlockedAction 0 DisablePanel
Assert-BlockedAction 0 RemovePanel
Set-SampleLink $panel '--other'
Assert-BlockedAction 0 DisablePanel
if (!(Test-Path $link) -or (Test-Path $manager.Backup)) { throw 'Foreign login link modified' }
Set-SampleLink $panel ''
Assert-BlockedAction 2 DisablePanel
Assert-BlockedAction 2 ClosePanel
Assert-BlockedAction 3 ExitWindhawk
Assert-BlockedAction 4 StopBar
Assert-BlockedAction 4 None
if ($commands.Count -or $sample.Closed) { throw 'Action dispatched to the wrong application' }

$form = [Pruva.ToolsForm]::new($manager,[Func[string,bool]]{ param($message) $sample.Prompts++; return $sample.Confirm })
try {
    $form.StartPosition = 'Manual'
    $size = $form.ClientSize
    $form.FormBorderStyle = 'None'
    $form.ClientSize = $size
    $form.Location = [Drawing.Point]::new(-30000,-30000)
    $form.ShowInTaskbar = $false
    $form.Show()
    [Windows.Forms.Application]::DoEvents()
    $ui = $form.Controls
    $ui['installed'].PerformClick()
    if ($commands.Count -ne 1 -or $commands[0].FileName -ne 'ms-settings:appsfeatures' -or
        !$commands[0].UseShellExecute -or $sample.Prompts) { throw 'Unexpected installed apps shortcut' }
    $commands.Clear()
    if (!$ui['closeTool'].Visible -or !$ui['disable'].Visible -or $ui['remove'].Visible) {
        throw 'Unsafe running panel controls'
    }
    $ui['disable'].PerformClick()
    $ui['closeTool'].PerformClick()
    if ($sample.Prompts -ne 2 -or $sample.Closed -or !(Test-Path $link)) { throw 'Cancel did not prevent actions' }
    for ($i = 0; $i -lt 6; ++$i) {
        $row = $ui["tool$i"]
        if (!$row.AccessibleName) { throw 'Missing accessible status' }
        $row.PerformClick()
        [Windows.Forms.Application]::DoEvents()
        foreach ($c in $ui) {
            if ($c.Visible -and !$form.ClientRectangle.Contains($c.Bounds)) { throw "Clipped control $($c.Name)" }
        }
        if ($i -in 0,1,2) {
            $bitmap = [Drawing.Bitmap]::new($form.ClientSize.Width,$form.ClientSize.Height)
            try {
                $form.DrawToBitmap($bitmap,$form.ClientRectangle)
                $bitmap.Save((Join-Path $PSScriptRoot "..\tmp\PruvaTools$i.png"),[Drawing.Imaging.ImageFormat]::Png)
            } finally { $bitmap.Dispose() }
        }
        if ($i -eq 2 -and ($ui['closeTool'].Visible -or $ui['disable'].Visible)) { throw 'Unexpected Raycast action' }
        if ($i -eq 4 -and $ui['closeTool'].Visible) { throw 'Personal scripts must not be stopped' }
    }
    $ui['tool2'].PerformClick()
    $ui['remove'].PerformClick()
    $ui['tool3'].PerformClick()
    $ui['disable'].PerformClick()
    if ($commands.Count -ne 2 -or $commands[0].FileName -ne 'ms-settings:appsfeatures' -or
        $commands[1].FileName -ne 'ms-settings:startupapps' -or $sample.Prompts -ne 2) {
        throw 'Unexpected settings handoff'
    }
    $sample.Confirm = $true
    $ui['tool0'].PerformClick()
    $ui['disable'].PerformClick()
    if (!$ui['backups'].Visible -or $ui['disable'].Visible -or (Test-Path $link) -or
        !(Test-Path (Join-Path $manager.Backup 'Win11 Kit - Desktop Panel.lnk.bak'))) { throw 'Panel login backup failed' }
    Assert-BlockedAction 0 RemovePanel
    $ui['closeTool'].PerformClick()
    if ($sample.Closed -ne 1 -or $ui['closeTool'].Enabled) { throw 'Close request dispatched more than once' }
    $sample.Running = @('yasb','windhawk')
    Start-Sleep -Milliseconds 2000
    [Windows.Forms.Application]::DoEvents()
    if (!$ui['remove'].Visible -or !$ui['remove'].Enabled -or $ui['closeTool'].Visible) { throw 'Close not rechecked' }
    $sample.Confirm = $false
    $ui['remove'].PerformClick()
    if (!(Test-Path $panel)) { throw 'Unconfirmed removal' }
    $sample.Confirm = $true
    $ui['remove'].PerformClick()
    if ((Test-Path $panel) -or $ui['remove'].Visible -or [IO.File]::ReadAllText($pins) -ne 'fixture' -or
        (Get-FileHash -LiteralPath (Join-Path $manager.Backup 'DesktopPanel.exe.bak')).Hash -ne $panelHash) {
        throw 'Removal did not preserve user data and a backup'
    }
} finally { $form.Dispose() }

[IO.File]::WriteAllText($panel,'new')
Set-SampleLink $panel ''
Assert-BlockedAction 0 DisablePanel
if (!(Test-Path $link)) { throw 'Existing backup overwritten' }
[void]$manager.Execute(1,'StopBar')
[void]$manager.Execute(1,'DisableBar')
[void]$manager.Execute(5,'ExitWindhawk')
if ($commands.Count -ne 5 -or $commands[2].FileName -ne $cli -or $commands[2].Arguments -ne 'stop' -or
    $commands[3].FileName -ne $cli -or $commands[3].Arguments -ne 'disable-autostart' -or
    $commands[4].FileName -ne $windhawk -or $commands[4].Arguments -ne '-exit') { throw 'Unexpected desktop command' }
foreach ($cmd in $commands[2..4]) {
    if ($cmd.UseShellExecute -or !$cmd.CreateNoWindow -or $cmd.Verb) { throw 'Unsafe launch' }
}
$sample.Startup = "$bar --other"
Assert-BlockedAction 1 DisableBar
$sample.Running = @()
Assert-BlockedAction 1 StopBar
if ($commands.Count -ne 5) { throw 'Stale state allowed command execution' }
Write-Output 'PASS desktop tools, isolated actions, confirmation, login ownership, backup, status and Windows handoffs'

# Render only the view and option definitions. No launcher, worker or system actions.
param([switch]$Show, [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\tmp'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
[Windows.Forms.Application]::SetUnhandledExceptionMode('ThrowException')
$Kok = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$tokens = $null
$errors = $null
$ast = if ($PruvaData) {
    [Management.Automation.Language.Parser]::ParseInput([Pruva.Package]::Installer(), [ref]$tokens, [ref]$errors)
} else {
    [Management.Automation.Language.Parser]::ParseFile((Join-Path $Kok 'win11-kit.ps1'), [ref]$tokens, [ref]$errors)
}
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
$include = @('Read-Json','Get-Tanimlar','Set-UiBounds','New-UiFont','New-UiLabel','Fill-UiBox',
    'Draw-UiText','New-UiArtwork','Draw-AppMark','Paint-UiButton','New-UiButton','Update-UiCounts','Update-UiList','Show-UiPage',
    'New-LayoutCard','New-Sekme','Set-UiProgress','Show-UiProgress','Show-UiResult','New-InstallerView','Add-LogSatiri')
$functions = $ast.FindAll({ param($n)
    $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $include -contains $n.Name
}, $true)
if ($functions.Count -ne $include.Count) { throw 'Review the view function list.' }
foreach ($function in $functions) { . ([scriptblock]::Create($function.Extent.Text)) }
$Surum = '1.3.0'
$Sistem = [pscustomobject]@{
    Windows = 'Windows 11 Pro'; Islemci = 'AMD Ryzen 5 5500U'; Dizustu = $true
    RamGB = 32; DiskTuru = 'SSD'; BosGB = 36
}
$Tanim = Get-Tanimlar $Sistem
$Uygulamalar = @(Read-Json 'ayarlar\uygulamalar.json')
$Kaldirilacaklar = @(Read-Json 'ayarlar\kaldirilacaklar.json')
. New-InstallerView
if (!$form.ShowIcon -or !$form.Icon -or !$form.Text.StartsWith('Pruva')) { throw 'Missing Pruva branding' }
$form.Text = 'Pruva   |   Önizleme   |   Örnek veriler'
function Show-Sample {
    Show-UiProgress
    Set-UiProgress 58
    $etiketDurum.Text = 'Önizleme   /   Örnek işlem günlüğü. Bu ekranda bilgisayarında değişiklik yapılmaz.'
    $kutuLog.Clear()
    foreach ($section in $view.Pages) {
        Add-LogSatiri baslik "$($section.Title)   ·   $($section.Count) seçim"
        foreach ($choice in @($section.Boxes | Where-Object Checked | Select-Object -First 2)) {
            Add-LogSatiri tamam $choice.Tag.ad
        }
    }
    $kutuLog.SelectionStart = 0
    $kutuLog.ScrollToCaret()
    $btnKayit.AccessibleName = 'Geri dön'
    $btnKayit.Visible = $true
}
$btnBasla.Add_Click({ Show-Sample })
$btnKayit.Add_Click({
    $btnLayoutFolder.Visible = $false
    $recovery.Visible = $btnYeniden.Visible = $btnKayit.Visible = $panelIlerleme.Visible = $false
    $sekmeler.Visible = $btnBasla.Visible = $chkGeri.Visible = $summary.Visible = $true
})
function Save-View([string]$Name) {
    [Windows.Forms.Application]::DoEvents()
    $image = [Drawing.Bitmap]::new($form.ClientSize.Width, $form.ClientSize.Height)
    $g = [Drawing.Graphics]::FromImage($image)
    try {
        foreach ($part in $form.Controls) {
            if (!$part.Visible) { continue }
            $bitmap = [Drawing.Bitmap]::new($part.Width, $part.Height)
            try {
                $part.DrawToBitmap($bitmap, $part.ClientRectangle)
                $g.DrawImageUnscaled($bitmap, $part.Location)
            } finally { $bitmap.Dispose() }
        }
        $image.Save((Join-Path $OutputDirectory "$Name.png"), [Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose(); $image.Dispose() }
}
try {
    if ($Show) { [void]$form.ShowDialog(); return }
    [void][IO.Directory]::CreateDirectory($OutputDirectory)
    $form.StartPosition = 'Manual'
    $form.Location = [Drawing.Point]::new(-30000,-30000)
    $form.ShowInTaskbar = $false
    $form.Show()
    Save-View 'Installer'
    Write-Output "Scale $zoom, $($summary.Text)"
    if ($view.LayoutSelected -or !$view.LayoutCard.Visible -or $view.LayoutBoxes.Count -ne 2) { throw 'Desktop defaults' }
    $initial = @($view.Pages | ForEach-Object { $_.Count })
    $view.AddLayout.PerformClick()
    $view.AddLayout.PerformClick()
    if (!$view.LayoutSelected -or $view.Pages[0].Count -ne ($initial[0]+2)) { throw 'Additive desktop selection' }
    foreach ($index in 1..3) {
        if ($view.Pages[$index].Count -ne $initial[$index]) { throw 'Additive preset cleared another section' }
    }
    $chkGeri.Checked = $false
    $view.OnlyLayout.PerformClick()
    $chosen = @($view.Pages | ForEach-Object { $_.Boxes } | Where-Object Checked)
    if ($chosen.Count -ne 2 -or !$view.LayoutSelected -or $chkGeri.Checked -or
        ($chosen.Tag.ad -join ',') -ne 'Raycast,YASB') { throw 'Exclusive desktop selection' }
    $chkGeri.Checked = $true
    Save-View 'InstallerLayout'
    $search.Text = 'YASB'
    if ($view.LayoutCard.Visible -or !$view.LayoutBoxes[1].Visible) { throw 'Desktop search' }
    $search.Clear()
    $view.LayoutBoxes[0].Checked = $false
    if ($view.LayoutSelected) { throw 'Preset lost sync with app cards' }
    $view.AddLayout.PerformClick()
    $btnBasla.PerformClick()
    Show-UiResult @{ Bitti = $true; Iptal = $true }
    if ($btnLayoutFolder.Visible) { throw 'Launcher offered on cancel' }
    Set-UiProgress 100
    Show-UiResult @{ Bitti = $true; Iptal = $false; HataSayisi = 0; GeriYuklemeNoktasi = 'olusturuldu' }
    $previousSize = $form.Size
    $form.Size = $form.MinimumSize
    if ($PruvaData) {
        if ($btnLayoutFolder.Visible -or !$etiketDurum.Text.Contains('Pruva')) { throw 'Missing EXE layout guidance' }
    } elseif (!$btnLayoutFolder.Visible -or $btnLayoutFolder.Left -le $progressTitle.Right -or
        $btnLayoutFolder.Right -ge $percent.Left) { throw 'Missing or obscured manual layout step' }
    Save-View 'InstallerLayoutResult'
    $form.Size = $previousSize
    $btnKayit.PerformClick()
    foreach ($page in $view.Pages) { $page.Nav.PerformClick(); $recommended.PerformClick() }
    Write-Output 'PASS additive and exclusive layout, filters, manual launch and restore choice'
    foreach ($page in $view.Pages) {
        $page.Nav.PerformClick()
        $expected = @($page.Boxes | Where-Object { $_.Tag.secili }).Count
        if ($view.Active -ne $page -or $page.Count -ne $expected) { throw 'Initial state' }
        $clear.PerformClick()
        if ($page.Count -ne 0) { throw 'Clear' }
        $recommended.PerformClick()
        if ($page.Count -ne $expected) { throw 'Restore defaults' }
        Write-Output "PASS $($page.Title) restored $expected / $($page.Boxes.Count)"
    }
    $view.Pages[0].Nav.PerformClick()
    if ($view.LayoutSelected) { throw 'Preset still selected after reset' }
    $selected.PerformClick()
    if ($view.LayoutCard.Visible) { throw 'Preset inside selected filter' }
    $visible = @($KutuKur | Where-Object Visible)
    if ($visible.Count -ne $view.Active.Count -or @($visible | Where-Object { !$_.Checked }).Count) { throw 'Selected filter' }
    $visible[0].Checked = $false
    if ($visible[0].Visible) { throw 'Unchecked tile remained in selection' }
    $recommended.PerformClick()
    $selected.PerformClick()
    if (!$KutuKur[1].Visible) { throw 'Show all' }
    $search.Text = 'VC++'
    $matchesInView = @($KutuKur | Where-Object Visible)
    if ($matchesInView.Count -lt 2 -or $matchesInView[0].Top -ne $matchesInView[1].Top -or
        $matchesInView[0].Right -ge $matchesInView[1].Left) { throw 'App grid layout' }
    Save-View 'InstallerFilter'
    $search.Clear()
    $key = [Windows.Forms.KeyEventArgs]::new([Windows.Forms.Keys]'Control,F')
    $form.GetType().GetMethod('OnKeyDown', [Reflection.BindingFlags]'NonPublic,Instance').Invoke($form, @($key))
    if (!$key.SuppressKeyPress -or !$search.Focused) { throw 'Ctrl+F' }
    $KutuKur[0].Checked = !$KutuKur[0].Checked
    $search.Text = 'notepad++'
    if (@($KutuKur | Where-Object Visible).Count -ne 1 -or $empty.Visible) { throw 'Filter' }
    $search.Text = 'nothing-matches-42'
    if (!$empty.Visible) { throw 'Empty state' }
    $view.Pages[2].Nav.PerformClick()
    $form.Size = $form.MinimumSize
    if ($deviceInfo.Visible -and $deviceInfo.Top -lt $view.Pages[3].Nav.Bottom) { throw 'Sidebar overlap' }
    Save-View 'InstallerSmall'
    $view.Pages[0].Nav.PerformClick()
    Save-View 'InstallerCompact'
    if ($view.AddLayout.Right -gt $view.LayoutCard.Width -or $view.AddLayout.Bottom -gt $view.LayoutCard.Height) {
        throw 'Layout actions clipped'
    }
    if ($KutuKur[2].Top -le $KutuKur[0].Top -or $KutuKur[1].Left -le $KutuKur[0].Right) { throw 'Compact grid' }
    Write-Output 'PASS selected-only filter, long titles and compact grid'
    if ($KutuKur[0].Checked -eq $KutuKur[0].Tag.secili -or !$chkGeri.Checked) { throw 'Selection lost' }
    Write-Output 'PASS search, navigation, restore point default and independent selections'
    $btnBasla.PerformClick()
    if (!$kutuLog.Text.Contains($view.Pages[0].Title) -or $percent.Text -ne '58%') { throw 'Log or progress' }
    if (!$panelIlerleme.Visible -or $btnBasla.Visible -or $sekmeler.Visible) { throw 'Progress' }
    Set-UiProgress 100
    foreach ($outcome in 'olusturuldu','istenmedi','olusturulamadi','vazgecildi',$null) {
        $state = @{
            Bitti = $null -ne $outcome
            Iptal = $outcome -eq 'vazgecildi'
            HataSayisi = [int]($outcome -eq 'olusturulamadi')
        }
        if ($outcome) { $state.GeriYuklemeNoktasi = $outcome }
        Show-UiResult $state
        if ($btnLayoutFolder.Visible) { throw 'Launcher offered without desktop selection' }
        if (!$recovery.Visible -or !$recovery.Text) { throw "No recovery outcome for $outcome" }
        if ($recovery.Text.Contains('rstrui') -ne ($outcome -eq 'olusturuldu')) { throw "Recovery mismatch for $outcome" }
        if ($btnYeniden.Visible -ne ($state.Bitti -and !$state.Iptal)) { throw "Restart mismatch for $outcome" }
        if ($state.Iptal -and (!$recovery.Text.Contains('Sistem Koruması') -or !$etiketDurum.Text.Contains('başlatılmadı'))) {
            throw 'Cancellation does not describe the remaining change'
        }
        if (!$outcome -and !$recovery.Text.Contains('doğrulanamadı')) { throw 'Missing worker result' }
        if ($state.HataSayisi -and !$etiketDurum.Text.Contains('1 işlem')) { throw 'Missing error count' }
        if ($recovery.Left -lt $btnKayit.Right -or $recovery.Right -gt $btnKapat.Left -or
            $recovery.GetPreferredSize([Drawing.Size]::new($recovery.Width,0)).Height -gt $recovery.Height) {
            throw "Compact recovery text does not fit for $outcome"
        }
        if ($outcome -eq 'olusturuldu') { Save-View 'InstallerResult' }
    }
    Write-Output 'PASS recovery instructions, cancellation, missing result and compact layout'
    $btnKayit.PerformClick()
    if (!$sekmeler.Visible -or $panelIlerleme.Visible) { throw 'Back button' }
    Write-Output 'PASS Ctrl+F and sample progress without worker'
} finally { $form.Dispose() }

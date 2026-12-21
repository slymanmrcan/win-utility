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
    'New-LayoutCard','New-Sekme','Set-UiProgress','New-UiSelection','Show-UiReview','Show-UiChoices',
    'Show-UiProgress','Show-UiResult','New-InstallerView','Add-LogSatiri')
$functions = $ast.FindAll({ param($n)
    $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $include -contains $n.Name
}, $true)
if ($functions.Count -ne $include.Count) { throw 'Review the view function list.' }
foreach ($function in $functions) { . ([scriptblock]::Create($function.Extent.Text)) }
$Surum = '1.3.1'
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
        $key = $section.Key
        $items = $view.Pending.$key
        if (!$items.Count) { continue }
        Add-LogSatiri baslik "$($section.Title)   ·   $($items.Count) seçim"
        foreach ($choice in @($items | Select-Object -First 2)) {
            $name = if ($choice -is [string]) { $choice } else { $choice.ad }
            Add-LogSatiri tamam $name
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
    Show-UiChoices
})
function Assert-Review([switch]$AllPages) {
    if (!$view.Pending -or !$btnBasla.Visible -or $sekmeler.Visible -or $percent.Visible -or
        !$reviewList.Visible -or $kutuLog.Visible -or $form.CancelButton -ne $btnBack -or
        $btnBack.DialogResult -ne 'None') { throw 'Review controls' }
    $labels = @($reviewList.Controls | ForEach-Object { $_.Text })
    $count = 0
    $keys = 'Kur','Kaldir','Hiz','Temiz'
    foreach ($i in 0..3) {
        $section = $view.Pages[$i]
        $key = $keys[$i]
        $rows = $view.Pending.$key
        $expected = @($section.Boxes | Where-Object { $_.Checked -and ($AllPages -or $section -eq $view.Active) })
        if ($rows -isnot [array] -or $rows.Count -ne $expected.Count) { throw "Unexpected selection for $key" }
        if ($rows.Count) { $count += 1 + $rows.Count }
        for ($j = 0; $j -lt $rows.Count; $j++) {
            $record = $expected[$j].Tag
            if ($i -lt 2) {
                if (![object]::ReferenceEquals($rows[$j], $record)) { throw "Wrong record for $key" }
            } elseif ($rows[$j] -cne $record.ad) { throw "Wrong option name for $key" }
            if ($labels -cnotcontains "•   $($record.ad)") { throw "Review omitted $($record.ad)" }
        }
    }
    if ($labels.Count -ne $count -or $reviewList.HorizontalScroll.Visible) { throw 'Unexpected review rows or clipping' }
}
function Wait-StartButton {
    $deadline = [DateTime]::UtcNow.AddMilliseconds($reviewDelay.Interval + 2000)
    while (!$btnBasla.Enabled -and [DateTime]::UtcNow -lt $deadline) {
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 20
    }
    if (!$btnBasla.Enabled) { throw 'Start button did not become available' }
}
function Start-Sample {
    Wait-StartButton
    $btnBasla.PerformClick()
    if ($reviewList.Visible -or !$kutuLog.Visible) { throw 'Review did not switch to progress' }
}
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
    Write-Output "Scale $zoom, $($btnReview.AccessibleName), $($btnReviewAll.AccessibleName)"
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
    foreach ($index in 1..3) {
        if ($view.Pages[$index].Count -ne $initial[$index]) {
            throw "Desktop preset changed $($view.Pages[$index].Title) from $($initial[$index]) to $($view.Pages[$index].Count)"
        }
    }
    $chosen = @($view.Pages[0].Boxes | Where-Object Checked)
    if ($chosen.Count -ne 2 -or !$view.LayoutSelected -or $chkGeri.Checked -or
        ($chosen.Tag.ad -join ',') -ne 'Raycast,YASB') { throw 'Exclusive desktop selection' }
    $chkGeri.Checked = $true
    Save-View 'InstallerLayout'
    $btnReview.PerformClick()
    $btnBasla.PerformClick()
    if ($btnBasla.Enabled -or $percent.Visible) { throw 'Review click also triggered Start' }
    Assert-Review
    if (!$view.LayoutInRun -or $view.Pending.Kur.Count -ne 2) { throw 'Layout-only review' }
    $chkGeri.Checked = $false
    if ($view.Pending.GeriYukleme) { throw 'Restore toggle not reflected in review' }
    $chkGeri.Checked = $true
    Wait-StartButton
    Save-View 'InstallerReview'
    $form.GetType().GetMethod('ProcessDialogKey', [Reflection.BindingFlags]'NonPublic,Instance').Invoke(
        $form, @([Windows.Forms.Keys]::Escape)) | Out-Null
    if ($view.Pending -or !$sekmeler.Visible -or $btnBasla.Visible -or !$view.LayoutSelected) { throw 'Back lost selection' }
    $view.Pages[2].Nav.PerformClick()
    $btnReview.PerformClick()
    Assert-Review
    if ($view.LayoutInRun) { throw 'Unrelated layout in review' }
    $btnBack.PerformClick()
    $btnReviewAll.PerformClick()
    Assert-Review -AllPages
    if (!$view.LayoutInRun) { throw 'Layout omitted from all tabs' }
    Wait-StartButton
    Save-View 'InstallerReviewAll'
    $btnBack.PerformClick()
    $view.Pages[0].Nav.PerformClick()
    $search.Text = 'YASB'
    if ($view.LayoutCard.Visible -or !$view.LayoutBoxes[1].Visible) { throw 'Desktop search' }
    $search.Clear()
    $view.LayoutBoxes[0].Checked = $false
    if ($view.LayoutSelected) { throw 'Preset lost sync with app cards' }
    $view.AddLayout.PerformClick()
    $btnReview.PerformClick()
    Assert-Review
    Start-Sample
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
    Write-Output 'PASS isolated layout preset, review scopes, manual launch and restore choice'
    foreach ($page in $view.Pages) {
        $page.Nav.PerformClick()
        $expected = @($page.Boxes | Where-Object { $_.Tag.secili }).Count
        if ($view.Active -ne $page -or $page.Count -ne $expected) { throw 'Initial state' }
        $others = @($view.Pages | Where-Object { $_ -ne $page } | ForEach-Object { $_.Boxes })
        $before = $others.Checked -join ','
        $btnReview.PerformClick()
        Assert-Review
        $btnBack.PerformClick()
        $clear.PerformClick()
        if ($page.Count -ne 0 -or $btnReview.Enabled) { throw 'Clear' }
        $btnReview.PerformClick()
        if ($view.Pending) { throw 'Empty tab fell through to another section' }
        $page.Boxes[0].Checked = $true
        if ($page.Count -ne 1 -or !$btnReview.Enabled) { throw 'Single choice' }
        $btnReview.PerformClick()
        Assert-Review
        $btnBack.PerformClick()
        $recommended.PerformClick()
        if ($page.Count -ne $expected) { throw 'Restore defaults' }
        if (($others.Checked -join ',') -ne $before) { throw 'Changed another tab' }
        Write-Output "PASS $($page.Title) restored $expected / $($page.Boxes.Count)"
    }
    $view.Pages[0].Nav.PerformClick()
    if ($view.LayoutSelected) { throw 'Preset still selected after reset' }
    $search.Text = '7-Zip'
    $hidden = @($KutuKur | Where-Object { !$_.Visible -and $_.Checked })
    $clear.PerformClick()
    if (!$hidden.Count -or @($hidden | Where-Object { !$_.Checked }).Count) { throw 'Filtered clear changed hidden choices' }
    $hidden[0].Checked = $false
    $recommended.PerformClick()
    if ($hidden[0].Checked) { throw 'Filtered reset changed hidden choices' }
    $btnReview.PerformClick()
    Assert-Review
    $btnBack.PerformClick()
    if ($search.Text -ne '7-Zip') { throw 'Review lost search' }
    $search.Clear()
    $recommended.PerformClick()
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
    if ($btnKapat.Left -lt $chkGeri.Right -or $btnKapat.Right -gt $btnReviewAll.Left -or
        $btnReviewAll.Right -gt $btnReview.Left -or $btnReview.Right -gt $alt.Width) { throw 'Compact footer overlap' }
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
    $btnReview.PerformClick()
    Assert-Review
    Wait-StartButton
    Save-View 'InstallerReviewSmall'
    Start-Sample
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

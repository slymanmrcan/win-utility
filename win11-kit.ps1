<#
    Pruva - Windows 11 installer and maintenance tools (formerly Win11 Kit)

    Kullanım : Baslat.bat dosyasına çift tıkla (yönetici izni ister). Her şey pencereden yapılır.
    Listeler : ayarlar\uygulamalar.json      -> kurulacak programlar (winget)
               ayarlar\kaldirilacaklar.json  -> kaldırılacak Windows uygulamaları
    Geri alma: Win+R -> rstrui -> "Win11 Kit öncesi" geri yükleme noktası
    Kayıtlar : kayitlar\ klasörü

    Windows PowerShell 5.1 ile çalışır (Windows 10/11'de hazır gelir).

    Yapı: Pencere (WinForms) bu süreçte çalışır. "Başlat"a basılınca işler arka planda ayrı bir
    runspace'te ($IsciKodu) yapılır, pencere donmasın diye. İkisi $Sync tablosu üzerinden konuşur.
#>

$Surum = '1.4.0'
$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Show-Mesaj([string]$Metin, [string]$Tur = 'Information') {
    [void][System.Windows.Forms.MessageBox]::Show($Metin, 'Pruva',
        [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]$Tur)
}

# ------------------------------------------------------------------
#  Yönetici değilse kendini yönetici olarak (gizli konsolla) yeniden başlat
# ------------------------------------------------------------------
$kimlik = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -WindowStyle Hidden -ErrorAction Stop `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
    } catch {
        Show-Mesaj 'Yönetici izni verilmedi. Pruva, sistem ayarlarını değiştirebilmek için yönetici izni ister.' 'Warning'
    }
    exit
}

# The native host has no console and supplies the catalogs and icon from its own resources.
if ($PruvaData) {
    $Kok = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Pruva'
} else {
    Write-Host 'Pruva açılıyor. Bu siyah pencereyi kapatma, program da kapanır.'
    try {
        Add-Type -Namespace W11Kit -Name Konsol -ErrorAction Stop -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr hWnd, int nCmdShow);
'@
        [void][W11Kit.Konsol]::ShowWindow([W11Kit.Konsol]::GetConsoleWindow(), 0)
    } catch {}
    $Kok = $PSScriptRoot
    Get-ChildItem -Path $Kok -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
}

# ==================================================================
#  ORTAK KOD: hem pencere hem arka plan işçisi bunu yükler
# ==================================================================
$Ortak = {
    $Adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $Durum = @{
        Winget        = $null
        Hatalar       = (New-Object 'System.Collections.Generic.List[string]')
        YenidenBaslat = $false
        Log           = $null
        Degisen       = 0      # gerçekten değiştirilen ayar sayısı
        Ayni          = 0      # zaten istenen değerde olduğu için dokunulmayan ayar sayısı
        Sorun         = 0      # failed sub-steps of the current option (see Sorun)
    }

    # ---------- İlerleme / kayıt yazma ----------
    # Sadece kayıt dosyasına yazar (pencereye değil): eski/yeni değer satırları için
    function Kayit([string]$Satir) {
        if ($Durum.Log) { try { [IO.File]::AppendAllText($Durum.Log, "$Satir`r`n", [Text.Encoding]::UTF8) } catch {} }
    }
    function Yaz([string]$Tur, [string]$Metin) {
        $satir = switch ($Tur) {
            'baslik' { "`r`n==== $Metin ====" }
            'tamam'  { "  [OK]   $Metin" }
            'uyari'  { "  [!]    $Metin" }
            'hata'   { "  [HATA] $Metin" }
            default  { "         $Metin" }
        }
        Kayit $satir
        if ($Sync) { $Sync.Kuyruk.Enqueue([pscustomobject]@{ Tur = $Tur; Metin = $Metin }) }
    }
    function Baslik([string]$t) { Yaz 'baslik' $t }
    function Tamam([string]$t)  { Yaz 'tamam' $t }
    function Bilgi([string]$t)  { Yaz 'bilgi' $t }
    function Uyari([string]$t)  { Yaz 'uyari' $t }
    function Hata([string]$t)   { Yaz 'hata' $t; $Durum.Hatalar.Add($t) }
    # A sub-step failed: warn now; Invoke-Ayarlar and Invoke-Kaldirma then report the option as failed
    function Sorun([string]$t)  { Uyari $t; $Durum.Sorun = $Durum.Sorun + 1 }

    # Pencerenin üstündeki "şu an ne yapılıyor" yazısı ve ilerleme çubuğu
    function Adim([string]$t) {
        if ($Sync) {
            $Sync.Adim = $Sync.Adim + 1
            $Sync.Durum = "($($Sync.Adim)/$($Sync.Toplam))   $t"
        }
    }

    # Pencerede Evet/Hayır sorusu açar, cevabı bekler
    function Sor([string]$Soru) {
        if (-not $Sync) { return $false }
        $Sync.Cevap = $null
        $Sync.Soru = $Soru
        while ($null -eq $Sync.Cevap) { Start-Sleep -Milliseconds 200 }
        $c = [bool]$Sync.Cevap
        $Sync.Soru = $null
        return $c
    }

    # ---------- Sistem yardımcıları ----------
    # Kayıt defteri değerini okunur metne çevirir (karşılaştırma ve kayıt dosyası için)
    function Format-RegDeger($d) {
        if ($null -eq $d) { return '(boş)' }
        if ($d -is [byte[]]) { return (($d | ForEach-Object { '{0:X2}' -f $_ }) -join ' ') }
        if ($d -is [array]) { return ($d -join ' | ') }
        if ("$d" -eq '') { return '""' }
        return "$d"
    }

    # Önce mevcut değeri okur: aynıysa dokunmaz; farklıysa yazar ve eski değeri kayıt dosyasına not eder.
    # Kayıt dosyasındaki işaretler:  ~ değişti (eski -> yeni)   + önceden yoktu   = zaten böyleydi
    function Set-Reg {
        param([string]$Yol, [string]$Ad, $Deger, [string]$Tur = 'DWord')
        $varsayilan = ($Ad -eq '(default)')
        $gercekAd   = if ($varsayilan) { '' } else { $Ad }
        $gercekTur  = if ($varsayilan) { 'String' } else { $Tur }
        $yeni       = Format-RegDeger $Deger
        try {
            $vardi = $false; $eski = $null; $eskiTur = $null
            if (Test-Path -LiteralPath $Yol) {
                $anahtar = Get-Item -LiteralPath $Yol -ErrorAction Stop
                if ($anahtar.GetValueNames() -contains $gercekAd) {
                    $vardi   = $true
                    $eski    = $anahtar.GetValue($gercekAd, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    $eskiTur = "$($anahtar.GetValueKind($gercekAd))"
                }
            } else {
                # Not: var olan anahtarda New-Item -Force içini siler; buraya sadece anahtar yoksa gelinir
                New-Item -Path $Yol -Force -ErrorAction Stop | Out-Null
            }

            if ($vardi -and $eskiTur -eq $gercekTur -and (Format-RegDeger $eski) -eq $yeni) {
                $Durum.Ayni = $Durum.Ayni + 1
                Kayit "    =  $Yol\$Ad = $yeni  (zaten böyleydi, dokunulmadı)"
                return
            }

            if ($varsayilan) {
                Set-ItemProperty -LiteralPath $Yol -Name '(default)' -Value $Deger -ErrorAction Stop
            } else {
                New-ItemProperty -LiteralPath $Yol -Name $Ad -Value $Deger -PropertyType $Tur -Force -ErrorAction Stop | Out-Null
            }
            $Durum.Degisen = $Durum.Degisen + 1
            if ($vardi) {
                Kayit "    ~  $Yol\$Ad : $(Format-RegDeger $eski) [$eskiTur]  ->  $yeni [$gercekTur]"
            } else {
                Kayit "    +  $Yol\$Ad = $yeni [$gercekTur]  (önceden yoktu; geri almak için bu değeri sil)"
            }
        } catch {
            Sorun "Kayıt defterine yazılamadı: $Yol\$Ad ($($_.Exception.Message))"
        }
    }

    function Disable-Servis([string]$Ad) {
        $s = Get-Service -Name $Ad -ErrorAction SilentlyContinue
        if (-not $s) { Bilgi "$Ad servisi bu sistemde yok"; return }
        $eskiTur = "$($s.StartType)"
        $eskiDurum = "$($s.Status)"
        if ($eskiTur -eq 'Disabled' -and $eskiDurum -eq 'Stopped') {
            $Durum.Ayni = $Durum.Ayni + 1
            Kayit "    =  Servis $Ad zaten kapalı (dokunulmadı)"
            return
        }
        # Windows PowerShell 5.1 reports a delayed start as Automatic; only the registry tells them apart
        $gecikmeli = $false
        if ($eskiTur -eq 'Automatic') {
            try {
                $r = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$Ad" -ErrorAction Stop
                $gecikmeli = ($r.DelayedAutostart -eq 1)
            } catch {}
        }
        $eskiMetin = $eskiTur
        $geriAl = "Set-Service $Ad -StartupType $eskiTur"
        if ($gecikmeli) {
            $eskiMetin = 'Automatic (Delayed Start)'
            $geriAl = "sc.exe config $Ad start= delayed-auto"
        }
        if ($eskiDurum -eq 'Running') { $geriAl = "$geriAl; Start-Service $Ad" }

        # Disable first, then stop: stopping alone would not last
        $neden = ''
        try {
            Set-Service -Name $Ad -StartupType Disabled -ErrorAction Stop
            Stop-Service -Name $Ad -Force -ErrorAction Stop
        } catch {
            $neden = " ($($_.Exception.Message))"
        }

        # Log the state Windows reports now, not the state that was asked for
        $yeniTur = '?'; $yeniDurum = '?'
        $s = Get-Service -Name $Ad -ErrorAction SilentlyContinue
        if ($s) { $yeniTur = "$($s.StartType)"; $yeniDurum = "$($s.Status)" }
        if ($yeniTur -ne $eskiTur -or $yeniDurum -ne $eskiDurum) {
            $Durum.Degisen = $Durum.Degisen + 1
            Kayit "    ~  Servis $Ad : $eskiMetin / $eskiDurum  ->  $yeniTur / $yeniDurum  (geri almak için: $geriAl)"
        }
        if ($yeniTur -ne 'Disabled') {
            Sorun "$Ad servisi kapatılamadı$neden"
        } elseif ($yeniDurum -ne 'Stopped') {
            # The start type is what lasts: the service does not start again after a restart
            Uyari "$Ad servisi kapatıldı ama şu an durdurulamadı$neden; yeniden başlatınca çalışmaz."
        }
    }

    function Disable-Gorev([string]$TamYol) {
        $i = $TamYol.LastIndexOf('\')
        $klasor = $TamYol.Substring(0, $i + 1)
        $ad = $TamYol.Substring($i + 1)
        $g = Get-ScheduledTask -TaskPath $klasor -TaskName $ad -ErrorAction SilentlyContinue
        if (-not $g) { Kayit "    .  Görev bu sistemde yok: $TamYol"; return }
        if ("$($g.State)" -eq 'Disabled') {
            $Durum.Ayni = $Durum.Ayni + 1
            Kayit "    =  Görev $TamYol zaten kapalı (dokunulmadı)"
            return
        }
        try {
            Disable-ScheduledTask -TaskPath $klasor -TaskName $ad -ErrorAction Stop | Out-Null
            $Durum.Degisen = $Durum.Degisen + 1
            Kayit "    ~  Görev $TamYol : $($g.State)  ->  Disabled  (geri almak için: Enable-ScheduledTask -TaskPath '$klasor' -TaskName '$ad')"
        } catch {
            Sorun "Görev kapatılamadı: $TamYol ($($_.Exception.Message))"
        }
    }

    function Clear-Klasor([string]$Yol) {
        if (-not (Test-Path -LiteralPath $Yol)) { return }
        Get-ChildItem -LiteralPath $Yol -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }

    function Get-BosAlanGB {
        try { [math]::Round((Get-PSDrive -Name $env:SystemDrive.TrimEnd(':') -ErrorAction Stop).Free / 1GB, 1) } catch { 0 }
    }

    function Find-Winget {
        if ($Durum.Winget) { return $true }
        $k = Get-Command winget.exe -ErrorAction SilentlyContinue
        if ($k) { $Durum.Winget = $k.Source; return $true }
        $p = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($p) { $Durum.Winget = $p.FullName; return $true }
        Hata 'winget bulunamadı. Microsoft Store''dan "Uygulama Yükleyici" (App Installer) uygulamasını güncelle, sonra tekrar çalıştır.'
        Start-Process 'ms-windows-store://pdp/?productid=9NBLGGH4NNS1' -ErrorAction SilentlyContinue
        return $false
    }

    # winget çıkış kodunu (onaltılık) sonuca çevirir
    function Get-WingetSonuc([int]$Kod) {
        $hex = '{0:X8}' -f $Kod
        switch ($hex) {
            '00000000' { 'tamam' }
            '8A15002B' { 'zaten' }    # güncelleme yok
            '8A15004F' { 'zaten' }    # kurulu sürüm daha yeni
            '8A150061' { 'zaten' }    # paket zaten kurulu
            '8A15010D' { 'zaten' }    # kurulum: zaten kurulu
            '8A150109' { 'yeniden' }  # bitmesi için yeniden başlatma gerekli
            '8A15010A' { 'yeniden' }  # kurulum için yeniden başlatma gerekli
            '8A150014' { 'yok' }      # kaldırılacak paket bulunamadı
            default    { "hata (kod 0x$hex)" }
        }
    }

    # DISM exit code: 0 success, 3010 success that needs a restart, anything else an error
    function Get-DismSonuc([int]$Kod) {
        if ($Kod -eq 0)    { return 'tamam' }
        if ($Kod -eq 3010) { return 'yeniden' }
        return "hata (kod 0x$('{0:X8}' -f $Kod))"
    }

    function Get-SistemBilgisi {
        $b = [ordered]@{ Islemci = '?'; RamGB = '?'; Windows = '?'; Dizustu = $false; DiskTuru = 'bilinmiyor'; BosGB = 0 }
        try { $b.Islemci = (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name.Trim() } catch {}
        try { $b.RamGB = [math]::Round((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB) } catch {}
        try {
            $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
            $dv = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).DisplayVersion
            $b.Windows = ($os.Caption -replace '^Microsoft\s+', '') + " $dv"
        } catch {}
        $b.Dizustu = [bool](Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
        try {
            $no = (Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':') -ErrorAction Stop).DiskNumber
            $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.DeviceId -eq "$no" } | Select-Object -First 1
            if ($pd -and ("$($pd.MediaType)" -in @('HDD', 'SSD'))) { $b.DiskTuru = "$($pd.MediaType)" }
        } catch {}
        $b.BosGB = Get-BosAlanGB
        [pscustomobject]$b
    }

    # ---------- Hızlandırma ve temizlik tanımları ----------
    function Get-Tanimlar($Sistem) {
        $HDD = ($Sistem.DiskTuru -eq 'HDD')

        $hiz = @(
            [pscustomobject]@{
                ad = 'Güç planını Yüksek Performans yap'; secili = (-not $Sistem.Dizustu)
                not = 'işlemci hep tam hızda; dizüstüde pil daha çabuk biter'
                islem = {
                    $planAdi = 'Win11 Kit Performans'
                    $onceki = (powercfg /getactivescheme | Out-String).Trim()
                    Kayit "    ~  Önceki etkin güç planı: $onceki  (geri almak için: powercfg /setactive <o satırdaki GUID>)"
                    $liste = powercfg /list | Out-String
                    $m = [regex]::Match($liste, '([0-9a-fA-F-]{36})\s+\(' + [regex]::Escape($planAdi) + '\)')
                    if ($m.Success) { powercfg /setactive $m.Groups[1].Value; return }
                    # Önce "Nihai Performans", olmazsa "Yüksek Performans" planından kopya oluştur
                    foreach ($taban in 'e9a42b02-d5df-448d-aa00-03f14749eb61', '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') {
                        $cikti = powercfg /duplicatescheme $taban 2>$null | Out-String
                        $g = [regex]::Match($cikti, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
                        if ($g.Success) {
                            powercfg /changename $g.Value $planAdi | Out-Null
                            powercfg /setactive $g.Value
                            if ($LASTEXITCODE -eq 0) { return }
                        }
                    }
                    throw 'Bu bilgisayar yüksek performans planına izin vermiyor (Modern Standby cihaz).'
                }
            }
            [pscustomobject]@{
                ad = 'Görsel efektleri azalt'; secili = $false
                not = 'animasyon, şeffaflık ve gölgeler kapanır; yazılar net kalır'
                islem = {
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 3
                    Set-Reg 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) 'Binary'
                    Set-Reg 'HKCU:\Control Panel\Desktop' 'FontSmoothing' '2' 'String'
                    Set-Reg 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '200' 'String'
                    Set-Reg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' 'String'
                    Set-Reg $Adv 'TaskbarAnimations' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\DWM' 'EnableAeroPeek' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0
                }
            }
            [pscustomobject]@{
                ad = 'Oyun Modu açık, arka plan oyun kaydı (Game DVR) kapalı'; secili = $false
                not = 'oyunda FPS kaybını azaltır'
                islem = {
                    Set-Reg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
                    Set-Reg 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1
                    Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
                }
            }
            [pscustomobject]@{
                ad = 'Mağaza uygulamalarının arka planda çalışmasını kapat'; secili = $false
                not = 'RAM ve işlemci boşa gitmez; Telefon Bağlantısı bildirimleri gelmeyebilir'
                islem = {
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BackgroundAppGlobalToggle' 0
                }
            }
            [pscustomobject]@{
                ad = 'Edge''in arka planda çalışmasını kapat'; secili = $true
                not = 'Edge kalır, sadece kapalıyken RAM yemez; Edge''de "kuruluşunuz yönetiyor" yazısı çıkar, normal'
                islem = {
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0
                }
            }
            [pscustomobject]@{
                ad = 'Telemetri / veri toplamayı kapat'; secili = $true
                not = 'arka planda çalışan izleme servisleri ve zamanlanmış görevler'
                islem = {
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 0
                    Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' 'AllowTelemetry' 0
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'PublishUserActivities' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' 0
                    Disable-Servis 'DiagTrack'
                    Disable-Servis 'dmwappushservice'
                    $gorevler = @(
                        '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
                        '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
                        '\Microsoft\Windows\Autochk\Proxy',
                        '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
                        '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
                        '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector'
                    )
                    foreach ($g in $gorevler) { Disable-Gorev $g }
                }
            }
            [pscustomobject]@{
                ad = 'Reklamları, önerileri ve kendiliğinden uygulama yüklemeyi kapat'; secili = $true
                not = 'Başlat menüsü önerileri, Candy Crush gibi uygulamaların geri gelmesi'
                islem = {
                    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
                    foreach ($n in 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'PreInstalledAppsEverEnabled',
                                   'SilentInstalledAppsEnabled', 'SoftLandingEnabled', 'SystemPaneSuggestionsEnabled',
                                   'SubscribedContentEnabled', 'SubscribedContent-310093Enabled', 'SubscribedContent-338388Enabled',
                                   'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled',
                                   'SubscribedContent-353696Enabled', 'SubscribedContent-353698Enabled') {
                        Set-Reg $cdm $n 0
                    }
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
                    Set-Reg $Adv 'Start_IrisRecommendations' 0
                    Set-Reg $Adv 'ShowSyncProviderNotifications' 0
                }
            }
            [pscustomobject]@{
                ad = 'Başlat aramasında Bing / web sonuçlarını kapat'; secili = $true
                not = 'arama daha hızlı açılır, sadece bilgisayarındakini bulur'
                islem = {
                    Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 0
                }
            }
            [pscustomobject]@{
                ad = 'Widget''ları (haber paneli) kapat'; secili = $true; not = ''
                islem = { Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0 }
            }
            [pscustomobject]@{
                ad = 'Copilot ve Recall''u kapat'; secili = $true; not = ''
                islem = {
                    Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
                    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
                    Set-Reg $Adv 'ShowCopilotButton' 0
                }
            }
            [pscustomobject]@{
                ad = 'Güncellemeleri başka PC''lere internetten dağıtmayı kapat'; secili = $true
                not = 'oyun oynarken internet ve disk boşa gitmez'
                islem = { Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0 }
            }
            [pscustomobject]@{
                ad = 'Hazırda bekletmeyi kapat'; secili = (-not $Sistem.Dizustu)
                not = 'diskte RAM kadar yer açar; Hızlı Başlatma da kapanır'
                islem = {
                    $h = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HibernateEnabled
                    if ($h -eq 0) { $Durum.Ayni = $Durum.Ayni + 1; Kayit '    =  Hazırda bekletme zaten kapalı (dokunulmadı)'; return }
                    powercfg /hibernate off
                    if ($LASTEXITCODE -ne 0) { throw 'powercfg başarısız' }
                    $Durum.Degisen = $Durum.Degisen + 1
                    Kayit "    ~  Hazırda bekletme: açık (HibernateEnabled=$h)  ->  kapalı  (geri almak için: powercfg /hibernate on)"
                }
            }
            [pscustomobject]@{
                ad = 'SysMain servisini kapat'; secili = $HDD
                not = 'HDD''de "disk %100" sorununu azaltır; SSD''de gerek yok'
                islem = { Disable-Servis 'SysMain' }
            }
            [pscustomobject]@{
                ad = 'Windows Arama dizinlemesini kapat'; secili = $false
                not = 'HDD''de diski rahatlatır; dosya aramayı Everything ile yaparsın'
                islem = { Disable-Servis 'WSearch' }
            }
            [pscustomobject]@{
                ad = 'Fare hızlandırmasını kapat'; secili = $false
                not = 'oyunlarda nişan daha tutarlı olur'
                islem = {
                    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' '0' 'String'
                    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseThreshold1' '0' 'String'
                    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseThreshold2' '0' 'String'
                }
            }
            [pscustomobject]@{
                ad = 'Dosya uzantılarını göster, Gezgin "Bu Bilgisayar"da açılsın'; secili = $true; not = ''
                islem = {
                    Set-Reg $Adv 'HideFileExt' 0
                    Set-Reg $Adv 'LaunchTo' 1
                }
            }
            [pscustomobject]@{
                ad = 'Eski (Win10 tarzı) sağ tık menüsü'; secili = $false
                not = '"Daha fazla seçenek göster" adımı kalkar'
                islem = { Set-Reg 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' '(default)' '' }
            }
            [pscustomobject]@{
                ad = 'Görev çubuğunu sadeleştir'; secili = $false
                not = 'arama kutusu simgeye döner, Görev Görünümü düğmesi gizlenir'
                islem = {
                    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 1
                    Set-Reg $Adv 'ShowTaskViewButton' 0
                }
            }
        )

        $tem = @(
            [pscustomobject]@{
                ad = 'Kurulu tüm programları güncelle (winget)'; secili = $false
                not = 'internet hızına göre uzun sürebilir'
                islem = {
                    if (-not (Find-Winget)) { return }
                    & $Durum.Winget upgrade --all --silent --accept-package-agreements --accept-source-agreements | Out-Null
                    $s = Get-WingetSonuc $LASTEXITCODE
                    if ($s -eq 'yeniden') { $Durum.YenidenBaslat = $true }
                    elseif ($s -notin @('tamam', 'zaten')) { throw "bazı güncellemeler yapılamadı: $s" }
                }
            }
            [pscustomobject]@{
                ad = 'Geçici dosyaları sil'; secili = $true
                not = 'Temp klasörleri; açık programların dosyalarına dokunmaz'
                islem = {
                    Clear-Klasor $env:TEMP
                    Clear-Klasor "$env:SystemRoot\Temp"
                    Clear-Klasor "$env:LOCALAPPDATA\CrashDumps"
                }
            }
            [pscustomobject]@{
                ad = 'Windows Update önbelleğini temizle'; secili = $true
                not = 'inmiş eski güncelleme dosyaları; gerekirse yeniden iner'
                islem = {
                    Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
                    Clear-Klasor "$env:SystemRoot\SoftwareDistribution\Download"
                    Start-Service -Name wuauserv, bits -ErrorAction SilentlyContinue
                    if (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue) {
                        Delete-DeliveryOptimizationCache -Force -ErrorAction SilentlyContinue | Out-Null
                    }
                }
            }
            [pscustomobject]@{
                ad = 'Geri Dönüşüm Kutusunu boşalt'; secili = $false
                not = 'içindekiler KALICI olarak silinir'
                islem = { Clear-RecycleBin -Force -ErrorAction SilentlyContinue }
            }
            [pscustomobject]@{
                ad = 'Windows bileşen deposunu küçült (DISM)'; secili = $false
                not = 'eski güncelleme kalıntıları; 5-20 dk sürebilir'
                islem = {
                    Dism.exe /Online /Cleanup-Image /StartComponentCleanup | Out-Null
                    $s = Get-DismSonuc $LASTEXITCODE
                    if ($s -eq 'yeniden') { $Durum.YenidenBaslat = $true }
                    elseif ($s -ne 'tamam') { throw "DISM $s; ayrıntı: $env:SystemRoot\Logs\DISM\dism.log" }
                }
            }
            [pscustomobject]@{
                ad = 'Bozuk sistem dosyalarını onar (DISM + SFC)'; secili = $false
                not = 'garip hatalar / çökmeler varsa; 15-30 dk sürebilir'
                islem = {
                    Dism.exe /Online /Cleanup-Image /RestoreHealth | Out-Null
                    $dism = Get-DismSonuc $LASTEXITCODE
                    if ($dism -eq 'yeniden') { $Durum.YenidenBaslat = $true }
                    # SFC runs even if DISM failed: it can still repair from the local component store
                    sfc.exe /scannow | Out-Null
                    $sfc = $LASTEXITCODE
                    $sorunlar = @()
                    if ($dism -notin @('tamam', 'yeniden')) { $sorunlar += "DISM $dism; ayrıntı: $env:SystemRoot\Logs\DISM\dism.log" }
                    # Only 0 is documented as success; other SFC codes are not, so they are reported
                    if ($sfc -ne 0) { $sorunlar += "SFC kodu $sfc; ayrıntı: $env:SystemRoot\Logs\CBS\CBS.log" }
                    if ($sorunlar.Count) { throw ($sorunlar -join ' | ') }
                }
            }
            [pscustomobject]@{
                ad = 'Bitince Görev Yöneticisi''nde "Başlangıç" sekmesini aç'; secili = $true
                not = 'açılışta gereksiz çalışan programları oradan kapatırsın'
                islem = { Start-Process taskmgr.exe -ArgumentList '/0', '/startup' }
            }
        )

        @{ Hizlandirma = $hiz; Temizlik = $tem }
    }

    # ---------- Asıl işler (arka plan işçisi çağırır) ----------
    # Highest restore point sequence number Windows lists; 0 if none can be read
    function Get-SonGeriYuklemeNo {
        $no = [uint32]0
        foreach ($n in @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue)) {
            if ($n -and [uint32]$n.SequenceNumber -gt $no) { $no = [uint32]$n.SequenceNumber }
        }
        return $no
    }

    # Creates the "Win11 Kit öncesi" restore point before any other change. Returns $true to go
    # on with the run, $false if the user cancelled. Sets $Sync.GeriYuklemeNoktasi to
    # olusturuldu, olusturulamadi or vazgecildi (see docs/system.md, "Restore point").
    # SystemRestorePointCreationFrequency is 0 only during this step; afterwards it gets its
    # original data and kind back, or is deleted if it did not exist. It bypasses Set-Reg so the
    # summary does not count it as a setting.
    function New-GeriYuklemeNoktasi {
        Baslik 'Geri yükleme noktası'
        Adim 'Geri yükleme noktası oluşturuluyor (1-2 dk sürebilir)...'
        $anahtar = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
        $ad      = 'SystemRestorePointCreationFrequency'
        $tam     = "$anahtar\$ad"

        # Read the value, its kind and System Protection's last state before changing anything
        $okundu = $false; $vardi = $false; $eski = $null; $eskiTur = $null; $korumaOnce = $null
        try {
            if (Test-Path -LiteralPath $anahtar) {
                $k = Get-Item -LiteralPath $anahtar -ErrorAction Stop
                $adlar = @($k.GetValueNames())
                if ($adlar -contains $ad) {
                    $vardi   = $true
                    $eski    = $k.GetValue($ad, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    $eskiTur = "$($k.GetValueKind($ad))"
                }
                if ($adlar -contains 'RPSessionInterval') { $korumaOnce = "$($k.GetValue('RPSessionInterval'))" }
            }
            $okundu = $true
        } catch {
            Uyari "$tam okunamadı, 24 saat sınırına dokunulmayacak ($($_.Exception.Message))"
        }
        $onceMetin  = if ($vardi) { "$(Format-RegDeger $eski) [$eskiTur]" } else { 'yoktu' }
        $zatenSifir = ($vardi -and $eskiTur -eq 'DWord' -and "$eski" -eq '0')
        if ($korumaOnce) { Kayit "         Sistem Koruması önceden: RPSessionInterval = $korumaOnce (genelde 1 = açık, 0 = kapalı)" }

        $olustu = $false; $hataMetni = $null; $korumaAcik = $false; $yazildi = $false
        try {
            Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
            $korumaAcik = $true
            $onceki = Get-SonGeriYuklemeNo

            # Windows allows one point per 24 hours by default; lift the limit for this step only
            if ($zatenSifir) {
                Kayit "    =  $tam = 0 [DWord]  (zaten böyleydi, dokunulmadı)"
            } elseif ($okundu) {
                try {
                    New-ItemProperty -LiteralPath $anahtar -Name $ad -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
                    $yazildi = $true
                    if ($vardi) { Kayit "    ~  $tam : $onceMetin  ->  0 [DWord]  (geçici; bu adım bitince eski haline döner)" }
                    else        { Kayit "    +  $tam = 0 [DWord]  (geçici; önceden yoktu, bu adım bitince silinir)" }
                } catch {
                    Uyari "24 saat sınırı kaldırılamadı: $tam ($($_.Exception.Message)). Yine de deneniyor."
                }
            }

            $uyarilar = $null
            Checkpoint-Computer -Description 'Win11 Kit öncesi' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable uyarilar
            $uyarilar = @($uyarilar | Where-Object { $_ })
            # Count the point only if Checkpoint-Computer gave no warning and Windows lists a new
            # one: the 24-hour refusal can arrive as a warning, which -ErrorAction Stop does not catch
            if ($uyarilar.Count) {
                $hataMetni = "$($uyarilar[0].Message)"
            } elseif ((Get-SonGeriYuklemeNo) -gt $onceki) {
                $olustu = $true
            } else {
                $hataMetni = 'Windows yeni bir geri yükleme noktası listelemiyor.'
            }
        } catch {
            $hataMetni = $_.Exception.Message
        } finally {
            # Put the value back exactly as it was before the user is asked anything
            if ($yazildi) {
                try {
                    if ($vardi) {
                        New-ItemProperty -LiteralPath $anahtar -Name $ad -Value $eski -PropertyType $eskiTur -Force -ErrorAction Stop | Out-Null
                    } else {
                        Remove-ItemProperty -LiteralPath $anahtar -Name $ad -ErrorAction Stop
                    }
                    Kayit "         $tam eski haline döndü ($onceMetin)"
                } catch {
                    Uyari "$tam eski haline döndürülemedi ($($_.Exception.Message)). Önceki hali: $onceMetin"
                }
            }
        }

        if ($olustu) {
            Tamam 'Geri yükleme noktası oluşturuldu'
            if ($Sync) { $Sync.GeriYuklemeNoktasi = 'olusturuldu' }
            return $true
        }
        Uyari "Geri yükleme noktası oluşturulamadı: $hataMetni"
        if (Sor "Geri yükleme noktası oluşturulamadı:`n$hataMetni`n`nGeri dönüş noktası olmadan yine de devam edilsin mi?") {
            Bilgi 'Geri yükleme noktası olmadan devam ediliyor'
            if ($Sync) { $Sync.GeriYuklemeNoktasi = 'olusturulamadi' }
            return $true
        }
        Uyari 'Vazgeçildi; seçilen işlemlerin hiçbiri yapılmadı.'
        if ($korumaAcik -and $korumaOnce -ne '1') {
            Uyari "Sistem Koruması ($env:SystemDrive) bu adımda açılmış olabilir; açık bırakıldı."
        }
        if ($Sync) { $Sync.GeriYuklemeNoktasi = 'vazgecildi' }
        return $false
    }

    function Disable-GameBarUyarisi {
        # Game Bar kaldırılınca oyun açarken çıkan "ms-gamingoverlay bağlantısı için uygulama gerekiyor"
        # penceresini engeller: bu adresleri hiçbir şey yapmayan systray.exe'ye yönlendirir.
        Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
        $bos = "`"$env:SystemRoot\System32\systray.exe`""
        foreach ($p in 'ms-gamebar', 'ms-gamebarservices', 'ms-gamingoverlay') {
            $k = "HKLM:\SOFTWARE\Classes\$p"
            Set-Reg $k '(default)' "URL:$p"
            Set-Reg $k 'URL Protocol' '' 'String'
            Set-Reg $k 'NoOpenWith' '' 'String'
            Set-Reg "$k\shell\open\command" '(default)' $bos
        }
    }

    function Invoke-Kaldirma([object[]]$Secilenler) {
        Baslik 'Gereksiz uygulamalar kaldırılıyor'
        if ($Sync) { $Sync.Durum = 'Kurulu uygulamalar okunuyor...' }
        $kurulu = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue)
        $hazir  = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)

        foreach ($o in $Secilenler) {
            Adim "$($o.ad) kaldırılıyor..."
            $bulundu = $false
            $sorun = $false
            $Durum.Sorun = 0
            foreach ($desen in @($o.paketler)) {
                if (-not $desen) { continue }
                foreach ($p in @($kurulu | Where-Object { $_.Name -like $desen } | Sort-Object PackageFullName -Unique)) {
                    $bulundu = $true
                    try {
                        Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop
                    } catch {
                        try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop }
                        catch { $sorun = $true; Uyari "$($p.Name) kaldırılamadı: $($_.Exception.Message)" }
                    }
                }
                # Yeni kullanıcı hesaplarında tekrar gelmesin
                foreach ($p in @($hazir | Where-Object { $_.DisplayName -like $desen })) {
                    $bulundu = $true
                    Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction SilentlyContinue | Out-Null
                }
            }
            foreach ($id in @($o.winget_kaldir)) {
                if (-not $id) { continue }
                if (-not (Find-Winget)) { $sorun = $true; continue }
                & $Durum.Winget uninstall --id $id --exact --silent --accept-source-agreements | Out-Null
                $s = Get-WingetSonuc $LASTEXITCODE
                if ($s -in @('tamam', 'yeniden')) { $bulundu = $true }
                elseif ($s -ne 'yok') { $sorun = $true; Uyari "$id kaldırılamadı: $s" }
            }

            if (@($o.paketler) -contains 'Microsoft.XboxGamingOverlay') { Disable-GameBarUyarisi }
            if ($Durum.Sorun -gt 0) { $sorun = $true }

            if ($sorun)       { Hata "$($o.ad): tamamen kaldırılamadı" }
            elseif ($bulundu) { Tamam "$($o.ad) kaldırıldı" }
            else              { Bilgi "$($o.ad): zaten yok" }
        }
    }

    function Invoke-Ayarlar([string]$Bolum, [object[]]$Secilenler) {
        Baslik $Bolum
        foreach ($o in $Secilenler) {
            Adim "$($o.ad)..."
            $Durum.Sorun = 0
            try {
                & $o.islem | Out-Null
                if ($Durum.Sorun -gt 0) { Hata "$($o.ad): $($Durum.Sorun) adım yapılamadı (uyarılara bak)" }
                else { Tamam $o.ad }
            } catch {
                Hata "$($o.ad): $($_.Exception.Message)"
            }
        }
    }

    function Invoke-Kurulum([object[]]$Liste) {
        Baslik 'Uygulamalar kuruluyor'
        if (-not (Find-Winget)) { return }
        foreach ($k in $Liste) {
            Adim "$($k.Etiket) kuruluyor (internet hızına göre birkaç dakika sürebilir)..."
            # The Raycast product is published in the Microsoft Store catalog.
            $source = if ($k.Id -eq '9PFXXSHC64H3') { 'msstore' } else { 'winget' }
            & $Durum.Winget install --id $k.Id --exact --silent --accept-package-agreements --accept-source-agreements --source $source | Out-Null
            $s = Get-WingetSonuc $LASTEXITCODE
            switch ($s) {
                'tamam'   { Tamam "$($k.Etiket) kuruldu" }
                'zaten'   { Tamam "$($k.Etiket) zaten kurulu" }
                'yeniden' { Tamam "$($k.Etiket) kuruldu (yeniden başlatınca tamamlanır)"; $Durum.YenidenBaslat = $true }
                default   {
                    Hata "$($k.Etiket) kurulamadı: $s"
                    if ($source -eq 'msstore') { Uyari "Microsoft Store üzerinden tekrar dene: https://apps.microsoft.com/detail/$($k.Id)" }
                }
            }
        }
    }
}

# ==================================================================
#  ARKA PLAN İŞÇİSİ: ayrı runspace'te çalışır, pencere donmaz
# ==================================================================
$IsciKodu = {
    param($OrtakMetin, $Secim, $Sync, $Sistem)
    try {
        . ([scriptblock]::Create($OrtakMetin))
        $Durum.Log = $Secim.Log

        $tanim     = Get-Tanimlar $Sistem
        $secHiz    = @($tanim.Hizlandirma | Where-Object { $Secim.Hiz -contains $_.ad })
        $secTemiz  = @($tanim.Temizlik    | Where-Object { $Secim.Temiz -contains $_.ad })
        $secKaldir = @($Secim.Kaldir)
        $kurulacak = @(foreach ($o in @($Secim.Kur)) {
            $idler = @(@($o.winget) | Where-Object { $_ })
            foreach ($id in $idler) {
                $etiket = if ($idler.Count -gt 1) { "$($o.ad) - $id" } else { "$($o.ad)" }
                [pscustomobject]@{ Etiket = $etiket; Id = $id }
            }
        })
        $Sync.Toplam = [int][bool]$Secim.GeriYukleme + $secKaldir.Count + $secHiz.Count + $kurulacak.Count + $secTemiz.Count

        Baslik "Pruva $(Get-Date -Format 'dd.MM.yyyy HH:mm')"
        Bilgi "$($Sistem.Islemci) | RAM $($Sistem.RamGB) GB | Disk $($Sistem.DiskTuru) | $($Sistem.Windows)"
        Kayit "         Bilgisayar: $env:COMPUTERNAME"
        Kayit '         Ayar satırları:  ~ değişti (eski -> yeni)   + önceden yoktu   = zaten böyleydi, dokunulmadı'

        if (-not $Secim.GeriYukleme) { $Sync.GeriYuklemeNoktasi = 'istenmedi' }
        if ($Secim.GeriYukleme -and -not (New-GeriYuklemeNoktasi)) { $Sync.Iptal = $true; return }

        if ($secKaldir.Count) { Invoke-Kaldirma $secKaldir }
        if ($secHiz.Count)    { Invoke-Ayarlar 'Hızlandırma ayarları' $secHiz }
        if ($kurulacak.Count) { Invoke-Kurulum $kurulacak }
        if ($secTemiz.Count) {
            $once = Get-BosAlanGB
            Invoke-Ayarlar 'Temizlik ve bakım' $secTemiz
            $kazanc = [math]::Round((Get-BosAlanGB) - $once, 1)
            if ($kazanc -gt 0) { Tamam "Temizlikle yaklaşık $kazanc GB yer açıldı" }
        }

        Baslik 'Özet'
        if ($Durum.Hatalar.Count -eq 0) {
            Tamam 'Her şey sorunsuz tamamlandı.'
        } else {
            Uyari "$($Durum.Hatalar.Count) işlem tam yapılamadı:"
            foreach ($h in $Durum.Hatalar) { Yaz 'hata' $h }
        }
        if ($Durum.YenidenBaslat) { Uyari 'Bazı işlemler yeniden başlatınca tamamlanacak.' }
        if (($Durum.Degisen + $Durum.Ayni) -gt 0) {
            Bilgi "$($Durum.Degisen) ayar değiştirildi, $($Durum.Ayni) ayar zaten istenen haldeydi. Eski değerler kayıt dosyasında."
        }
        Bilgi 'Değişikliklerin tam oturması için bilgisayarı yeniden başlat.'
        if ($Sync.GeriYuklemeNoktasi -eq 'olusturuldu') {
            Bilgi 'Geri almak için: Win+R -> rstrui -> "Win11 Kit öncesi" noktasını seç.'
        } else {
            Bilgi 'Bu çalıştırmada geri yükleme noktası yok. Ayarları kayıt dosyasındaki eski değerlerle tek tek geri alabilirsin.'
        }
    } catch {
        $mesaj = "Beklenmeyen hata: $($_.Exception.Message)"
        if (Get-Command Hata -ErrorAction SilentlyContinue) { Hata $mesaj }
        else { $Sync.Kuyruk.Enqueue([pscustomobject]@{ Tur = 'hata'; Metin = $mesaj }) }
    } finally {
        if ($Durum) {
            $Sync.HataSayisi = $Durum.Hatalar.Count
            $Sync.YenidenBaslat = $Durum.YenidenBaslat
        } else {
            $Sync.HataSayisi = 1
        }
        $Sync.Adim = $Sync.Toplam
        $Sync.Bitti = $true
    }
}

# ==================================================================
#  PENCERE
# ==================================================================
function Read-Json([string]$Dosya) {
    $yol = Join-Path $Kok $Dosya
    try {
        # PS 5.1'de ConvertFrom-Json'u boru (|) ile kullanmak diziyi tek nesne yapıyor, o yüzden -InputObject
        $metin = if ($PruvaData) { $PruvaData[$Dosya] } else {
            Get-Content -LiteralPath $yol -Raw -Encoding UTF8 -ErrorAction Stop
        }
        return (ConvertFrom-Json -InputObject $metin -ErrorAction Stop)
    } catch {
        throw "$Dosya okunamadı: $($_.Exception.Message)"
    }
}

# Keep real WinForms buttons and checkboxes for keyboard and accessibility support.
# Layout and painting use the same 96-DPI coordinates.
function Set-UiBounds($Control, $X, $Y, $Width, $Height, $Anchor = 'Top,Left') {
    $Control.SetBounds(($X * $zoom), ($Y * $zoom), ($Width * $zoom), ($Height * $zoom))
    $Control.Anchor = $Anchor
}

function New-UiFont($Pixels, $Family = 'Segoe UI') {
    [Drawing.Font]::new($Family, [single]($Pixels * $zoom), [Drawing.GraphicsUnit]::Pixel)
}

function New-UiLabel($Parent, $Text, $Font, $Color) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.UseMnemonic = $false
    $label.AutoEllipsis = $true
    $label.Font = $Font
    $label.ForeColor = $Color
    $label.TextAlign = 'MiddleLeft'
    $Parent.Controls.Add($label)
    return $label
}

function Fill-UiBox($G, $Color, [single]$X, [single]$Y, [single]$W, [single]$H, [single]$Radius = 8) {
    $d = 2 * $Radius
    $path = [Drawing.Drawing2D.GraphicsPath]::new()
    $brush = [Drawing.SolidBrush]::new($Color)
    try {
        $path.AddArc($X, $Y, $d, $d, 180, 90)
        $path.AddArc(($X+$W-$d), $Y, $d, $d, 270, 90)
        $path.AddArc(($X+$W-$d), ($Y+$H-$d), $d, $d, 0, 90)
        $path.AddArc($X, ($Y+$H-$d), $d, $d, 90, 90)
        $path.CloseFigure()
        $G.FillPath($brush, $path)
    } finally { $brush.Dispose(); $path.Dispose() }
}

function Draw-UiText($G, $Text, $Font, $Color, $X, $Y, $W, $H, $Align = 'Left') {
    $rect = [Drawing.Rectangle]::new(($X*$zoom), ($Y*$zoom), ($W*$zoom), ($H*$zoom))
    [Windows.Forms.TextRenderer]::DrawText($G, [string]$Text, $Font, $rect, $Color,
        [Windows.Forms.TextFormatFlags]"$Align,VerticalCenter,SingleLine,EndEllipsis,NoPrefix,NoPadding")
}

# Cache the decorative lines once. Resizing only scales the bitmap.
function New-UiArtwork {
    $image = [Drawing.Bitmap]::new(960, 260)
    $g = [Drawing.Graphics]::FromImage($image)
    try {
        $g.Clear($colors.Surface)
        $g.SmoothingMode = 'AntiAlias'
        $g.ScaleTransform(2,2)
        foreach ($band in 0,1) {
            for ($i = 0; $i -le 80; $i++) {
                $t = $i / 80.0
                $alpha = [int](26 + 190 * [math]::Pow($t, 4))
                if ($band -eq 0) {
                    $color = [Drawing.Color]::FromArgb($alpha, (74+60*$t), 98, 255)
                    $points = @(0,90, 184,(202-194*$t), 270,(-169+265*$t), 490,(96-128*$t))
                } else {
                    $color = [Drawing.Color]::FromArgb($alpha, 73, (131+81*$t), 255)
                    $points = @(0,98, 132,(-92+204*$t), 298,(240-166*$t), 490,(-88+97*$t))
                }
                $pen = [Drawing.Pen]::new($color, 1.2)
                try { $g.DrawBezier($pen,$points[0],$points[1],$points[2],$points[3],$points[4],$points[5],$points[6],$points[7]) }
                finally { $pen.Dispose() }
            }
        }
        $clear = [Drawing.Color]::FromArgb(0,$colors.Surface)
        foreach ($fade in @(@(0,0,200,130,0), @(0,85,480,45,270))) {
            $area = [Drawing.Rectangle]::new($fade[0],$fade[1],$fade[2],$fade[3])
            $brush = [Drawing.Drawing2D.LinearGradientBrush]::new($area,$colors.Surface,$clear,[single]$fade[4])
            try { $g.FillRectangle($brush,$area) } finally { $brush.Dispose() }
        }
    } finally { $g.Dispose() }
    return $image
}

# App identifiers select local vector artwork. No package lookups or file downloads.
function Draw-AppMark($G, $Button) {
    $state = $G.Save()
    $g.TranslateTransform(18, 17)
    try {
        switch ($Button.Tag.winget[0]) {
            '7zip.7zip' {
                Fill-UiBox $g $colors.Text 0 0 36 36 9
                Fill-UiBox $g $colors.Surface 2 2 17 32 6
                Draw-UiText $g '7' $markFont $colors.Text 19 16 18 36 HorizontalCenter
                Draw-UiText $g 'z' $markFont $colors.Dark 36 15 17 36 HorizontalCenter
            }
            'voidtools.Everything' {
                $pen = [Drawing.Pen]::new([Drawing.Color]::Orange,4)
                try {
                    $g.DrawEllipse($pen, 2,2,23,23)
                    $pen.Width = 6
                    $pen.EndCap = 'Round'
                    $g.DrawLine($pen,22,22,32,32)
                } finally { $pen.Dispose() }
            }
            'VideoLAN.VLC' {
                $g.FillPolygon([Drawing.Brushes]::DarkOrange,[Drawing.Point[]]@(
                    [Drawing.Point]::new(16,1),[Drawing.Point]::new(20,1),
                    [Drawing.Point]::new(32,33),[Drawing.Point]::new(4,33)))
                $g.FillRectangle([Drawing.Brushes]::White,13,10,10,4)
                $g.FillRectangle([Drawing.Brushes]::White,9,21,18,5)
                Fill-UiBox $g ([Drawing.Color]::DarkOrange) 0 30 36 5 2
            }
            'Mozilla.Firefox' {
                $fire = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.Rectangle]::new(0,0,36,36),
                    [Drawing.Color]::Gold, [Drawing.Color]::DeepPink, [single]72)
                try {
                    $g.FillEllipse($fire,1,1,34,34)
                    $g.FillEllipse([Drawing.Brushes]::Indigo,7,8,21,21)
                    $g.FillPie($fire,5,3,21,20,30,160)
                } finally { $fire.Dispose() }
            }
            'Brave.Brave' {
                Draw-UiText $g ([char]0xEA18) $shieldFont ([Drawing.Color]::Coral) 18 17 36 36 HorizontalCenter
            }
            'Git.Git' {
                $g.TranslateTransform(18,18)
                $g.RotateTransform(45)
                Fill-UiBox $g ([Drawing.Color]::Tomato) -13 -13 26 26 3
                $g.FillRectangle([Drawing.Brushes]::White,-13,-7,20,2)
                $g.FillRectangle([Drawing.Brushes]::White,-5,-6,2,13)
                foreach ($p in @(@(-4,-6),@(6,-6),@(-4,6))) {
                    $g.FillEllipse([Drawing.Brushes]::White, ($p[0]-2.5), ($p[1]-2.5), 5,5)
                }
            }
            default {
                $tint = $swatches[$Button.TabIndex % $swatches.Count]
                Fill-UiBox $g $tint[0] 0 0 36 36 10
                Draw-UiText $g $view.Icons[$Button] $appFont $tint[1] 18 17 36 36 HorizontalCenter
            }
        }
    } finally { $g.Restore($state) }
}

function Paint-UiButton($Button, $G) {
    $w = [math]::Round($Button.Width / $zoom)
    $h = [math]::Round($Button.Height / $zoom)
    $hover = $Button.ClientRectangle.Contains($Button.PointToClient([Windows.Forms.Cursor]::Position))
    $g.SmoothingMode = 'AntiAlias'
    $g.ScaleTransform($zoom, $zoom)
    if ($Button.Parent -eq $view.LayoutCard) { $g.Clear($colors.Selected) }
    else { $g.Clear($Button.Parent.BackColor) }
    $fill = if ($hover) { $colors.Hover } else { $colors.Card }
    $ink = $colors.Text
    $border = if ($Button.Focused) { $colors.Blue } elseif ($hover) { $colors.Edge } else { $colors.Line }
    switch ($Button.Name) {
        'option' {
            $o = $Button.Tag
            $tile = [bool]$o.winget
            if ($Button.Checked) {
                $fill = if ($hover) { $colors.Active } else { $colors.Selected }
                if (!$Button.Focused -and !$hover) { $border = $colors.Rim }
            }
            Fill-UiBox $g $border 0 0 ($w-1) ($h-1) 15
            Fill-UiBox $g $fill 1 1 ($w-3) ($h-3) 14
            if ($tile) {
                Draw-AppMark $g $Button
                $checkY = 17
                $noteTop = $view.NoteY[$Button]
                $title = [Drawing.Rectangle]::new((65*$zoom),(11*$zoom),(($w-114)*$zoom),(($noteTop-14)*$zoom))
                [Windows.Forms.TextRenderer]::DrawText($g, [string]$o.ad, $appTitle, $title, $ink, 'WordBreak,NoPrefix,NoPadding,VerticalCenter')
                $noteWidth = $w-36
            } else {
                $checkY = ($h-20)/2
                $noteTop = 38
                $noteWidth = $w-77
                $titleY = if ($o.not) { 11 } else { ($h-23)/2 }
                Draw-UiText $g $o.ad $yaziKalin $ink 18 $titleY $noteWidth 23
            }
            if ($o.not) {
                $note = [Drawing.Rectangle]::new((18*$zoom),($noteTop*$zoom),($noteWidth*$zoom),(($h-$noteTop-5)*$zoom))
                [Windows.Forms.TextRenderer]::DrawText($g, [string]$o.not, $small, $note, $colors.Muted, 'WordBreak,NoPrefix,NoPadding')
            }
            $cx = $w-39
            if ($Button.Checked) {
                Fill-UiBox $g $colors.Blue $cx $checkY 20 20 10
                Draw-UiText $g ([char]0xE73E) $checkFont $colors.Dark $cx $checkY 20 20 HorizontalCenter
            } else {
                Fill-UiBox $g $colors.Edge $cx $checkY 20 20 10
                Fill-UiBox $g $fill ($cx+1.5) ($checkY+1.5) 17 17 8.5
            }
        }
        'restore' {
            $fill = if ($hover) { $colors.Card } else { $colors.Side }
            if ($Button.Focused) { Fill-UiBox $g $colors.Blue 0 0 ($w-1) ($h-1) 11 }
            Fill-UiBox $g $fill 1 1 ($w-3) ($h-3) 10
            $trackColor = if ($Button.Checked) { $colors.Blue } else { $colors.Edge }
            $thumbX = if ($Button.Checked) { 33 } else { 15 }
            Fill-UiBox $g $trackColor 11 (($h-22)/2) 40 22 11
            Fill-UiBox $g $colors.Dark $thumbX (($h-14)/2) 14 14 7
            Draw-UiText $g 'Geri yükleme noktası oluştur' $navFont $ink 64 0 ($w-65) $h
        }
        'nav' {
            $page = $Button.Tag
            $active = $page -eq $view.Active
            $fill = if ($active) { $colors.Active } elseif ($hover) { $colors.Card } else { $colors.Side }
            $ink = if ($active) { $colors.Blue } elseif ($hover) { $colors.Text } else { $colors.Muted }
            if ($Button.Focused -and !$active) { Fill-UiBox $g $colors.Blue 0 0 ($w-1) ($h-1) 12 }
            Fill-UiBox $g $fill 1 1 ($w-3) ($h-3) 11
            if ($active) { Fill-UiBox $g $colors.Blue 1 15 3 19 1.5 }
            Draw-UiText $g $page.Icon $symbol $ink 13 0 22 $h HorizontalCenter
            Draw-UiText $g $page.Title $navFont $ink 46 0 ($w-86) $h
            if ($active) { Fill-UiBox $g $colors.Selected ($w-39) 12 28 24 10 }
            Draw-UiText $g $page.Count $small $ink ($w-39) 0 28 $h HorizontalCenter
        }
        default {
            if ($Button.Name -eq 'primary') {
                $fill = if ($hover) { $colors.Bright } else { $colors.Blue }
                $ink = $colors.Dark
                $border = $fill
            } elseif ($Button.Name -eq 'quiet' -and !$hover) {
                $fill = $Button.Parent.BackColor
                $border = $fill
                $ink = $colors.Muted
            } elseif ($Button.Name -eq 'filter' -and $view.OnlySelected) {
                $border = $colors.Rim
                $fill = $colors.Active
                $ink = $colors.Blue
            }
            if ($Button.Focused) { $border = $colors.Text }
            if (!$Button.Enabled) { $fill = $colors.Card; $border = $colors.Line; $ink = $colors.Muted }
            Fill-UiBox $g $border 0 0 ($w-1) ($h-1) 12
            Fill-UiBox $g $fill 1 1 ($w-3) ($h-3) 11
            if ($Button -eq $btnReview) {
                Draw-UiText $g $Button.AccessibleName $yaziKalin $ink 0 0 ($w-25) $h HorizontalCenter
                Draw-UiText $g ([char]0xE72A) $symbol $ink ($w-36) 0 24 $h HorizontalCenter
            } else {
                Draw-UiText $g $Button.AccessibleName $navFont $ink 2 0 ($w-4) $h HorizontalCenter
            }
        }
    }
}

function New-UiButton($Parent, $Label, $Kind = 'normal') {
    if ($Kind -in 'option','restore') {
        $button = [Windows.Forms.CheckBox]::new()
        $button.Appearance = 'Button'
    } else { $button = [Windows.Forms.Button]::new() }
    $button.Name = $Kind
    $button.AccessibleName = $Label
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderSize = 0
    $button.Cursor = 'Hand'
    $button.Add_Paint({ Paint-UiButton $this $_.Graphics })
    $button.Add_GotFocus({ $this.Invalidate() })
    $button.Add_LostFocus({ $this.Invalidate() })
    $Parent.Controls.Add($button)
    return $button
}

function Update-UiCounts {
    $total = 0
    foreach ($page in $view.Pages) {
        $page.Count = @($page.Boxes | Where-Object Checked).Count
        $page.Nav.Invalidate()
        $total += $page.Count
    }
    $btnReview.AccessibleName = "Bu sekmeyi incele ($($view.Active.Count))"
    $btnReview.Enabled = $view.Active.Count -gt 0
    $btnReview.Invalidate()
    $btnReviewAll.AccessibleName = "Tüm sekmeleri incele ($total)"
    $btnReviewAll.Enabled = $total -gt 0
    $btnReviewAll.Invalidate()
    $view.LayoutSelected = $view.LayoutBoxes.Count -eq 2 -and $view.LayoutBoxes[0].Checked -and $view.LayoutBoxes[1].Checked
    if ($view.LayoutCard) { $view.LayoutCard.Invalidate() }
    $selected.AccessibleName = if ($view.OnlySelected) { "Tümünü göster" } else { "Seçilenler  ·  $($view.Active.Count)" }
    $selected.Invalidate()
}

function Update-UiList {
    $page = $view.Active
    if (!$page) { return }
    $list = $page.List
    $query = $search.Text.Trim()
    $list.SuspendLayout()
    try {
        $list.AutoScrollPosition = [Drawing.Point]::Empty
        $gap = [int](12*$zoom)
        $width = [math]::Max(1, $list.Width - [Windows.Forms.SystemInformation]::VerticalScrollBarWidth - $gap)
        $columns = if ($page.Tiles) { [math]::Max(1, [math]::Min(4, [int][math]::Floor($width/(243*$zoom)))) } else { 1 }
        $cell = [int][math]::Floor(($width - ($columns-1)*$gap)/$columns)
        $category = $null
        $found = 0
        $line = @()
        foreach ($row in $list.Controls) {
            if ($row -eq $view.LayoutCard) {
                $row.Width = $width
                $row.Visible = !$view.OnlySelected -and !$query
                continue
            }
            if ($row -is [Windows.Forms.Label]) {
                $category = $row
                $row.Width = $width
                $row.Visible = $false
                $line = @()
                continue
            }
            $show = (!$view.OnlySelected -or $row.Checked) -and
                ($row.AccessibleName.IndexOf($query, [StringComparison]::CurrentCultureIgnoreCase) -ge 0)
            $row.Visible = $show
            if (!$show) { continue }
            if ($category) { $category.Visible = $true }
            $found++
            $row.Width = $cell
            $line += $row
            $row.Margin = [Windows.Forms.Padding]::new(0,0,0,$gap)
            if ($line.Count -lt $columns) { $row.Margin = [Windows.Forms.Padding]::new(0,0,$gap,$gap) }

            # Measure the original names and warnings instead of clipping long labels.
            $textWidth = $cell/[double]$zoom
            $noteTop = 38
            $noteWidth = $textWidth-78
            if ($page.Tiles) {
                $box = [Drawing.Size]::new([math]::Max(1,[int](($textWidth-116)*$zoom)), 2000)
                $size = [Windows.Forms.TextRenderer]::MeasureText([string]$row.Tag.ad,$appTitle,$box,'WordBreak,NoPrefix,NoPadding')
                $noteTop = [math]::Max(64.0, 22+$size.Height/$zoom)
                $view.NoteY[$row] = $noteTop
                $noteWidth = $textWidth-38
            }
            $box = [Drawing.Size]::new([math]::Max(1,[int]($noteWidth*$zoom)), 2000)
            $size = [Windows.Forms.TextRenderer]::MeasureText([string]$row.Tag.not,$small,$box,'WordBreak,NoPrefix,NoPadding')
            $minimum = if ($page.Tiles) { 122 } else { 68 }
            $height = [math]::Max([int]($minimum*$zoom), [int](($noteTop+15)*$zoom + $size.Height))
            if ($line.Count -gt 1) { $height = [math]::Max($line[0].Height,$height) }
            foreach ($peer in $line) { $peer.Height = $height }
            if ($line.Count -eq $columns) { $line = @() }
        }
        $empty.Text = if ($view.OnlySelected -and !$page.Count) { 'Bu bölümde henüz bir seçim yok.' } else { 'Aramana uygun seçenek bulunamadı.' }
        $empty.Visible = ($found -eq 0)
        if ($empty.Visible) { $empty.BringToFront() }
    } finally { $list.ResumeLayout() }
}

function Show-UiPage($Page) {
    if ($view.Active) { $view.Active.List.Visible = $false }
    $view.Active = $Page
    $view.OnlySelected = $false
    $heading.Text = $Page.Title
    $subtitle.Text = $Page.Description
    $search.Clear()
    $Page.List.Visible = $true
    Update-UiList
    Update-UiCounts
}

function New-LayoutCard($List) {
    $card = [Windows.Forms.Panel]::new()
    $card.AccessibleName = 'Masaüstü düzeni'
    $card.Margin = [Windows.Forms.Padding]::Empty
    $List.Controls.Add($card)
    $List.SetFlowBreak($card, $true)
    $view.LayoutCard = $card
    $view.OnlyLayout = New-UiButton $card 'Sadece bu ikisi'
    $view.AddLayout = New-UiButton $card 'İkisini ekle' primary
    $tips.SetToolTip($view.OnlyLayout, 'Bu sekmede sadece Raycast ve YASB seçili kalır.')
    $tips.SetToolTip($view.AddLayout, 'Diğer seçimlerini koruyarak Raycast ve YASB kutularını işaretler.')
    foreach ($button in $view.OnlyLayout,$view.AddLayout) {
        $button.Add_Click({
            $view.Busy = $true
            try {
                foreach ($box in $view.Pages[0].Boxes) {
                    if ($box -in $view.LayoutBoxes) { $box.Checked = $true }
                    elseif ($this -eq $view.OnlyLayout) { $box.Checked = $false }
                }
            } finally { $view.Busy = $false; Update-UiCounts; Update-UiList }
        })
    }
    $card.Add_Resize({
        $w = $this.Width / $zoom
        $narrow = $w -lt 716
        $x = if ($narrow) { 18 } else { $w-278 }
        $y = if ($narrow) { 85 } else { 29 }
        $this.Height = if ($narrow) { 143*$zoom } else { 100*$zoom }
        Set-UiBounds $view.OnlyLayout $x $y 136 42
        Set-UiBounds $view.AddLayout ($x+146) $y 114 42
        $this.Invalidate()
    })
    $card.Add_Paint({
        $g = $_.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $g.ScaleTransform($zoom,$zoom)
        $w = $this.Width / $zoom
        $h = $this.Height / $zoom
        $textWidth = if ($w -lt 716) { $w-101 } else { $w-373 }
        Fill-UiBox $g $colors.Selected 0 0 ($w-1) ($h-1) 15
        # A miniature of the top bar and left dock.
        Fill-UiBox $g $colors.Side 17 24 52 42 6
        Fill-UiBox $g $colors.Blue 21 28 44 4 2
        foreach ($y in 36,44,52) { Fill-UiBox $g $colors.Muted 21 $y 5 5 2 }
        Fill-UiBox $g $colors.Rim 31 36 33 21 3
        $title = if ($view.LayoutSelected) { 'Masaüstü düzeni seçildi' } else { 'Masaüstü düzeni' }
        Draw-UiText $g $title $appTitle $colors.Blue 83 10 $textWidth 26
        Draw-UiText $g 'Raycast + YASB  ·  Üst çubuk ve sol panel' $small $colors.Text 83 36 $textWidth 22
        Draw-UiText $g 'Diğer sekmelerdeki seçimler korunur.' $small $colors.Muted 83 58 $textWidth 22
    })
}

function New-Sekme($Key, $Title, $Icon, $Description, [object[]]$Items) {
    $list = [Windows.Forms.FlowLayoutPanel]::new()
    $list.Visible = $false
    $list.FlowDirection = 'LeftToRight'
    $list.WrapContents = $true
    $list.AutoScroll = $true
    $content.Controls.Add($list)
    Set-UiBounds $list 33 180 837 500 'Top,Bottom,Left,Right'
    $nav = New-UiButton $sidebar $Title nav
    Set-UiBounds $nav 11 (139 + 57*$view.Pages.Count) 219 49
    $page = @{ Key = $Key; Title = $Title; Icon = [char]$Icon; Description = $Description
        List = $list; Nav = $nav; Count = 0; Boxes = @(); Tiles = ($view.Pages.Count -eq 0) }
    $view.Pages += $page
    $nav.Tag = $page
    $nav.Add_Click({ Show-UiPage $this.Tag })
    if ($page.Tiles) { New-LayoutCard $list }
    $category = $null
    foreach ($item in $Items) {
        if ($item.kategori -and $item.kategori -ne $category) {
            $category = $item.kategori
            $label = New-UiLabel $list $category $appTitle $colors.Text
            $label.Height = 54*$zoom
            $label.Margin = [Windows.Forms.Padding]::Empty
        }
        $cb = New-UiButton $list "$($item.ad) $($item.not)" option
        $cb.Tag = $item
        $cb.TabIndex = $page.Boxes.Count
        $cb.Height = 60*$zoom
        $cb.Margin = [Windows.Forms.Padding]::new(0,0,0,(5*$zoom))
        $cb.Checked = [bool]$item.secili
        # Keep decoration separate from the option records consumed by the worker.
        $icon = $page.Icon
        if ($item.winget) {
            $id = [string]@($item.winget)[0]
            $icon = if ($appIcons.ContainsKey($id)) { [char]$appIcons[$id] } else { [char]0xE71D }
        }
        $view.Icons[$cb] = $icon
        $tips.SetToolTip($cb, $cb.AccessibleName)
        $cb.Add_CheckedChanged({
            if (!$view.Busy) {
                Update-UiCounts
                if ($view.OnlySelected) { Update-UiList }
            }
        })
        $page.Boxes += $cb
    }
    if ($page.Tiles) {
        # Use the original cards, even after editing the catalog or changing their order.
        $raycast = @($page.Boxes | Where-Object { $_.Tag.winget.Count -eq 1 -and $_.Tag.winget[0] -eq '9PFXXSHC64H3' })
        $yasb = @($page.Boxes | Where-Object { $_.Tag.winget.Count -eq 1 -and $_.Tag.winget[0] -eq 'AmN.yasb' })
        $view.LayoutBoxes = @()
        if ($raycast.Count -eq 1 -and $yasb.Count -eq 1) {
            $view.LayoutBoxes = @($raycast[0],$yasb[0])
        } else {
            $view.LayoutCard.Dispose()
            $view.LayoutCard = $null
        }
    }
    return $page.Boxes
}

function Set-UiProgress([int]$Value) {
    $track.Tag = [math]::Max(0, [math]::Min(100, $Value))
    $fillBar.Width = $track.Width * $track.Tag / 100
    $percent.Text = "$($track.Tag)%"
}

# Freeze the exact worker inputs when opening the review, even when a search hides rows.
function New-UiSelection([switch]$AllPages) {
    $selection = [pscustomobject]@{
        Kur = @(); Kaldir = @(); Hiz = @(); Temiz = @()
        GeriYukleme = $chkGeri.Checked; Log = $null
    }
    foreach ($page in $view.Pages) {
        if (!$AllPages -and $page -ne $view.Active) { continue }
        $key = $page.Key
        $selection.$key = @(foreach ($box in $page.Boxes) {
            if (!$box.Checked) { continue }
            if ($key -in 'Kur','Kaldir') { $box.Tag } else { $box.Tag.ad }
        })
    }
    return $selection
}

function Show-UiReview([switch]$AllPages) {
    $selection = New-UiSelection -AllPages:$AllPages
    $total = $selection.Kur.Count + $selection.Kaldir.Count + $selection.Hiz.Count + $selection.Temiz.Count
    if (!$total) { return }
    $reviewList.SuspendLayout()
    try {
        $reviewList.AutoScrollPosition = [Drawing.Point]::Empty
        while ($reviewList.Controls.Count) { $reviewList.Controls[0].Dispose() }
        foreach ($page in $view.Pages) {
            $key = $page.Key
            $items = $selection.$key
            if (!$items.Count) { continue }
            $label = New-UiLabel $reviewList "$($page.Title)   ·   $($items.Count)" $appTitle $colors.Blue
            $label.Margin = [Windows.Forms.Padding]::new((21*$zoom),(18*$zoom),0,(8*$zoom))
            $label.AutoSize = $true
            foreach ($item in $items) {
                $name = if ($item -is [string]) { $item } else { $item.ad }
                $label = New-UiLabel $reviewList "•   $name" $yaziKalin $colors.Text
                $label.Margin = [Windows.Forms.Padding]::new((23*$zoom),(4*$zoom),0,(5*$zoom))
                $label.AutoSize = $true
            }
        }
    } finally { $reviewList.ResumeLayout() }
    $view.Pending = $selection
    $view.LayoutInRun = $view.LayoutSelected -and $selection.Kur.Count -gt 0
    $progressTitle.Text = if ($AllPages) { 'Tüm sekmeler' } else { 'İşlem özeti' }
    $etiketDurum.Text = if ($AllPages) {
        "$($selection.Kur.Count) kurulum   ·   $($selection.Kaldir.Count) kaldırma   ·   $($selection.Hiz.Count) ayar   ·   $($selection.Temiz.Count) bakım işlemi"
    } else {
        "Bu sekmede $total seçim var. Diğer sekmelerde işlem yapılmayacak."
    }
    $percent.Visible = $track.Visible = $kutuLog.Visible = $false
    $reviewList.Visible = $true
    # A second click on Review must not confirm the run at the same location.
    $btnBasla.Enabled = $false
    $sekmeler.Visible = $btnReview.Visible = $btnReviewAll.Visible = $btnKapat.Visible = $false
    $panelIlerleme.Visible = $btnBasla.Visible = $btnBack.Visible = $true
    $panelIlerleme.BringToFront()
    $form.CancelButton = $btnBack
    # Assigning CancelButton can set DialogResult.Cancel on a modal form.
    $btnBack.DialogResult = 'None'
    [void]$btnBack.Focus()
    $reviewDelay.Start()
}

function Show-UiChoices {
    $reviewDelay.Stop()
    $view.Pending = $null
    $view.LayoutInRun = $false
    $btnBack.Visible = $btnBasla.Visible = $panelIlerleme.Visible = $false
    $btnKapat.Left = $btnReviewAll.Left - [int](78*$zoom)
    $sekmeler.Visible = $btnReview.Visible = $btnReviewAll.Visible = $btnKapat.Visible = $chkGeri.Visible = $true
    $form.CancelButton = $btnKapat
    [void]$view.Active.Nav.Focus()
}

function Show-UiProgress {
    $kutuLog.Clear()
    $reviewList.Visible = $false
    $kutuLog.Visible = $true
    $progressTitle.Text = 'İşlem günlüğü'
    $etiketDurum.Text = 'Başlıyor...'
    $percent.Visible = $track.Visible = $true
    Set-UiProgress 0
    $sekmeler.Visible = $false
    $panelIlerleme.Visible = $true
    $panelIlerleme.BringToFront()
    $btnBack.Visible = $btnBasla.Visible = $false
    $chkGeri.Visible = $false
    $btnKapat.Left = $btnYeniden.Left - [int](100*$zoom)
    $btnKapat.Visible = $true
    $form.CancelButton = $btnKapat
}

# Dot-source the view so WinForms callbacks share the main runspace variables.
# The caller wires the installation, log and restart actions separately.
function New-InstallerView {
    $form = [Windows.Forms.Form]::new()
    $form.AutoScaleMode = 'None'
    $form.StartPosition = 'CenterScreen'
    $form.Text = "Pruva  ·  Kurulum ve bakım  ·  $Surum"
    $logo = if ($PruvaData) { $PruvaData.Icon } else {
        $iconPath = Join-Path $Kok 'modules\pruva\Pruva.ico'
        if (Test-Path -LiteralPath $iconPath) { [Drawing.Icon]::new($iconPath,48,48) }
    }
    if ($logo) { $form.Icon = $logo } else { $form.ShowIcon = $false }
    $screen = [Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea
    $graphics = $form.CreateGraphics()
    try { $zoom = $graphics.DpiX / 96.0 } finally { $graphics.Dispose() }
    $zoom = [math]::Min($zoom, [math]::Min(($screen.Width-20)/850.0, ($screen.Height-55)/510.0))
    $colors = @{
        Side = '#101217'; Surface = '#16181F'; Card = '#1E212A'; Hover = '#282C38'
        Blue = '#79C2FF'; Selected = '#1B2B40'; Text = '#F1F4FC'; Muted = '#ABB5C6'
        Dark = '#0A1A2D'; Bright = '#A6D7FF'; Edge = '#626E80'; Line = '#303542'
        Rim = '#40638B'; Active = '#213956'
    }
    foreach ($key in @($colors.Keys)) { $colors[$key] = [Drawing.ColorTranslator]::FromHtml($colors[$key]) }
    $swatches = @(
        @('#353945','#E0E5F0'), @('#48382A','#FFBC72'), @('#253F38','#84E1AC'),
        @('#473226','#FFAC66'), @('#482F32','#FF9284'), @('#283E57','#82C6FF'),
        @('#49412C','#FFDA7A'), @('#403455','#C5ACFF')
    )
    foreach ($pair in $swatches) {
        foreach ($i in 0,1) { $pair[$i] = [Drawing.ColorTranslator]::FromHtml($pair[$i]) }
    }
    $form.BackColor = $colors.Surface
    $form.ForeColor = $colors.Text
    $form.ClientSize = [Drawing.Size]::new((1120*$zoom),(768*$zoom))
    $form.MinimumSize = [Drawing.Size]::new((850*$zoom),(510*$zoom))
    $form.Font = New-UiFont 14
    $small = New-UiFont 14
    $appTitle = New-UiFont 17 'Segoe UI Semibold'
    $appFont = New-UiFont 21 'Segoe Fluent Icons'
    $shieldFont = New-UiFont 32 'Segoe Fluent Icons'
    $markFont = New-UiFont 22 'Segoe UI Bold'
    $navFont = New-UiFont 14 'Segoe UI Semibold'
    $yaziKalin = New-UiFont 15 'Segoe UI Semibold'
    $yaziLog = New-UiFont 14
    $large = New-UiFont 34 'Segoe UI Semibold'
    $symbol = New-UiFont 19 'Segoe Fluent Icons'
    $checkFont = New-UiFont 13 'Segoe Fluent Icons'
    $appIcons = @{
        'Notepad++.Notepad++' = 0xE70F; 'Deskflow.Deskflow' = 0xE772
        'SumatraPDF.SumatraPDF' = 0xEA90; 'Valve.Steam' = 0xE7FC
        'ShareX.ShareX' = 0xE722; 'Microsoft.VisualStudioCode' = 0xE943; 'Microsoft.PowerToys' = 0xE90F
        '9PFXXSHC64H3' = 0xE721; 'AmN.yasb' = 0xE9D9; 'AutoHotkey.AutoHotkey' = 0xE765
        'Google.Chrome' = 0xE774; 'Bitwarden.Bitwarden' = 0xE72E; 'LocalSend.LocalSend' = 0xE724
        'TheDocumentFoundation.LibreOffice' = 0xE8A5; 'Notion.Notion' = 0xE70F; 'Obsidian.Obsidian' = 0xE70B
        'Telegram.TelegramDesktop' = 0xE8F2; 'Zoom.Zoom' = 0xE714; 'OBSProject.OBSStudio' = 0xE7C8
        'Audacity.Audacity' = 0xE720; 'dotPDN.PaintDotNet' = 0xE790; 'Figma.Figma' = 0xE8B2
        'Microsoft.WindowsTerminal' = 0xE756; 'GitHub.GitHubDesktop' = 0xE943; 'OpenJS.NodeJS.LTS' = 0xE943
        'Python.Python.3.13' = 0xE943; 'WinDirStat.WinDirStat' = 0xE8B7
        'Microsoft.Sysinternals.ProcessExplorer' = 0xE9D9; 'Rufus.Rufus' = 0xE88E
    }
    $tips = [Windows.Forms.ToolTip]::new()
    $view = @{ Pages = @(); Icons = @{}; NoteY = @{}; OnlySelected = $false; Active = $null; Busy = $false }
    $sekmeler = [Windows.Forms.Panel]::new()
    $form.Controls.Add($sekmeler)
    Set-UiBounds $sekmeler 0 0 1120 680 'Top,Bottom,Left,Right'
    $sidebar = [Windows.Forms.Panel]::new()
    $sidebar.BackColor = $colors.Side
    $sekmeler.Controls.Add($sidebar)
    Set-UiBounds $sidebar 0 0 242 680 'Top,Bottom,Left'
    $brand = New-UiLabel $sidebar 'Pruva' (New-UiFont 25 'Segoe UI Semibold') $colors.Text
    Set-UiBounds $brand 69 27 108 41
    $version = New-UiLabel $sidebar "v$Surum" $small $colors.Muted
    Set-UiBounds $version 151 32 75 34
    $sidebar.Add_Paint({
        $g = $_.Graphics
        if ($logo) { $g.DrawIcon($logo, [Drawing.Rectangle]::new((19*$zoom),(26*$zoom),(44*$zoom),(44*$zoom))) }
    })
    $section = New-UiLabel $sidebar 'İŞLEMLER' (New-UiFont 12 'Segoe UI Semibold') $colors.Muted
    Set-UiBounds $section 26 100 180 27
    $deviceInfo = [Windows.Forms.Panel]::new()
    $sidebar.Controls.Add($deviceInfo)
    Set-UiBounds $deviceInfo 0 509 242 171 'Bottom,Left'
    $sidebar.Add_Resize({ $deviceInfo.Visible = $this.Height -ge (541*$zoom) })
    $deviceInfo.Add_Paint({
        $g = $_.Graphics
        $g.ScaleTransform($zoom,$zoom)
        Fill-UiBox $g $colors.Line 23 1 192 1 0.5
    })
    $deviceIcon = New-UiLabel $deviceInfo ([char]0xE770) $symbol $colors.Blue
    Set-UiBounds $deviceIcon 21 15 30 32
    $type = if ($Sistem.Dizustu) { 'Dizüstü bilgisayar' } else { 'Masaüstü bilgisayar' }
    $device = New-UiLabel $deviceInfo $type $yaziKalin $colors.Text
    Set-UiBounds $device 52 15 187 32
    $specs = @($Sistem.Windows, $Sistem.Islemci, "$($Sistem.RamGB) GB RAM  ·  $($Sistem.DiskTuru)", "$($Sistem.BosGB) GB boş alan")
    for ($i = 0; $i -lt $specs.Count; $i++) {
        $line = New-UiLabel $deviceInfo $specs[$i] $small $colors.Muted
        Set-UiBounds $line 23 (52+24*$i) 209 24
        $tips.SetToolTip($line, $specs[$i])
    }

    $content = [Windows.Forms.Panel]::new()
    $sekmeler.Controls.Add($content)
    Set-UiBounds $content 242 0 878 680 'Top,Bottom,Left,Right'
    $art = [Windows.Forms.PictureBox]::new()
    $art.Image = New-UiArtwork
    $art.SizeMode = 'StretchImage'
    $content.Controls.Add($art)
    Set-UiBounds $art 430 0 448 130 'Top,Left,Right'
    $heading = New-UiLabel $content '' $large $colors.Text
    Set-UiBounds $heading 31 21 397 51
    $subtitle = New-UiLabel $content '' $form.Font $colors.Muted
    Set-UiBounds $subtitle 33 74 396 27
    $searchBox = [Windows.Forms.Panel]::new()
    $content.Controls.Add($searchBox)
    Set-UiBounds $searchBox 33 124 436 44 'Top,Left,Right'
    $searchBox.Add_Paint({
        $g = $_.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $g.ScaleTransform($zoom,$zoom)
        $w = $this.Width / $zoom
        Fill-UiBox $g $colors.Line 0 0 ($w-1) 43 12
        Fill-UiBox $g $colors.Card 1 1 ($w-3) 41 11
        Draw-UiText $g ([char]0xE721) $symbol $colors.Muted 13 0 20 43 HorizontalCenter
        if ($w -gt 245) {
            Fill-UiBox $g $colors.Line ($w-71) 10 58 23 6
            Draw-UiText $g 'Ctrl + F' $small $colors.Muted ($w-71) 0 58 43 HorizontalCenter
        }
        if ($search.Focused) { Fill-UiBox $g $colors.Blue 9 41 ($w-19) 2 1 }
    })
    $searchBox.Add_Resize({
        $this.Invalidate()
        $inset = if ($this.Width -gt 245*$zoom) { 125 } else { 57 }
        $search.Width = [math]::Max(1, [int]($this.Width-$inset*$zoom))
    })
    $searchBox.Add_Click({ [void]$search.Focus() })
    $search = [Windows.Forms.TextBox]::new()
    $search.AccessibleName = 'Bu bölümde ara'
    $search.BorderStyle = 'None'
    $search.BackColor = $colors.Card
    $search.ForeColor = $colors.Text
    $searchBox.Controls.Add($search)
    Set-UiBounds $search 42 12 310 21
    $search.Add_GotFocus({ $searchBox.Invalidate() })
    $search.Add_LostFocus({ $searchBox.Invalidate() })
    $search.Add_TextChanged({ Update-UiList })
    $form.KeyPreview = $true
    $form.Add_KeyDown({
        if ($_.Control -and $_.KeyCode -eq 'F' -and $sekmeler.Visible) {
            [void]$search.Focus()
            $search.SelectAll()
            $_.SuppressKeyPress = $true
        }
    })
    $search.Add_KeyDown({
        if ($_.KeyCode -eq 'Escape' -and $search.Text) { $search.Clear(); $_.SuppressKeyPress = $true }
    })
    $selected = New-UiButton $content 'Seçilenler' filter
    Set-UiBounds $selected 480 124 137 44 'Top,Right'
    $selected.Add_Click({
        $view.OnlySelected = !$view.OnlySelected
        Update-UiCounts
        Update-UiList
    })
    $recommended = New-UiButton $content 'Önerilenler'
    Set-UiBounds $recommended 628 124 119 44 'Top,Right'
    $clear = New-UiButton $content 'Hiçbiri'
    Set-UiBounds $clear 758 124 84 44 'Top,Right'
    foreach ($action in $recommended,$clear) {
        $tips.SetToolTip($action, 'Yalnızca bu sekmede gösterilen seçeneklere uygulanır.')
        $action.Add_Click({
            $reset = $this -eq $recommended
            $view.Busy = $true
            try {
                foreach ($box in $view.Active.Boxes) {
                    if ($box.Visible) { $box.Checked = $reset -and [bool]$box.Tag.secili }
                }
            } finally { $view.Busy = $false; Update-UiCounts; Update-UiList }
        })
    }
    $empty = New-UiLabel $content 'Bu bölümde eşleşen seçenek yok.' $yaziKalin $colors.Muted
    $empty.TextAlign = 'MiddleCenter'
    $empty.Visible = $false
    Set-UiBounds $empty 33 191 805 70 'Top,Left,Right'
    $KutuKur = @(New-Sekme Kur 'Uygulama kur' 0xE896 'WinGet ile kurulacak uygulamaları seç.' $Uygulamalar)
    $KutuKaldir = @(New-Sekme Kaldir 'Gereksizleri kaldır' 0xE74D 'Temel Windows uygulamaları korunur.' $Kaldirilacaklar)
    $KutuHiz = @(New-Sekme Hiz 'Hızlandırma' 0xEC4A 'Bazı ayarlar yeniden başlatınca etkili olur.' $Tanim.Hizlandirma)
    $KutuTemiz = @(New-Sekme Temiz 'Temizlik ve bakım' 0xE90F 'Seçtiğin işlemler listedeki sırayla uygulanır.' $Tanim.Temizlik)
    $content.Add_Resize({ Update-UiList })

    $panelIlerleme = [Windows.Forms.Panel]::new()
    $panelIlerleme.Visible = $false
    $form.Controls.Add($panelIlerleme)
    Set-UiBounds $panelIlerleme 0 0 1120 680 'Top,Bottom,Left,Right'
    $progressTitle = New-UiLabel $panelIlerleme 'İşlem günlüğü' $large $colors.Text
    Set-UiBounds $progressTitle 30 21 615 48 'Top,Left,Right'
    $btnLayoutFolder = New-UiButton $panelIlerleme 'Masaustu.bat dosyasını göster'
    $btnLayoutFolder.Visible = $false
    Set-UiBounds $btnLayoutFolder 683 24 252 42 'Top,Right'
    $etiketDurum = New-UiLabel $panelIlerleme 'Başlıyor...' $yaziKalin $colors.Muted
    Set-UiBounds $etiketDurum 32 73 1053 38 'Top,Left,Right'
    $percent = New-UiLabel $panelIlerleme '0%' $yaziKalin $colors.Blue
    $percent.TextAlign = 'MiddleRight'
    Set-UiBounds $percent 962 29 124 38 'Top,Right'
    $track = [Windows.Forms.Panel]::new()
    $track.BackColor = $colors.Line
    $panelIlerleme.Controls.Add($track)
    Set-UiBounds $track 34 120 1052 7 'Top,Left,Right'
    $fillBar = [Windows.Forms.Panel]::new()
    $fillBar.BackColor = $colors.Blue
    $fillBar.Dock = 'Left'
    $fillBar.Width = 0
    $track.Controls.Add($fillBar)
    $track.Tag = 0
    $track.Add_Resize({ $fillBar.Width = $this.Width * $this.Tag / 100 })
    $logPanel = [Windows.Forms.Panel]::new()
    $logPanel.BackColor = $colors.Side
    $panelIlerleme.Controls.Add($logPanel)
    Set-UiBounds $logPanel 34 151 1052 501 'Top,Bottom,Left,Right'
    $kutuLog = [Windows.Forms.RichTextBox]::new()
    $kutuLog.ReadOnly = $true
    $kutuLog.BackColor = $colors.Side
    $kutuLog.ForeColor = $colors.Text
    $kutuLog.Font = $yaziLog
    $kutuLog.BorderStyle = 'None'
    $kutuLog.DetectUrls = $false
    $logPanel.Controls.Add($kutuLog)
    Set-UiBounds $kutuLog 16 10 1022 479 'Top,Bottom,Left,Right'
    $reviewList = [Windows.Forms.FlowLayoutPanel]::new()
    $reviewList.AccessibleName = 'Uygulanacak işlemler'
    $reviewList.Visible = $false
    $reviewList.Dock = 'Fill'
    $reviewList.FlowDirection = 'TopDown'
    $reviewList.WrapContents = $false
    $reviewList.AutoScroll = $true
    $reviewList.Add_Layout({
        $limit = [Drawing.Size]::new([math]::Max(1,[int]($this.Width-52*$zoom-[Windows.Forms.SystemInformation]::VerticalScrollBarWidth)),0)
        foreach ($label in $this.Controls) {
            if ($label.MaximumSize -ne $limit) { $label.MaximumSize = $limit }
        }
    })
    $logPanel.Controls.Add($reviewList)

    $alt = [Windows.Forms.Panel]::new()
    $alt.BackColor = $colors.Side
    $form.Controls.Add($alt)
    Set-UiBounds $alt 0 680 1120 88 'Bottom,Left,Right'
    $rule = [Windows.Forms.Panel]::new()
    $rule.BackColor = $colors.Line
    $rule.Dock = 'Top'
    $rule.Height = 1
    $alt.Controls.Add($rule)
    $chkGeri = New-UiButton $alt 'Başlamadan önce geri yükleme noktası oluştur (önerilir)' restore
    $chkGeri.Checked = $true
    Set-UiBounds $chkGeri 16 19 280 50
    $tips.SetToolTip($chkGeri,$chkGeri.AccessibleName)
    $chkGeri.Add_CheckedChanged({
        if ($view.Pending) { $view.Pending.GeriYukleme = $this.Checked }
    })
    $btnKapat = New-UiButton $alt 'Kapat' quiet
    $btnKapat.DialogResult = 'Cancel'
    Set-UiBounds $btnKapat 587 20 70 48 'Top,Right'
    $btnReviewAll = New-UiButton $alt 'Tüm sekmeleri incele'
    Set-UiBounds $btnReviewAll 665 20 207 48 'Top,Right'
    $btnReviewAll.Add_Click({ Show-UiReview -AllPages })
    $btnReview = New-UiButton $alt 'Bu sekmeyi incele' primary
    Set-UiBounds $btnReview 882 20 204 48 'Top,Right'
    $btnReview.Add_Click({ Show-UiReview })
    $btnBack = New-UiButton $alt 'Geri dön'
    $btnBack.Visible = $false
    Set-UiBounds $btnBack 784 20 130 48 'Top,Right'
    $btnBack.Add_Click({ Show-UiChoices })
    $btnBasla = New-UiButton $alt 'Başlat' primary
    $btnBasla.Visible = $false
    Set-UiBounds $btnBasla 928 20 156 48 'Top,Right'
    $reviewDelay = [Windows.Forms.Timer]::new()
    $reviewDelay.Interval = [Windows.Forms.SystemInformation]::DoubleClickTime
    $reviewDelay.Add_Tick({ $this.Stop(); $btnBasla.Enabled = $true })
    $form.Add_Disposed({ $reviewDelay.Dispose() })
    $btnYeniden = New-UiButton $alt 'Yeniden başlat' primary
    $btnYeniden.Visible = $false
    Set-UiBounds $btnYeniden 928 20 156 48 'Top,Right'
    $btnKayit = New-UiButton $alt 'Kaydı aç'
    $btnKayit.Visible = $false
    Set-UiBounds $btnKayit 34 20 137 48
    $recovery = New-UiLabel $alt '' $small $colors.Muted
    $recovery.Visible = $false
    Set-UiBounds $recovery 190 10 620 68 'Top,Left,Right'
    $form.CancelButton = $btnKapat
    $form.Add_FormClosed({ $tips.Dispose(); $art.Image.Dispose() })
    # Apply dark chrome only to this window and its scrollbars. Native defaults are fine on older builds.
    try {
        Add-Type -Namespace W11Kit -Name WindowStyle -ErrorAction Stop -MemberDefinition @'
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int setting, int size);
[DllImport("uxtheme.dll", CharSet=CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr hwnd, string app, IntPtr id);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr w, string text);
'@
        $dark = 1
        [void][W11Kit.WindowStyle]::DwmSetWindowAttribute($form.Handle, 20, [ref]$dark, 4)
        foreach ($page in $view.Pages) {
            [void][W11Kit.WindowStyle]::SetWindowTheme($page.List.Handle, 'DarkMode_Explorer', [IntPtr]::Zero)
        }
        [void][W11Kit.WindowStyle]::SetWindowTheme($reviewList.Handle, 'DarkMode_Explorer', [IntPtr]::Zero)
        [void][W11Kit.WindowStyle]::SetWindowTheme($kutuLog.Handle, 'DarkMode_Explorer', [IntPtr]::Zero)
        [void][W11Kit.WindowStyle]::SendMessage($search.Handle, 0x1501, [IntPtr]::Zero, 'Bu bölümde ara')
    } catch { Write-Verbose $_ }
    Show-UiPage $view.Pages[0]
    $form.ActiveControl = $view.Active.Nav
    $form.ClientSize = [Drawing.Size]::new([math]::Min($form.ClientSize.Width, [int]($screen.Width-24)),
        [math]::Min([int](722*$zoom), [int]($screen.Height-60)))
}

function Add-LogSatiri([string]$Tur, [string]$Metin) {
    switch ($Tur) {
        'baslik' { $renk = $colors.Blue;   $font = $yaziKalin; $yazi = "`n$Metin`n" }
        'tamam'  { $renk = [System.Drawing.Color]::FromArgb(104, 213, 154);  $font = $yaziLog;   $yazi = "    √   $Metin`n" }
        'uyari'  { $renk = [System.Drawing.Color]::FromArgb(250, 192, 106);  $font = $yaziLog;   $yazi = "    !   $Metin`n" }
        'hata'   { $renk = [System.Drawing.Color]::FromArgb(255, 135, 132);  $font = $yaziLog;   $yazi = "    ×   $Metin`n" }
        default  { $renk = $colors.Muted;                $font = $yaziLog;   $yazi = "    •   $Metin`n" }
    }
    $kutuLog.SelectionStart = $kutuLog.TextLength
    $kutuLog.SelectionLength = 0
    $kutuLog.SelectionColor = $renk
    $kutuLog.SelectionFont = $font
    $kutuLog.AppendText($yazi)
    $kutuLog.ScrollToCaret()
}

function Start-Isler($Secim) {
    $kayitKlasoru = Join-Path $Kok 'kayitlar'
    try { New-Item -ItemType Directory -Path $kayitKlasoru -Force -ErrorAction Stop | Out-Null } catch { $kayitKlasoru = $env:TEMP }
    $script:LogDosyasi = Join-Path $kayitKlasoru ('win11kit_{0}.txt' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))

    $Secim.Log = $script:LogDosyasi

    Show-UiProgress
    $script:Calisiyor = $true

    $script:Sync = [hashtable]::Synchronized(@{
        Kuyruk        = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]')
        Adim          = 0
        Toplam        = 1
        Durum         = 'Başlıyor...'
        Soru          = $null
        Cevap         = $null
        HataSayisi    = 0
        YenidenBaslat = $false
        Iptal         = $false
        Bitti         = $false
    })

    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $script:Isci = [powershell]::Create()
    $script:Isci.Runspace = $rs
    [void]$script:Isci.AddScript($IsciKodu.ToString())
    [void]$script:Isci.AddArgument($Ortak.ToString())
    [void]$script:Isci.AddArgument($secim)
    [void]$script:Isci.AddArgument($script:Sync)
    [void]$script:Isci.AddArgument($Sistem)
    $script:IsciSonuc = $script:Isci.BeginInvoke()
    $zamanlayici.Start()
}

function Show-UiResult($State) {
    $btnYeniden.Visible = $State.Bitti -and -not $State.Iptal
    $btnLayoutFolder.Visible = !$PruvaData -and $btnYeniden.Visible -and $view.LayoutInRun -and
        (Test-Path -LiteralPath (Join-Path $Kok 'Masaustu.bat') -PathType Leaf)
    if (-not $State.Bitti) {
        $etiketDurum.Text = 'Beklenmeyen bir hata oldu. Kırmızı satırlara bak.'
    } elseif ($State.Iptal) {
        $etiketDurum.Text = 'Durduruldu. Seçilen işlemler başlatılmadı.'
    } elseif ($State.HataSayisi -eq 0) {
        $etiketDurum.Text = if ($PruvaData -and $view.LayoutInRun) {
            'İşlemler tamamlandı. Yeniden başlattıktan sonra Pruva ana ekranında Masaüstü düzeni seçeneğini aç.'
        } else { 'İşlemler tamamlandı. Bilgisayarını yeniden başlatman önerilir.' }
    } else {
        $etiketDurum.Text = "Bitti. $($State.HataSayisi) işlem tam yapılamadı (kırmızı satırlar). Yeniden başlatman önerilir."
    }

    # The worker confirms the outcome independently of the checkbox.
    $recovery.Text = switch ($State.GeriYuklemeNoktasi) {
        'olusturuldu'    { 'Geri almak için Win+R ile rstrui komutunu çalıştır ve "Win11 Kit öncesi" noktasını seç.' }
        'istenmedi'      { 'Geri yükleme noktası istenmedi. Tek tek ayarları geri almak için kayda bak.' }
        'olusturulamadi' { 'Geri yükleme noktası oluşturulamadı. Tek tek ayarları geri almak için kayda bak.' }
        'vazgecildi'     { 'Geri yükleme noktası oluşturulamadı. Sistem Koruması açılmış olabilir.' }
        default          { 'Geri yükleme noktasının durumu doğrulanamadı. İşlem günlüğünü kontrol et.' }
    }
    $recovery.Visible = $true
}

function Update-Ilerleme {
    $s = $script:Sync
    $oge = $null
    while ($s.Kuyruk.TryDequeue([ref]$oge)) { Add-LogSatiri $oge.Tur $oge.Metin }
    $deger = [int][math]::Floor(100 * $s.Adim / [math]::Max(1, $s.Toplam))
    Set-UiProgress $deger
    if ($s.Durum) { $etiketDurum.Text = [string]$s.Durum }

    # İşçi bir şey soruyorsa pencerede sor
    if ($s.Soru -and ($null -eq $s.Cevap)) {
        $zamanlayici.Stop()
        $r = [System.Windows.Forms.MessageBox]::Show($form, [string]$s.Soru, 'Pruva',
            [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
        $s.Cevap = ($r -eq [System.Windows.Forms.DialogResult]::Yes)
        $zamanlayici.Start()
        return
    }

    if (-not $script:IsciSonuc.IsCompleted) { return }

    # ---- İş bitti ----
    $zamanlayici.Stop()
    $script:Calisiyor = $false
    while ($s.Kuyruk.TryDequeue([ref]$oge)) { Add-LogSatiri $oge.Tur $oge.Metin }
    try { [void]$script:Isci.EndInvoke($script:IsciSonuc) } catch { Add-LogSatiri 'hata' "Beklenmeyen hata: $($_.Exception.Message)" }
    Set-UiProgress 100

    if (-not $s.Bitti) {
        foreach ($e in @($script:Isci.Streams.Error | Select-Object -First 5)) { Add-LogSatiri 'hata' "$e" }
    }
    Show-UiResult $s
    if ($script:LogDosyasi -and (Test-Path -LiteralPath $script:LogDosyasi)) { $btnKayit.Visible = $true }
}

try {
    . $Ortak
    $Sistem          = Get-SistemBilgisi
    $Tanim           = Get-Tanimlar $Sistem
    $Uygulamalar     = @(Read-Json 'ayarlar\uygulamalar.json')
    $Kaldirilacaklar = @(Read-Json 'ayarlar\kaldirilacaklar.json')
    $script:Calisiyor = $false

    . New-InstallerView
    $form.Add_Shown({ $this.TopMost = $true; $this.Activate(); $this.TopMost = $false })

    $btnBasla.Add_Click({
        try {
            if ($view.Pending -and $btnBasla.Visible -and $btnBasla.Enabled -and !$script:Calisiyor) {
                Start-Isler $view.Pending
            }
        } catch {
            Show-Mesaj "Başlatılamadı: $($_.Exception.Message)" 'Error'
        }
    })

    $btnYeniden.Add_Click({
        $r = [System.Windows.Forms.MessageBox]::Show($form, "Bilgisayar 10 saniye içinde yeniden başlatılacak.`nAçık dosyalarını kaydettin mi?", 'Yeniden başlat',
            [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
        if ($r -eq [System.Windows.Forms.DialogResult]::Yes) {
            shutdown.exe /r /t 10 | Out-Null
            $form.Close()
        }
    })

    $btnKayit.Add_Click({ Start-Process notepad.exe -ArgumentList "`"$script:LogDosyasi`"" })
    $btnLayoutFolder.Add_Click({
        # Select the launcher in Explorer. Never run desktop apps as the elevated installer.
        $path = Join-Path $Kok 'Masaustu.bat'
        Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -ArgumentList "/select,`"$path`""
    })

    $form.Add_FormClosing({
        if ($script:Calisiyor) {
            $r = [System.Windows.Forms.MessageBox]::Show($form, "İşlem hâlâ sürüyor. Şimdi kapatırsan yarıda kalır.`n`nYine de kapatılsın mı?", 'Pruva',
                [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
            if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { $_.Cancel = $true }
        }
    })

    $zamanlayici = New-Object System.Windows.Forms.Timer
    $zamanlayici.Interval = 300
    $zamanlayici.Add_Tick({
        try { Update-Ilerleme }
        catch { $zamanlayici.Stop(); Show-Mesaj "Pencere güncellenemedi: $($_.Exception.Message)" 'Error' }
    })

    [void]$form.ShowDialog()
} catch {
    Show-Mesaj "Beklenmeyen hata:`n$($_.Exception.Message)`n`n(satır $($_.InvocationInfo.ScriptLineNumber))" 'Error'
}

# Pencere kapandı: arka planda yarım kalan iş varsa onunla birlikte çık
[Environment]::Exit(0)

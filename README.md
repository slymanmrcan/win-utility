<h1 align="center">Pruva</h1>

<p align="center">
  Windows 11 için kurulum, bakım ve masaüstü araçları. Önceki adı Win11 Kit.
</p>

<p align="center">
  <a href="https://github.com/slymanmrcan/win-utility/releases/latest"><img alt="Son sürüm" src="https://img.shields.io/github/v/release/slymanmrcan/win-utility?label=S%C3%BCr%C3%BCm&amp;color=2876cc"></a>
  <a href="https://github.com/slymanmrcan/win-utility/actions/workflows/windows.yml"><img alt="Windows derlemesi ve testleri" src="https://github.com/slymanmrcan/win-utility/actions/workflows/windows.yml/badge.svg?branch=main"></a>
  <img alt="Windows 11 x64" src="https://img.shields.io/badge/Windows%2011-x64-0078D4">
  <a href="LICENSE"><img alt="MIT lisansı" src="https://img.shields.io/github/license/slymanmrcan/win-utility?label=Lisans&amp;color=208570"></a>
</p>

<p align="center">
  <a href="https://github.com/slymanmrcan/win-utility/releases/latest"><strong>Windows için indir</strong></a>
  · <a href="#kullanım">Kurulum</a>
  · <a href="#kısayollar">Kısayollar</a>
  · <a href="#masaüstü-panelleri">Paneller</a>
  · <a href="#araçları-yönet">Araçları yönet</a>
  · <a href="#geri-alma">Geri alma</a>
  · <a href="https://github.com/slymanmrcan/win-utility/issues/new/choose">Geri bildirim</a>
</p>

<p align="center">
  <img src="docs/screenshots/pruva.png" width="506" alt="Pruva ana ekranında kurulum, paneller, kısayollar ve Araçları yönet">
</p>

## İndir

[Sürümler](https://github.com/slymanmrcan/win-utility/releases/latest) sayfasında **Pruva.exe**
bulunan paketlerde yalnızca bu dosyayı indirip çift tıklaman yeterli. Ana ekran normal kullanıcı
olarak açılır. Yalnızca **Kurulum ve bakım** yönetici izni ister. Diğer araçlar için
Pruva'yı yönetici olarak çalıştırma.

Uygulama listelerini düzenlemek istiyorsan veya eski bir sürüm kullanıyorsan adı
`windows-x64.zip` ile biten paketi indir, tamamını klasöre çıkar ve `Baslat.bat` dosyasını aç.
Win11 Kit v1.2.0 ve önceki sürümlerde tek dosyalık başlatıcı yok.

Dosyalar dijital imzasızdır. İndirdiğin dosyaya ait `.sha256` dosyasını aynı sürümden indir.
PowerShell'de `Get-FileHash .\Pruva.exe -Algorithm SHA256` komutunun verdiği değeri
dosyadaki ilk değerle karşılaştır. ZIP kullandıysan komutta ZIP'in adını yaz.

## Ne yapar

| Sol menü | İçerik |
|---|---|
| **Uygulama kur** | Raycast, YASB, Chrome, LocalSend, Bitwarden, LibreOffice, OBS Studio, GitHub Desktop, oyun kütüphaneleri ve diğer araçlarla toplam 48 seçenek. İlk açılışta 9 seçenek işaretlidir. |
| **Gereksizleri kaldır** | Xbox, Game Bar, LinkedIn, Copilot, Teams, Widget'lar, Bing Haberler/Hava, Clipchamp, Solitaire, reklam uygulamaları (Candy Crush, TikTok…) |
| **Hızlandırma** | Yüksek performans güç planı, görsel efektleri azaltma, Oyun Modu, telemetri ve reklamları kapatma, Başlat'ta Bing'i kapatma, Edge'in arka planda çalışmasını kapatma… |
| **Temizlik ve bakım** | Geçici dosyalar, Windows Update önbelleği, DISM/SFC onarımı, tüm programları güncelleme |

Varsayılan işaretler bilgisayara göre ayarlanır: dizüstüyse güç planı ve hazırda bekletme işaretsiz gelir,
disk HDD ise SysMain kapatma işaretli gelir.

## Kullanım

<p align="center">
  <img src="docs/screenshots/installer.png" width="880" alt="Pruva kurulum ekranında uygulamalar, masaüstü düzeni ve geri yükleme seçeneği">
</p>

1. `Pruva.exe` dosyasını Windows 11 x64 bilgisayara kopyala. Programları indirmek için internete bağlan.
2. **Kurulum ve bakım** bölümünü açıp yönetici iznini onayla. ZIP sürümünde aynı ekrana
   `Baslat.bat` ile ulaşabilirsin.
3. Soldan bir sekme seç. Hazır gelen işaretleri kontrol et. Sıfırdan seçmek istersen
   arama ve filtre kapalıyken **Hiçbiri**’ne bas.
4. **Bu sekmeyi incele** ile yalnızca açık sekmede işaretli işlemleri gör.
   Birden fazla sekmeyi birlikte çalıştırmak için **Tüm sekmeleri incele**’yi seç.
5. Özetteki listeyi kontrol et. **Geri dön** veya **Esc** ile seçimlerini düzenleyebilirsin.
   **Başlat** listedeki işlemleri uygular. Geri yükleme tercihi alttaki düğmede görünür.

**Ctrl+F** ile ara. **Seçilenler** işaretli satırları gösterir. **Tümünü göster** bu filtreyi kaldırır.
**Önerilenler** ve **Hiçbiri** yalnızca ekrandaki listeyi etkiler. Aramayla gizlenen işaretli
satırlar özette görünür. Sekme değiştirince işaretlerin korunur.

İşlem günlüğünde yeşil satırlar tamamlanan adımları, sarılar uyarıları, kırmızılar hataları
gösterir. İşlem bitince açık dosyalarını kaydedip **Yeniden başlat**’ı seçebilirsin.

Kaynağından emin değilsen dosyayı çalıştırma. ZIP sürümünde arkada siyah bir pencere
açık kalırsa kapatma. Program onunla birlikte çalışıyor.

Kaynak kodu indirdiysen yalnızca görünümü denemek için proje klasöründe PowerShell'i açıp
`powershell.exe -NoProfile -STA -File .\tests\Test-InstallerUI.ps1 -Show` komutunu çalıştır.
**Önizleme** başlıklı pencerede cihaz bilgileri örnektir. **Başlat** örnek günlük gösterir,
**Geri dön** seçimlere döner. Kurulum, kaldırma ve yeniden başlatma işlemleri çalışmaz.

## Araçları yönet

Yeni EXE'de **Araçları yönet** bölümünden sol paneli, YASB'yi, Raycast'i, Monitör Paneli'ni,
AutoHotkey'i ve Windhawk'ı ayrı ayrı kontrol edebilirsin. **Kapalı** bu oturumdaki durumu
gösterir. **Bulunamadı** yazıyorsa uygulama özel bir konuma kurulmuş olabilir.
Başka bir pencerede işlem yaptıktan sonra **Yenile**'ye bas. Listede olmayan programları
kaldırmak için sağ üstten **Yüklü uygulamalar**'ı aç.

- **Kapat** sol panel, YASB ve Windhawk'a çıkış isteği gönderir. Diğer araçlar için
  kendi menülerinden nasıl çıkacağını gösterir. AutoHotkey'de yalnızca istediğin betiği kapat.
- **Devre dışı bırak** bağımsız Win11 Kit sol panelinin başlangıç kısayolunu yedekler.
  YASB'nin standart başlangıç kaydı varsa kendi komutuyla otomatik açılmasını kapatır.
  Raycast için **Settings → General → Open at Login** seçimini kaldır.
- **Kaldır…** ayrı kurulan uygulamalar için Windows'ta **Yüklü uygulamalar**'ı açar.
  Uygulamayı bulup **… → Kaldır** ile onayla. Pruva'yı silmek bu uygulamaları kaldırmaz.

Eski **Win11 Kit sol panelini** kaldırmak için önce paneli kapat ve varsa başlangıç kısayolunu
devre dışı bırak. **Kaldır…** yalnızca bağımsız panelin çalıştırılabilir dosyasını yedeğe taşır.
Sabitlenen simgeler, ayarlar ve Pruva'nın içindeki panel korunur. **Yedekler** ile dosyalara
ulaşabilirsin. Geri almak için `.bak` uzantısını çıkarıp `DesktopPanel.exe` dosyasını
`%LOCALAPPDATA%\Programs\Win11Kit\DesktopPanel\bin` klasörüne geri koy.
Otomatik açılmasını da istiyorsan kısayolu aynı şekilde `shell:startup` klasörüne geri taşı.

## Kısayollar

v1.4.0 ile gelen **Kısayollar** ekranını `Pruva.exe` ana menüsünden açabilirsin.
Seçtiğin uygulamalarda **Win+C** ile kopyalar,
**Win+V** ile yapıştırır, **Win+X** ile keser ve **Win+A** ile tümünü seçer.
Bu pencerelerde Win+V pano geçmişini açmaz. Tam ekranda eşlemeler devre dışıdır.

<p align="center">
  <img src="docs/screenshots/shortcuts.png" width="582" alt="Kısayollar ekranında örnek uygulama seçimleri ve kapalı başlangıç seçeneği">
</p>

1. **AutoHotkey v2** kurulu değilse **Kurulum ve bakım → Uygulama kur** bölümünde
   **Hiçbiri**’ne bas, yalnızca **AutoHotkey v2**’yi seç ve **Bu sekmeyi incele** ile devam et.
   Ardından ana menüye dön. ZIP sürümündeki kurulum tek başına kısayol tanımlamaz.
2. **Kısayollar**’ı aç. İlk kullanımda liste işaretsiz gelir. Örneğin **Epic Games Launcher**’ı
   işaretle. Bu seçim Epic oyunlarını kapsamaz. **+ Uygulama ekle** ile başka bir
   programın `.exe` dosyasını seçebilirsin. Aynı dosya adını kullanan tüm uygulamalar eşleşir.
3. Sonraki oturumlarda da etkin olsun istiyorsan **Windows açılınca çalıştır**’ı işaretle.
   Varsayılanı kapalıdır. **Uygula** seçimlerini kaydeder ve profili hemen çalıştırır.
   Pruva'yı kapatabilirsin. Başlangıç kapalıysa yeni oturumda tekrar **Uygula**’ya bas.

**Kapatmak için** **Seçimi temizle → Uygula** ile Pruva profilini ve kendi başlangıç
bağlantısını kapat. Yalnızca otomatik başlamayı kapatmak için başlangıç işaretini kaldırıp
**Uygula**’ya bas. Profil dosyaları `%LOCALAPPDATA%\Pruva\Shortcuts` altında kalır.
Mevcut kişisel AutoHotkey betiğin bağımsızdır. Aynı tuşları iki profilde birden etkinleştirme.

## Masaüstü panelleri

### Hazır masaüstü düzeni

1. **Kurulum ve bakım → Uygulama kur → Masaüstü düzeni** altında **Sadece bu ikisi**’ne
   bas. Bu sekmede yalnızca Raycast ve YASB işaretli kalır. Önceki uygulama seçimlerini
   de tutmak için **İkisini ekle**’yi kullan. İki düğme de diğer sekmeleri olduğu gibi bırakır.
2. **Bu sekmeyi incele**’ye bas. Liste doğruysa **Başlat**’ı seç.
   WinGet, Raycast için Microsoft Store
   kaynağını, diğerleri için WinGet kataloğunu kullanır. Mağaza engelliyse Raycast
   kurulamayabilir. Bu durumda günlükte [mağaza bağlantısını](https://apps.microsoft.com/detail/9PFXXSHC64H3)
   bulabilirsin. Üçüncü taraf uygulamaların yükleyicileri pakete dahil değildir.
3. Pruva ana ekranından **Masaüstü düzeni** seçeneğine tıkla. ZIP sürümünde
   **Masaustu.bat dosyasını göster** düğmesine basıp seçili dosyaya çift tıkla.
   YASB veya sol panel zaten açıksa önce kendi menüsünden çık.

Üstte sanal masaüstleri, etkin uygulama, saat, işlemci, bellek, ağ, parlaklık, ses ve pil
görünür. Güneş simgesi monitör panelini açar. Soldaki panelin büyüteci Raycast kuruluysa
onu, yoksa paketle gelen ayarlarda Windows aramasını açar.

İki panelden çıkmak için sol panelde **… → Exit panel** seç ve sistem tepsisinden
YASB'yi kapat. Hazır düzen ayrı bir YASB profili kullanır. Masaüstü düzeni otomatik başlatma
eklemez, görev çubuğunu gizlemez, kişisel kısayollarını veya sabitlediğin uygulamaları
başka bilgisayara taşımaz. AutoHotkey'i ayrıca seçmek yalnızca programı kurar.

### Panelleri ayrı kullanma

Pruva ana ekranından **Sol panel** veya **Ekran parlaklığı** seçeneğini açabilirsin.
İlk kullanımda panel dosyaları `%LOCALAPPDATA%\Pruva` altında pakete özel klasöre çıkar.
Sonraki açılışlar aynı dosyaları ve sabitlenmiş simgeleri kullanır. Yeni paket kendi
klasörünü oluşturur. Aşağıdaki dosya yolları ZIP sürümü içindir.

<p align="center">
  <img src="docs/screenshots/desktop-panel.png" height="333" alt="Solda çalışan uygulamaları ve sistem kısayollarını gösteren dikey panel">
  &nbsp;&nbsp;&nbsp;
  <img src="docs/screenshots/monitor-panel.png" width="358" alt="Harici monitör ve dizüstü ekranı için ayrı parlaklık kaydırıcıları">
</p>

### Dikey masaüstü paneli (isteğe bağlı)

Windows 11 x64'te `modules\desktop-ui\Preview.bat` dosyasına çift tıkla. Panel kurucudan
bağımsız çalışır ve yönetici izni istemez. Soldaki panel açık ve simge durumuna küçültülmüş
pencereleri gösterir. Araç pencerelerini ve tıklandığında odak almayan yardımcı pencereleri
listeden çıkarır. Sabitlediğin uygulamalar kapalıyken de görünür. Bir uygulamayı sabitlemek
için simgesine sağ tıkla, sırasını değiştirmek için başka bir sabit simgenin üzerine sürükle.

Varsayılan ayarla büyütülen pencereler panelin sağından başlar. Elle taşıdığın pencereler
panelle örtüşebilir. En alttaki **… → Exit panel** ile tüm panelleri kapatıp ayrılan alanı
geri alabilirsin. Panel Windows görev çubuğunun ayarlarını değiştirmez.
[Panel ayarları ve testleri](modules/desktop-ui/README.md) modül kılavuzunda.

### Monitör paneli (isteğe bağlı)

`modules\monitor-panel\Open.bat` dosyasına çift tıkla. Panel dizüstü ekranını ve bağlı
monitörleri otomatik bulur. Her karttaki kaydırıcı yalnızca o ekranın parlaklığını değiştirir.
Fare tekerleğini veya yön tuşlarını da kullanabilirsin. **F5** ile yeniden tara, **Esc** ile kapat.

Harici monitörün DDC/CI desteği açık olmalı. ASUS VA24EHF için mevcut Monitör Paneli
kuruluysa **ASUS denetimleri** düğmesiyle FreeSync, renk ve görüntü profillerine erişebilirsin.
Panel otomatik başlatma eklemez. [YASB güneş düğmesi ve teknik bilgiler](modules/monitor-panel/README.md)
ayrı kılavuzda.

## Geri alma

**Başlamadan önce geri yükleme noktası oluştur** seçeneği varsayılan olarak işaretlidir.
Windows normalde 24 saatte bir nokta oluşturur; araç bu sınırı yalnız bu adım için kaldırır,
sonra ayarı eski haline getirir. Noktayı ancak Windows yeni noktayı listelediğinde
"oluşturuldu" sayar. Oluşturulamazsa devam edip etmeyeceğini sorar. Seçeneği kaldırırsan veya
uyarıya rağmen devam edersen o çalıştırmanın geri yükleme noktası olmaz; özet bunu söyler.
Sonuç ekranında geri yükleme noktasının durumunu görebilirsin. Nokta oluşturulduysa
`Win+R` → `rstrui` ile **Win11 Kit öncesi** kaydını tarihine göre seçebilirsin.
Nokta oluşturulamayınca vazgeçersen seçtiğin işlemler başlamaz. Bu aşamada Sistem Koruması
açılmış olabilir.

Tek bir ayarı geri almak için geri yüklemeye gerek yok. Araç her ayarı değiştirmeden önce mevcut değerini okur,
zaten istenen değerdeyse dokunmaz, farklıysa eskisini kayıt dosyasına (`kayitlar/`) yazar:

| İşaret | Anlamı | Geri almak için |
|---|---|---|
| `~` | değişti: `eski -> yeni` | Kayıt Defteri Düzenleyicisi'nde (`regedit`) değeri eski haline getir |
| `+` | önceden yoktu, araç ekledi | o değeri sil |
| `=` | zaten böyleydi, dokunulmadı | bir şey yapma |

Servisler, zamanlanmış görevler, güç planı ve hazırda bekletme satırlarında geri alma komutu da yazar.

Kaldırılan bir uygulamayı geri istersen Microsoft Store'dan tekrar kurabilirsin.

## Dokunmadıkları (bilerek)

- **Windows Defender** ve **Windows Update**: kapatmak güvenlik açığı demek, hız kazancı da çok az.
- **Edge**: kaldırılırsa Windows'un bazı parçaları ve WebView2 kullanan programlar bozulabiliyor.
  Onun yerine arka planda çalışması kapatılıyor.
- **Microsoft Store, Uygulama Yükleyici (winget), Hesap Makinesi, Fotoğraflar, Not Defteri, Paint, Ekran Alıntısı Aracı.**

## Listeyi değiştirmek

EXE kendi listelerini kullanır. Değişiklik yapmak için ZIP sürümündeki
`ayarlar/` klasörünü düzenle ve `Baslat.bat` ile çalıştır.

- `uygulamalar.json`: kurulacak programlar. Yeni program eklemek için Windows'ta `winget search programadı`
  yazıp çıkan **Id**'yi `"winget": ["Id"]` olarak ekle. `"secili": true` olanlar baştan işaretli gelir.
- `kaldirilacaklar.json`: kaldırılacak Windows uygulamaları. Paket adını görmek için PowerShell'de
  `Get-AppxPackage | Select Name` yaz.

## Notlar

- Kayıtları **Kaydı aç** düğmesinden bulabilirsin. EXE sürümünde kayıtlar
  `%LOCALAPPDATA%\Pruva\kayitlar` altında, ZIP sürümünde `kayitlar/` klasöründedir.
  Hata bildirirken yalnızca ilgili satırları paylaş. Bilgisayar adını, kullanıcı adını ve kişisel
  dosya yollarını önce gizle.
- Ayarlar Windows'a giriş yaptığın hesaba uygulanır. Yönetici izni sorulduğunda başka bir hesabın
  şifresini giriyorsan, kişisel ayarlar (görsel efektler, fare vb.) o hesaba gider.
- Windows PowerShell 5.1 ile çalışır; ayrıca bir şey kurmaya gerek yok.

## Yardım ve geri bildirim

Önce [mevcut bildirimlere](https://github.com/slymanmrcan/win-utility/issues) göz at.
Aynı konu yoksa uygun formu seç.

- [Hata bildir](https://github.com/slymanmrcan/win-utility/issues/new?template=01-bug.yml)
- [Özellik öner](https://github.com/slymanmrcan/win-utility/issues/new?template=02-feature.yml)
- [Soru sor](https://github.com/slymanmrcan/win-utility/issues/new?template=03-question.yml)
- [Belge düzeltmesi öner](https://github.com/slymanmrcan/win-utility/issues/new?template=04-documentation.yml)

Bu formlar herkese açık. Güvenlik açıkları için
[güvenlik bildirimi yönergesini](https://github.com/slymanmrcan/win-utility/security/policy) izle.
Kod veya belge göndermek için [katkı rehberine](https://github.com/slymanmrcan/win-utility/blob/main/CONTRIBUTING.md) bak.
Tüm proje alanlarında [topluluk kuralları](https://github.com/slymanmrcan/win-utility/blob/main/CODE_OF_CONDUCT.md) geçerlidir.

## Geliştirme ve lisans

Kaynak depoda `powershell.exe -NoProfile -File .\scripts\Build-Release.ps1` komutu testleri
çalıştırır, panelleri derler ve `dist` klasörüne `Pruva.exe`, ZIP ve iki SHA-256 dosyasını yazar.
Bu işlem gerçek kurulumu başlatmaz. Proje [MIT lisanslıdır](LICENSE).

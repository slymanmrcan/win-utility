<h1 align="center">Win11 Kit</h1>

<p align="center">
  Windows 11'de uygulama kur, gereksiz dosyaları temizle ve performans ayarlarını tek pencereden yönet.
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
  · <a href="#masaüstü-panelleri">Paneller</a>
  · <a href="#geri-alma">Geri alma</a>
  · <a href="https://github.com/slymanmrcan/win-utility/issues/new/choose">Geri bildirim</a>
</p>

<p align="center">
  <img src="docs/screenshots/installer.png" width="880" alt="Win11 Kit kurulum ekranında seçili uygulamalar, işlem kategorileri ve geri yükleme seçeneği">
</p>

## İndir

[Son sürümden](https://github.com/slymanmrcan/win-utility/releases/latest) adı
`windows-x64.zip` ile biten dosyayı indir ve tamamını klasöre çıkar. İki bağımsız panel
derlenmiş olarak gelir. Kurucuyu çalıştırmadan da panelleri açabilirsin.

İndirmeyi doğrulamak için aynı sürümdeki `.sha256` dosyasını da indir. PowerShell'de
`Get-FileHash .\Win11-Kit-v1.1.0-windows-x64.zip -Algorithm SHA256` komutunun verdiği değeri
dosyadaki ilk değerle karşılaştır. Başka bir sürüm için dosya adını değiştir.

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

Terminal bilgisi gerekmez, her şey pencereden yapılır.

1. Bu klasörü Windows bilgisayara kopyala (USB, bulut, ne olursa). Zip olarak geldiyse **önce klasöre çıkar**.
2. `Baslat.bat` dosyasına çift tıkla, yönetici izni sorulunca **Evet** de.
   (Bir anlığına siyah pencere görünüp kapanır, normal.)
3. Sol menüden bölüm seç. Uygulama kartına veya işlem satırına tıklayarak seçim yap.
   **Ctrl+F** ile o bölümde ad veya açıklama ara. **Seçilenler** yalnızca işaretlediklerini gösterir.
   **Tümünü göster** ile filtreyi kaldırabilirsin. Arama ve bölüm değişiklikleri seçimlerini korur.
   **Önerilenler** ve **Hiçbiri**, filtre açıkken de bölümün tamamına uygulanır.
   Menüdeki sayılar her bölümde kaç seçenek işaretlediğini gösterir. Alttaki toplamı kontrol et,
   **Başlat**'a bas ve onayla.
4. Aynı pencerede ilerleme çubuğu ve yapılanların listesi akar: yeşil = tamam, sarı = uyarı,
   kırmızı = olmadı. Bir seçeneğin tek bir adımı bile yapılamazsa o seçenek kırmızı görünür;
   hemen üstündeki sarı satırlar hangi adım olduğunu ve nedenini yazar.
5. Bitince **Yeniden başlat** düğmesine bas.

Sürüm dosyaları dijital imzasızdır. Windows bir uyarı gösterirse indirme kaynağını ve
ZIP'in SHA-256 değerini kontrol et. Kaynağından emin değilsen dosyayı çalıştırma.
Arkada siyah bir pencere açık kalırsa kapatma. Program onunla birlikte çalışıyor.

Kaynak kodu indirdiysen yalnızca görünümü denemek için proje klasöründe PowerShell'i açıp
`powershell.exe -NoProfile -STA -File .\tests\Test-InstallerUI.ps1 -Show` komutunu çalıştır.
**Önizleme** başlıklı pencerede cihaz bilgileri örnektir. **Başlat** örnek günlük gösterir,
**Geri dön** seçimlere döner. Kurulum, kaldırma ve yeniden başlatma işlemleri çalışmaz.

## Masaüstü panelleri

### Hazır masaüstü düzeni

Bu özellik için içinde `Masaustu.bat` bulunan güncel paketi kullan. İlk yayımlanan
`v1.1.0` ZIP'inde bu dosya yok. Klasörün tamamını kendi bilgisayarında sakla.

1. İnternete bağlan ve `Baslat.bat` dosyasını aç. **Uygulama kur → Masaüstü düzeni**
   altında **Yalnızca düzen**, tüm bölümlerdeki seçimleri temizleyip sadece **Raycast**
   ve **YASB** kutularını işaretler. Geri yükleme tercihini korur. **Seçime ekle** ise
   diğer işaretleri korur. İki uygulamayı ayrı ayrı da seçebilirsin.
2. **Başlat** ile onaylayınca WinGet uygulamaları indirir. Raycast için Microsoft Store
   kaynağını, diğerleri için WinGet kataloğunu kullanır. Mağaza engelliyse Raycast
   kurulamayabilir. Bu durumda günlükte [mağaza bağlantısını](https://apps.microsoft.com/detail/9PFXXSHC64H3)
   bulabilirsin. Kurulum dosyaları ZIP'e dahil değildir.
3. Sonuçta **Masaustu.bat dosyasını göster** düğmesine bas. Açılan klasörde seçili dosyaya
   normal kullanıcı olarak çift tıkla. YASB veya sol panel zaten açıksa önce kendi
   menüsünden çık. Yeniden başlattıktan sonra düzeni açmak için yalnızca `Masaustu.bat` yeter.

Üstte sanal masaüstleri, etkin uygulama, saat, işlemci, bellek, ağ, parlaklık, ses ve pil
görünür. Güneş simgesi monitör panelini açar. Soldaki panelin büyüteci Raycast kuruluysa
onu, yoksa paketle gelen ayarlarda Windows aramasını açar.

İki panelden çıkmak için sol panelde **… → Exit panel** seç ve sistem tepsisinden
YASB'yi kapat. Hazır düzen ayrı bir YASB profili kullanır. Win11 Kit otomatik başlatma
eklemez, görev çubuğunu gizlemez, kişisel kısayollarını veya sabitlediğin uygulamaları
başka bilgisayara taşımaz. AutoHotkey'i ayrıca seçmek yalnızca programı kurar.

### Panelleri ayrı kullanma

İki panel de kurucudan bağımsız çalışır. Aşağıdaki görüntülerde örnek uygulamalar ve
ekran değerleri kullanıldı.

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

Listeler `ayarlar/` klasöründe, düz JSON dosyaları:

- `uygulamalar.json`: kurulacak programlar. Yeni program eklemek için Windows'ta `winget search programadı`
  yazıp çıkan **Id**'yi `"winget": ["Id"]` olarak ekle. `"secili": true` olanlar baştan işaretli gelir.
- `kaldirilacaklar.json`: kaldırılacak Windows uygulamaları. Paket adını görmek için PowerShell'de
  `Get-AppxPackage | Select Name` yaz.

## Notlar

- Her çalıştırmanın kaydı `kayitlar/` klasörüne yazılır (bitince **Kaydı aç** düğmesiyle de açılır).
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
çalıştırır, iki paneli derler ve `dist` klasörüne ZIP ile SHA-256 dosyasını yazar.
Bu işlem gerçek kurulumu başlatmaz. Proje [MIT lisanslıdır](LICENSE).

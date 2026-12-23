# DeskMate

[English](README.md) · **Türkçe**

Öğrenciler için macOS ders ve çalışma takip uygulaması. Tamamen çevrimdışı çalışır; hesap gerektirmez.

![Ana sayfa](docs/tr/ana-sayfa.png)

| Ders Çalış | Ders Programı |
| --- | --- |
| ![Ders Çalış](docs/tr/ders-calis.png) | ![Ders Programı](docs/tr/program.png) |

Ekran görüntülerindeki veriler örnektir.

## Özellikler

- **Türkçe ve İngilizce:** varsayılan olarak Mac’in dilini izler; Ayarlar’dan değiştirilebilir.
- **Dersler ve teslimler:** vize, final, quiz, proje ve ödev kayıtları; bir gün veya iki saat önce hatırlatma.
- **Takvim:** bir güne sınav, teslim veya çalışma kaydı ekleme.
- **Ders çalışma sayacı:** 1–180 dakika, sade görünüm, menü çubuğu sayacı, sağ altta küçük sayaç.
- **Çalışma planı:** önümüzdeki üç haftada teslim ya da sınav varsa günde kaç dakika çalışman gerektiğini gösterir. Her türün sabit bir hedefi vardır (final 10 saat, vize 7, proje 8, ödev 3, quiz 2); o derse son iki haftada çalıştığın süre düşülür.
- **İstatistikler:** hafta, son 30 gün, ay ve dönem; ders renklerine göre grafikler.
- **Ders programı ve devamsızlık:** katılım işaretleme ve kalan devamsızlık hakkı.
- **Notlar:** sabitlenebilen kişisel notlar ve haftalık hatırlatmalar.
- **Yedekleme:** JSON dışa aktarma ve geri yükleme, otomatik yedek geçmişi, dönem arşivi.

## Kurulum

macOS 12 veya sonrası; Apple Silicon ve Intel.

1. [Releases](../../releases) sayfasından `DeskMate-macOS.dmg` dosyasını indir.
2. DeskMate simgesini Applications klasörüne sürükle.
3. Uygulama Apple Developer ID ile imzalı ve noter onaylı değildir. İlk açılışta uyarı çıkarsa Sistem Ayarları → Gizlilik ve Güvenlik → **Yine de Aç** seçeneğini kullan.

Pencereyi kapatmak uygulamayı kapatmaz; sayaç menü çubuğunda çalışmaya devam eder. Çıkmak için ⌘Q kullan.

## Veriler

Kayıtlar yalnızca kendi Mac'inde tutulur:

```
~/Library/Application Support/DersOdak/data.json
```

Klasör adı, eski kayıtların korunması için `DersOdak` olarak kalmıştır. Güncellemeden önce Ayarlar'dan yedek al.

## Kaynaktan derleme

Xcode Command Line Tools gerekir.

```bash
cd macOS
zsh build.command
```

DMG ve ZIP paketlemek için:

```bash
zsh package-dmg.command
```

## Testler

`macOS/` klasöründen çalıştır. Node 22 veya sonrası gerekir; `ui-preview.cjs` ayrıca Google Chrome ister.

```bash
node tests/smoke.cjs
```

```bash
node tests/features.cjs
```

```bash
node tests/ui-preview.cjs
```

```bash
python3 tests/native-check.py && /tmp/DersOdak-NativeTests.app/Contents/MacOS/DersOdak
```

## Lisans

[MIT](LICENSE). Plus Jakarta Sans yazı tipi [SIL Open Font License](macOS/fonts/OFL.txt) ile dağıtılır.

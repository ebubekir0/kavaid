# Öğren Bölümünü Diğer Dillerde Açma Planı

Yazıldı: 5 Aralık 2026 (Opus). Uygulama: Sonnet, adım adım.
Hedef sürüm: 7.3.0 (üretici kodu işiyle birlikte).

## Durum (5 Aralık 2026)

Yapıldı:
- `tool/i18n/build_book_glosses.py` (anlam + `--meta` ad çevirisi + `--sample`), `tool/i18n/check_book_glosses.py` (denetim, `available`, `--review` CSV).
- `assets/books/books_meta.json`: 4 raf + raftaki 30 kitabın Türkçe ad/açıklama/yazarı (`aglayan_deve` rafta yok, dışarıda). pubspec'e eklendi.
- Uygulama: `lib/services/learn_language.dart`; `main.dart` sekme + açılışta meta yükleme; `learning_screen.dart`, `interactive_book_screen.dart` çok dilli; abonelik maddesi ve tanıtım sayfası; 15 yeni ARB anahtarı (`learn*`) 12 dilde; `test/learn_language_test.dart`.
- Plandan sapma: sekme `glossLangs` değil, **`available[dil]` boş değilse** açılır. Anlamlar üretilmeden yayınlanan bir sürümde diğer dillerde boş Öğren ekranı çıkmaz.

Model/anahtar (kullanıcı kararı, 5 Ara): lehçe çeviriyle aynı — `gemini-3-flash-preview`, thinkingLevel MINIMAL, anahtar `dart_defines.json`.

Bekleyen: Adım 2'deki üretim (sıra tablosu #1'den itibaren), meta çevirileri, telefonda test, inceleme CSV'leri.

## Amaç

Türkçede çalışan "Öğren" sekmesini (32 etkileşimli hikâye, kelimeye dokununca anlam + Arapça ses) **sözlük anlam dili** en, id, ms, ur olan kullanıcılara da açmak. Türkçedeki akış, kilit/ücretsiz düzeni ve **ses sistemi aynen** kalır.

## Mevcut durum (incelendi)

| Parça | Nerede | Not |
| --- | --- | --- |
| Sekme gizleme | `lib/main.dart:1121` (stack indeksleri), `lib/main.dart:1574` (alt menü öğesi) | İkisi de `LanguageService().isTurkishUi` |
| Raf ve kitap listesi | `lib/screens/learning_screen.dart:63-510` (`_shelves`) | Başlık, açıklama, yazar, raf adları sabit Türkçe |
| "Ücretsiz İçerikler" filtresi | `learning_screen.dart` ~615. satır: `s.title != "Ücretsiz İçerikler"` | **Başlık metniyle karşılaştırıyor.** Başlık çevrilince bozulur → sabit `id` ile karşılaştırılmalı |
| Kilit | `purchaseManager.canAccessContent(bookId, isFree)` | Dilden bağımsız, dokunma |
| Okuyucu | `lib/screens/interactive_book_screen.dart:85` | `assets/books/<kitap>/full_book.json` yükler, `item['turkce']` gösterir (582. satır) |
| Okuyucu sabit yazıları | `interactive_book_screen.dart:115, 214, 219, 249, 276, 334` | "Görünüm Ayarları", "Yazı Boyutu", "Harekeleri Göster", "Okuma Hızı", "Kitap içeriği hazırlanıyor...", hata mesajı |
| Abonelik maddesi | `lib/screens/subscription_screen.dart:441` | `ogrenKismindakiTumMateryallereErisim` yalnız Türkçede |
| Tanıtım ekranı | `lib/widgets/app_intro_screen.dart:117, 148` | Öğren tanıtımı yalnız Türkçede |
| Eski satın alınan kitaplar | `PurchasedBooksScreen`, `legacy_book_texts_screen.dart` | Kitab'ul Kıraa, Teysir, Siyer-i Nebi |

İçerik: 32 kitap, 6.267 kelime (4.418 farklı Arapça+anlam çifti), Türkçe anlamlar toplam ≈48 bin karakter.

### Ses sistemi: değişmeyecek

`lib/services/tts_service.dart` + `lib/services/audio_packs.dart`:
- Kitap açılınca `AudioPacks.ensure(bookId)` Firebase Storage'dan `audio/<kitap>.zip` indirir (kaynak: `content/audio_packs/`), telefona açar.
- Kelimeye dokununca dosya adı `md5(arapça metin).mp3` ile bulunur. Yoksa telefonun TTS sesine düşer.
- Ses **yalnız Arapça metne bağlı**. Anlam dili ne olursa olsun aynı zip, aynı dosya çalışır. Yeni ses üretmeye, yeni zip yüklemeye, Storage kuralına dokunmaya gerek yok.

**Kesin kural:** `full_book.json` içindeki `arapca` alanları ve kelime sırası değiştirilmez. Bir harf, hareke ya da noktalama değişirse md5 değişir ve o kelimenin sesi kaybolur. Anlamlar ayrı dosyaya yazılır (aşağıda).

## Kapsam kararları (varsayılanlar, kullanıcı aksini söylemedikçe)

1. **Hangi dil?** Arayüz dili değil, **sözlük anlam dili** (`DictionaryLanguage.current` / `EmbeddedWords.meaningLang()`). Sözlük zaten bu mantıkla çalışıyor: bn/uz/az/ru/fr/de arayüzlü kullanıcıların anlam dili `en` olur, onlar İngilizce anlamları görür. Böylece 4 dil (en, id, ms, ur) üretmek 10 arayüz dilini kapsar.
2. **Arapça anlam dili (`ar`)**: Öğren sekmesi kapalı kalır (Arapça metne Arapça kelime anlamı vermek ayrı bir iş).
   **Güncelleme (29 Aralık 2026):** bu sözlük dili kaldırıldı. Arapça arayüzün sözlüğü İngilizce olduğu için 1. maddedeki
   kurala göre Öğren sekmesi Arapça arayüzde de İngilizce anlamlarla açıktır.
3. **Ücretsiz/premium**: Türkçedekiyle aynı (6 ücretsiz, gerisi premium). `isFree` değerleri değişmez.
4. **Eski satın alınan kitaplar** (Kitab'ul Kıraa, Teysir, Siyer-i Nebi): yalnız Türkçede kalır. "Satın Aldıklarım" düğmesi diğer dillerde gizlenir.
5. **Türkiye'ye özgü hikâyeler** (Mimar Sinan, Barbaros, Sadaka Taşı, Mevlana): hepsi kalır, adları çevrilir. Kullanıcı çıkarmak isterse `books_meta.json` içinde o dil için `"hidden": true` yazmak yeterli olacak.

## Adım 1: Anlam dosyalarının biçimi

Her kitap için, her dilde ayrı dosya:

```
assets/books/<kitap>/gloss_en.json
assets/books/<kitap>/gloss_id.json
assets/books/<kitap>/gloss_ms.json
assets/books/<kitap>/gloss_ur.json
```

Biçim (full_book.json'daki `kelimeler` listesiyle **aynı uzunlukta ve aynı sırada**; `newline` öğesi için boş metin):

```json
{
  "book_id": "hz_yusuf",
  "lang": "en",
  "source_hash": "<full_book.json kelimeler listesinin sha1'inin ilk 12 hanesi>",
  "glosses": ["was", "Yusuf", "upon him", "peace", "the most beautiful", "..."]
}
```

- `source_hash`, Arapça metin sonradan değişirse eski anlam dosyasının sessizce kaymasını önler. Uygulama hash'i kontrol etmez; doğrulama betiği eder.
- Türkçe için ayrı dosya yok, `full_book.json` içindeki `turkce` kullanılmaya devam eder.
- `pubspec.yaml` içinde `assets/books/` klasörleri zaten tanımlı mı kontrol et. Tanımlı değilse her kitap klasörü listelenmiştir; yeni dosyalar aynı klasörde olduğu için ek satır gerekmez. `flutter build` sonrası bir kitabı `en` ile açarak doğrula.

## Adım 2: Anlam üretme betiği

Yeni dosya: `tool/i18n/build_book_glosses.py`. Mevcut i18n betiklerinin kalıbını izler (`GEMINI_API_KEY` ortam değişkeni, `os.environ.get('GEMINI_API_KEY') or sys.exit(...)`; model `gemini-3.8-flash`, `ar_pipeline.py` ile aynı).

Kullanım (kavaid klasöründen):

```
python tool/i18n/build_book_glosses.py --langs en id ms ur            # hepsi
python tool/i18n/build_book_glosses.py --langs ur --books hz_yusuf    # tek dil, tek kitap
python tool/i18n/build_book_glosses.py --langs en --force             # var olanın üstüne yaz
```

Akış:
1. `assets/books/*/full_book.json` dosyalarını oku. `kitab_kiraah_1`, `kitab_kiraah_2`, `taysir_sira`, `siyer_nebi` **atlanır** (eski kitaplar, karar 4). `full_book.json` olmayan klasörleri atla.
2. Kelime listesini `newline` öğelerine göre cümle/paragraf parçalarına böl (her parça ≤ 60 kelime; paragraf uzunsa nokta `.`, `،`, `؟` ile biten kelimeden böl).
3. Her parça için tek istek. İstemde:
   - Kitap adı ve parçanın tam Arapça metni (bağlam için).
   - Numaralı kelime listesi: `[i] arapça — türkçe ipucu`.
   - Talimat: "Her kelimenin **bu cümledeki** anlamını hedef dilde kısa ver (1–4 kelime). Türkçe yalnızca ipucudur, Türkçeden çevirme; Arapça cümleden anlam çıkar. Kelimenin sonundaki noktalama varsa (`.` `،` `؟` `!`) anlamın sonuna hedef dilin karşılığını koy. Özel adları hedef dildeki yerleşik biçimiyle yaz (Yusuf → Joseph değil, İslami bağlamda en: Yusuf; id/ms: Yusuf; ur: یوسف). Açıklama yazma."
   - Dil notları: `ur` → Urduca (Arap harfli), kısa; `ms` → Malezya Malaycası, Endonezce sözcük kullanılmaz (ör. "boleh" kullanılır, "bisa" kullanılmaz; "kereta" kullanılır, "mobil" kullanılmaz); `id` → standart Endonezce.
   - Çıktı JSON şeması: `{"glosses": [{"i": 0, "g": "..."}, ...]}` (Gemini `response_mime_type: application/json` + `response_schema`).
4. Dönen listeyi doğrula: her `i` bir kez, eksiksiz, boş anlam yok. Hata varsa o parçayı 2 kez daha dene; yine olmazsa `content/book_glosses/errors_<dil>.jsonl` dosyasına yaz, kitabı yazma.
5. Kitap bitince `gloss_<dil>.json` yaz. İlerleme `content/book_glosses/progress.json` dosyasında (kitap+dil → tamam/hata) tutulur, betik yeniden çalışınca tamam olanları atlar (`--force` hariç).
6. Paralellik: aynı anda en çok 4 istek. 429 gelirse üstel bekleme.

Maliyet: 4 dil × ≈6.300 kelime, parça başına ≈1–2 bin token; toplam birkaç dolardan az. Batch API'ye gerek yok.

## Adım 3: Doğrulama betiği

Yeni dosya: `tool/i18n/check_book_glosses.py`. Her kitap ve dil için:
- `gloss_<dil>.json` var mı, `glosses` uzunluğu `kelimeler` uzunluğuna eşit mi, `source_hash` güncel mi.
- `newline` konumlarında boş, `word` konumlarında boş olmayan değer.
- Yazı sistemi: `ur` anlamlarının ≥%90'ı Arap harfli; `en/id/ms` anlamlarında Arap harfi yok (özel ad hariç olmamalı, çünkü Latin yazılır).
- Türkçe sızıntısı: `ç ğ ı ş ö ü İ` harfi geçen anlam sayısı (en/id/ms için 0 olmalı) ve sık Türkçe kelimeler (`ve`, `bir`, `için`, `idi`, `onun`).
- `ms` ile `id` dosyaları %95'ten fazla aynıysa uyarı (Malayca ayrı üretilmemiş olabilir).
- Çıktı: konsola özet + `content/book_glosses/report.md`.

Yalnız hatasız kitaplar uygulamada gösterilir (Adım 5'teki `available` listesi bu rapordan üretilir).

## Adım 4: Kitap adları ve açıklamaları

Yeni dosya: `assets/books/books_meta.json`. `_shelves` listesindeki sabit kitap bilgileri buraya taşınır:

```json
{
  "shelves": [
    {"id": "free",     "title": {"tr": "Ücretsiz İçerikler", "en": "Free", "id": "Gratis", "ms": "Percuma", "ur": "مفت"}},
    {"id": "beginner", "title": {"tr": "Giriş Seviyesi", "en": "Beginner", "...": "..."}},
    {"id": "intermediate", "title": {"...": "..."}},
    {"id": "advanced", "title": {"...": "..."}}
  ],
  "books": {
    "hz_yusuf": {
      "title": {"tr": "Hz. Yusuf ve Kardeşleri", "en": "Prophet Yusuf and His Brothers", "...": "..."},
      "description": {"tr": "...", "en": "...", "...": "..."},
      "author": {"tr": "Kıssalar", "en": "Stories of the Prophets", "...": "..."},
      "hidden": []
    }
  },
  "available": {"en": ["hz_yusuf", "..."], "id": ["..."], "ms": ["..."], "ur": ["..."]}
}
```

- Raf içerikleri (hangi kitap hangi rafta, `id`, `arabicTitle`, `thumbnail`, `level`, `wordCount`, `isFree`, `bookId`) `learning_screen.dart` içinde kalabilir; yalnız `title/description/author` metinleri ve raf adları meta dosyadan okunur. Bu, değişikliği küçük tutar.
- `LibraryCategory`'ye `id` alanı ekle; "Ücretsiz İçerikler" filtresi `s.id != 'free'` olsun.
- Meta metinlerini Adım 2'deki betiğe `--meta` seçeneği olarak ekle (Türkçe başlık+açıklamadan 4 dile, tek istekte). `available` listesini `check_book_glosses.py` yazar.
- Türkçe metinler birebir şimdiki metinler olmalı (kopyala, değiştirme).

## Adım 5: Uygulama değişiklikleri

1. **Dil yardımcısı** (yeni, küçük): `lib/services/learn_language.dart`
   - `static const glossLangs = {'en', 'id', 'ms', 'ur'};`
   - `static String get lang => DictionaryLanguage.current.value;`
   - `static bool get isEnabled => lang == 'tr' || glossLangs.contains(lang);`
   - `books_meta.json` bir kez yüklenip önbelleğe alınır; `isBookAvailable(bookId)` → `tr` ise true, değilse `available[lang]` içinde mi.
2. **Sekme**: `main.dart:1121` ve `main.dart:1574`'teki `LanguageService().isTurkishUi` → `LearnLanguage.isEnabled`. Anlam dili değişince ağaç zaten yeniden kuruluyor (`DictionaryLanguage.current`), ama seçili sekme indeksi taşabilir: sekme sayısı azalırsa seçili indeksi 0'a çek (mevcut kodda bu durumun nasıl ele alındığını kontrol et; admin sekmesi için benzer bir mantık var mı bak).
3. **learning_screen.dart**:
   - Raf adı, kitap adı, açıklama, yazar `books_meta.json`'dan, `LearnLanguage.lang` ile; o dilde yoksa `en`, o da yoksa `tr`.
   - `tr` dışında `isBookAvailable` false olan kitaplar listeden çıkar; boş kalan raf gizlenir.
   - `tr` dışında "Satın Aldıklarım" düğmesi gizlenir (karar 4).
   - Diğer sabit Türkçe yazılar (ör. `"Önce kayıt olup giriş yapmalısınız."`, `"Okumaya Başla"`, kilit diyaloğu, seviye/kelime sayısı etiketleri) ARB anahtarına taşınır.
4. **interactive_book_screen.dart**:
   - `_loadBook` içinde `lang != 'tr'` ise `assets/books/<kitap>/gloss_<lang>.json` yüklenir; `glosses[i]` her kelimenin `turkce` alanının yerine konur (iç alan adı `meaning` olarak yeniden adlandırılabilir, `turkce` kullanımı 582. satırda). Dosya yoksa ya da uzunluk tutmazsa hata ekranı değil, Türkçeye değil **İngilizceye** düş; o da yoksa mevcut hata mesajı.
   - Sabit yazılar (115, 214, 219, 249, 276, 334. satırlar) ARB'ye.
   - Anlam metninin yönü: `ur` için `TextDirection.rtl` ve Urduca yazı tipi (sözlük ekranında Urduca için kullanılan yazı tipi neyse onu kullan; şu an 653. satırda `TextDirection.ltr` sabit).
   - Ses kodu (`_ttsService.setBookId`, `speak(item['arapca'])`) **değişmez**.
5. **subscription_screen.dart:441**: `isTurkishUi` → `LearnLanguage.isEnabled`. Kur'an satırı (443) olduğu gibi kalır.
6. **app_intro_screen.dart:117, 148**: Öğren tanıtımı `LearnLanguage.isEnabled` ile. Tanıtım görseli Türkçe metin içeriyorsa diğer dillerde o sayfayı gösterme.
7. **ARB**: yeni anahtarlar `app_tr.arb`'ye (şablon) eklenir, sonra 12 dosyanın hepsine çevirisi. `flutter gen-l10n` çalıştır. Sabit metin taşınırken Türkçe karşılığı birebir aynı kalmalı.
8. **Analitik**: Öğren ekranında kitap açılış olayı varsa (`turkce_analytics_service.dart` içinde bak) parametrelere `lang` ekle; Türkçe akışı bozma.

## Adım 5b: Urduca arayüz düzeltmeleri

Kullanıcı bildirdi (5 Ara): Urduca metinlerde, özellikle alt kısımda arayüz bozuluyor. Kesin yeri kullanıcının ekran görüntüsüyle doğrula; görüntü yoksa telefonda Urduca arayüzde aşağıdaki yerleri tek tek gez.

Olası neden (kodda görüldü): uygulamada Urduca için hiçbir yerde ayrı yazı tipi ya da satır yüksekliği yok (`Nastaliq` hiç geçmiyor). Telefon Urducayı sistemin Nastaliq yazı tipiyle çiziyor. Bu yazı tipinin harfleri Latin harflerinden çok daha uzun, aşağı sarkıyor. Sabit yükseklikli kutularda (alt menü, 40 px'lik Sözlük/Emsile seçici, düğmeler, kartlar) harflerin alt kısmı kesiliyor ya da taşıyor.

Yapılacaklar:
1. `pubspec.yaml`'a Noto Nastaliq Urdu yazı tipini asset olarak ekle (Google Fonts'tan indirmek yerine pakete koy; internetsiz de çalışsın). `assets/fonts/` içinde zaten varsa onu kullan.
2. `main.dart`'taki `ThemeData` içinde, arayüz dili `ur` iken `fontFamily` (ya da `textTheme.apply(fontFamily: ...)`) olarak bu yazı tipini ver. Satır yüksekliği `height: 1.6–1.8` olsun. Değeri telefonda bakarak seç.
3. Kesilen sabit yükseklikleri bul: `grep -n "height: [0-9]" lib/main.dart lib/screens/home_screen.dart lib/widgets/*.dart`. Öncelik: alt menü (`BottomNavigationBar` etiketleri, `selectedFontSize/unselectedFontSize`), `home_screen.dart:1945` civarındaki `height: 40` seçici, abonelik ekranı düğmeleri, tanıtım ekranı. `ur` iken yüksekliği artır ya da `height` yerine `minHeight` kullan. Türkçe görünüm değişmemeli.
4. Kod içinde `GoogleFonts.outfit(...)`, `GoogleFonts.inter(...)` gibi sabit Latin yazı tipiyle çizilen ve Urduca metin gösteren yerler tema yazı tipini ezer. `ur` iken bunları Nastaliq'e çeviren küçük bir yardımcı yaz (ör. `AppFonts.ui(style)`: dil `ur` ise `fontFamily: 'NotoNastaliqUrdu'` + yükseklik, değilse verilen stil). Öncelikle alt menü, Öğren ekranı ve okuyucu.
5. Okuyucudaki anlam balonu (`interactive_book_screen.dart`, `_buildTextSpans`): `ur` anlamı için `textDirection: rtl`, Nastaliq yazı tipi, `maxWidth: 130` → 160. Balon kelimenin üstünde `bottom: 25` ile duruyor; uzun Nastaliq satırında üstteki satıra binebilir, `ur` için okuyucu satır yüksekliğini (`height: 2.5`) 3.0 yap ve telefonda bak.
6. Kontrol: Urduca arayüzde sözlük, çeviri, Öğren, profil, abonelik ve tanıtım ekranlarının ekran görüntüsünü al. Hiçbir harfin alt kısmı kesilmemeli. Aynı ekranlar Türkçede önceki sürümle aynı görünmeli.

## Adım 6: Kontrol

1. `python tool/i18n/check_book_glosses.py` → hatasız.
2. `flutter analyze` (Flutter yolu için hafızadaki "Flutter kurulumu" notuna bak; PATH'te değil).
3. Telefonda (adb ile kablolu bağlı) test sürümü kur ve şu senaryoları dene:
   - Türkçe arayüz + Türkçe anlam: Öğren ekranı **önceki sürümle birebir aynı** (raf adları, kitaplar, Satın Aldıklarım, kilitler, ses).
   - İngilizce arayüz: sekme görünür, kitap adları İngilizce, kelimeye dokununca İngilizce anlam + Arapça ses (önceden indirilmiş zip'ten; uçak modunda da çalışmalı).
   - Urduca: anlamlar sağdan sola, Nastaliq/Urduca yazı tipiyle düzgün.
   - Endonezce ve Malayca: anlamlar ayrı ve doğru dilde.
   - Bengalce arayüz: İngilizce anlamlarla çalışıyor.
   - Anlam dili Arapça: sekme yok, uygulama çökmüyor, seçili sekme kaymıyor.
   - Premium olmayan hesap: 6 ücretsiz kitap açık, diğerleri kilitli ve abonelik ekranına gidiyor.
   - Kitap açıkken anlam dilini değiştirip geri dönme: çökme yok.
4. Yerel inceleme: her dil için 2 kitap (`hz_yusuf` ve bir orta seviye kitap) anlamlarını `content/book_glosses/review_<dil>.csv` olarak dışa aktar (Arapça, Türkçe ipucu, yeni anlam). Kullanıcı bunu yerel ortağa gönderir. Gelen düzeltmeler betiğe `--apply-review` ile işlenir (CSV'deki düzeltilmiş sütunu ilgili gloss dosyasına yazar).

## Sıra ve kontrol noktaları

| # | İş | Bitti sayılır |
| --- | --- | --- |
| 1 | `build_book_glosses.py` yaz, yalnız `hz_yusuf` için `en` üret | Dosya var, uzunluk tutuyor, anlamlar elle bakınca doğru |
| 2 | **Kullanıcıya 20 satırlık örnek göster, onay al** | Kullanıcı istem kalitesini onayladı |
| 3 | 28 kitap × 4 dil üret | `progress.json` hepsi tamam |
| 4 | `check_book_glosses.py` | Rapor temiz |
| 5 | `books_meta.json` + meta çevirileri | Türkçe metinler birebir aynı |
| 6 | Uygulama değişiklikleri (Adım 5) | `flutter analyze` temiz |
| 6b | Urduca arayüz düzeltmeleri (Adım 5b) | Urduca ekran görüntülerinde kesik harf yok |
| 7 | Telefonda test (Adım 6.3) | Tüm senaryolar geçti, Türkçe akış değişmedi |
| 8 | İnceleme CSV'leri | Kullanıcıya teslim edildi |

Commit ve sürüm numarası kullanıcı söyleyince. `kavaid` ayrı bir git deposu (alt modül); commit orada yapılır.

## Yapılmayacaklar

- `full_book.json` içindeki `arapca` ya da `turkce` alanlarını düzenlemek.
- Yeni ses üretmek, `content/audio_packs/` ya da Firebase Storage'a dokunmak.
- Eski satın alınan kitapları çevirmek.
- Arapça anlam dili için içerik üretmek.
- Kilit/ücretsiz düzenini değiştirmek.

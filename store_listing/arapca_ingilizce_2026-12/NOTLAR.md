# Arapça mağaza metinleri: Arapça–İngilizce sözlük (29 Aralık 2026)

`play_ar.txt` Google Play'in Arapça, `ios_ar-SA.txt` App Store'un Arapça (ar-SA) metinleridir.
Uygulama Arapça kullanana Arapça–İngilizce sözlükle açılıyor; Arapça–Arapça sözlük ise seçenek (ilk açılışta sorulur,
sonra Profil'den değişir). Bu yüzden mağazada ana konu Arapça–İngilizce, Arapça–Arapça kısa bir bölüm. İngilizce kelime yazınca da İngilizce–Arapça madde açılıyor: üstte İngilizce kelime ve okunuşu, altında Arapça karşılıkları.

## Önce bunu bil

**Bu metinler yalnız yeni uygulama sürümüyle birlikte yayına girmeli.** Yayındaki sürüm Arapça kullanana
Arapça–Arapça sözlük açıyor. Metin önce çıkarsa vaat ile uygulama uyuşmaz; eski metin yeni sürümle
kalırsa da aynı sorun olur.

- **Google Play:** metin ve sürüm ayrı onaylanır. "Yönetilen yayınlama" açıkken ikisi de onaylanınca aynı
  anda yayınlanabilir. Sürüm kademeli açılacaksa metni sürüm herkese ulaşınca değiştir.
- **App Store:** metinleri hazırlanan yeni sürümün sayfasına gir; sürümle birlikte yayınlanırlar. Tanıtım
  metnini (PROMO) yayındaki sürümün sayfasında değiştirme: orada onay beklemeden yayına girer.
- **Ekran görüntüleri:** mağazadaki Arapça görseller eski kartı gösteriyor, yeni sürümle yeniden çekilmeli.
  `tool/make_store_graphics.py` içindeki Arapça başlıklar güncellendi.

## Uzunluklar (betikle sayıldı)

| Dosya | Bölüm | Uzunluk | Sınır |
|---|---|---|---|
| play_ar.txt | TITLE | 25 | 30 |
| play_ar.txt | SHORT | 75 | 80 |
| play_ar.txt | FULL | 2516 | 4000 |
| ios_ar-SA.txt | NAME | 25 | 30 |
| ios_ar-SA.txt | SUBTITLE | 30 | 30 |
| ios_ar-SA.txt | KEYWORDS | 97 | 100 |
| ios_ar-SA.txt | PROMO | 165 | 170 |
| ios_ar-SA.txt | DESCRIPTION | 2732 | 4000 |

SUBTITLE tam sınırda: bir harf eklenirse sığmaz.

## Seçilen kelimeler ve nedenleri

Puanlar arama puanıdır, Suudi Arabistan / Mısır (5 = en düşük, – = bilinmiyor).

| İfade | Puan | Nerede | Neden |
|---|---|---|---|
| قاموس عربي انجليزي | Play 35/14, iPhone 35/– | Play başlık, iOS ad | Yeni konumun kendisi. iPhone'da düşük puanlı uygulama ilk 10'a ancak ifade adında aynen geçince giriyor. |
| قاموس انجليزي عربي بدون انترنت | Play –/25, iPhone 5/35 | Play kısa açıklama, iOS alt başlık | Mısır'da aranan uzun ifade. Kısa ifadeyi çok indirilen uygulamalar tuttuğu için bu da kapsandı; söz doğru, sözlük internetsiz çalışır. İçinde قاموس انجليزي de geçiyor (Play 6/16, iPhone 19/22). |
| مترجم انجليزي عربي | Play 45/–, iPhone 46/– | Play uzun açıklama; iOS: مترجم anahtar kelimede | iOS'ta kalan iki kelime alt başlıktan birleşiyor. |
| ترجمه انجليزي عربي | iPhone 50/– | iOS anahtar kelime | Yaygın yazım ه ile; ترجمة de ayrıca var. |
| مترجم, ترجمه, ترجمة (tek başına) | 25–79 | metin ve anahtar kelimeler | Çok aranıyor ama dev uygulamaların elinde; ada koymaya değmez. |
| تصريف الأفعال | – | kısa ve uzun açıklama, iOS anahtar kelime | Uygulamayı diğer sözlüklerden ayıran özellik. Eski alt başlıktaydı, kaybolmasın. |
| تعلم اللغة الإنجليزية | Play 30/24 | Play uzun açıklama (bir kez) | Kelime listesi ve örnek cümleler bu kişilere yarıyor. |

- **Marka:** قواعد iki mağazada da adın sonunda; en değerli yer (adın başı) aranan ifadeye kaldı.
- **Başlıkta 5 harf boş:** marka ile birlikte sığan yararlı bir kelime yok. Play'de ileride denenebilecek
  başka başlık: `قاموس عربي انجليزي عربي: قواعد` (30).
- **iOS anahtar kelimeler:** ad ve alt başlıktaki altı kelime tekrar edilmedi. انكليزي (Irak ve Şam) ile
  انقليزي (Körfez) aynı kelimenin başka yazılışları; نت "بدون نت" aramaları için; معجم Arapça–Arapça
  seçeneği için (addaki عربي ile "معجم عربي" olur; eski addaki kelimeydi, yeri tamamen kaybolmasın). تركي onun yerine çıkarıldı.
  Bu kelimelerin arama puanı elimde yoktu.
- **`dictionary` (iPhone 40/42) konmadı:** virgülüyle 11 karakter tutuyor ve düşük puanlı uygulamayı ilk 10'a taşımıyor.
  Bu kelimenin yeri İngilizce mağaza adıdır; kelimeler diller arasında birleşmiyor.
- **Yazım:** aranan ifadelerde halkın yazdığı hemzesiz biçim (انجليزي، انترنت), cümlelerde doğru yazım
  (الإنجليزية، الإنترنت) kullanıldı.

## İngilizce–Arapça bölümü (sonradan eklendi)

Açıklamalardaki "إنجليزي عربي" bölümü yeni İngilizce madde kartını anlatır. Sayılar üretim aracından:

- 18.892 İngilizce madde (2.110'u öbek) → "18 binden fazla kelime ve ifade".
- Okunuş işaretleri maddelerin %89'unda var → "kelimelerin çoğu için". Seslendirme hepsinde var, telefonun
  Amerikan İngilizcesi sesiyle.
- İlk görev notundaki "İngilizce seslendirme yok, yazma" uyarısı bu kartla geçerliliğini yitirdi.

## Önerilen sıra (30 Aralık 2026)

1. **Ana Arapça sayfa Arapça–İngilizce olsun.** Suudi / Mısır puanı قاموس عربي انجليزي için Play'de 35/14, iPhone'da 35/–;
   قاموس عربي عربي için Play'de 5/5 (en düşük). Şimdiki Play başlığı neredeyse aranmayan ifadeyle başlıyor.
2. **App Store'da İngilizce (U.K.) alanını denetle.** Suudi Arabistan, BAE ve Mısır'da App Store'un varsayılan dili
   İngilizce (U.K.), Arapça ek dildir; ikisinin ad, alt başlık ve anahtar kelimeleri ayrı ayrı aranır, birbirine eklenmez.
   İngilizce adda "Arabic English Dictionary" aynen geçsin (dictionary iPhone'da 40/42). App Store
   metinleri 7.3.4 sürümünde 47 dilde girildi, yani bu alan büyük ihtimalle dolu; yalnız adını denetle, doluysa ve
   bu ifade varsa dokunma.
3. **Mısır'a özel Play sayfası.** Mısır'da قاموس انجليزي عربي بدون انترنت (25), قاموس عربي انجليزي'den (14) çok aranıyor.
   Play'de ülkeye özel sayfa açılabiliyor (bir ülke yalnız bir özel sayfada olabilir). Başlık önerisi:
   `قاموس انجليزي عربي بدون نت` (26). Ana metin yayına girip ölçüldükten sonra.
4. **Arapça–Arapça için ayrı sayfa, en son.** Play özel sayfayı belirli arama kelimelerine bağlıyor (قاموس عربي عربي,
   معجم عربي); App Store'da özel ürün sayfasına anahtar kelime atanıyor. Arama az olduğu için getirisi küçük olur.
5. **İlk ekran görüntüsü** İngilizce kelime yazılmış kartı göstersin (Arapça karşılık, okunuş), ikincisi Arapça kelime
   kartını, üçüncüsü çekim tablosunu. Arayüz Arapça olmalı.
6. **Ölçüm:** metin değişince 3-4 hafta başka şey değiştirme; eski ve yeni sırayı aynı kelimelerde karşılaştır.

Kaynaklar: Apple "App Store localizations" ve "Custom product pages", Google Play "Create custom store listings" yardım
sayfaları (30 Aralık 2026; yalnız arama sonuçlarındaki özetlerinden, panelde denenmedi).

## Bilerek yazılmayanlar

- Başlıkta Arapça–Arapça: قاموس عربي عربي aramasının Play puanı 5/5, yani en düşük. Açıklamada bir bölümü var.
- İngiliz (Britanya) okunuşu ve İngilizce dilbilgisi: yok.
- İnternetsiz çeviri: çeviri internet ister, metinde açıkça yazıyor.
- Sesli arama yalnız Arapça dinliyor; metinde "Arapça sesli arama" diye geçiyor.
- Kur'an sözlüğü: yalnız Türkçe arayüzde var.
- Hikâyeler (Öğren sekmesi): Arapça kullananlara bu sürümle İngilizce anlamlarla açılıyor. Kalmasına karar
  verirsen metne eklenebilir.

## Sürüm notu önerisi (Arapça)

Arapça–Arapça sözlüğü kullananlar güncellemede kendi sözlüklerinde kalır; yenisini bu not duyurur:

```
• قاموس عربي–إنجليزي: معانٍ بالإنجليزية وجمل مترجمة
• اكتب كلمة إنجليزية لترى نطقها ومقابلها العربي وأمثلة عليها
• للتبديل بينه وبين القاموس العربي–العربي: الملف الشخصي > لغة القاموس
```

(Arapça–İngilizce sözlük: İngilizce anlamlar ve çevrili cümleler. İngilizce kelime yaz; okunuşunu, Arapça karşılığını
ve örneklerini gör. Arapça–Arapça sözlükle arasında geçmek için: Profil > Sözlük dili.)

## Geri dönüş: eski metinler

Bunlar 29 Aralık öncesinin kaydıdır. Geri dönülürse kısa açıklamadaki "56 ألف" kullanılmaz; her yerde 100.000+ yazılır.

Google Play (ar):

```
[TITLE]
قاموس عربي عربي: معجم قواعد

[SHORT]
معجم عربي عربي وقاموس عربي انجليزي بدون نت: معاني 56 ألف كلمة وتصريف الأفعال
```

App Store (ar-SA):

```
[NAME]
معجم عربي عربي: قاموس قواعد

[SUBTITLE]
تصريف الأفعال، عربي انجليزي

[KEYWORDS]
ترجمة,ترجمه,مترجم,معاني,معنى,كلمات,الكلمات,انكليزي,لهجات,فصحى,جذر,بدون,انترنت,شرح,تعلم,صرف,نحو,فعل
```

Yayındaki uzun açıklamalar ve iOS tanıtım metni bu depoda yok (`store_listing/ar.txt` daha eski bir
sürüm): değiştirmeden önce konsoldan kopyala.

## Kontrol edilmesi gerekenler

- Metinleri ana dili Arapça olan biri okumadı.
- 7 günlük deneme, fiyat ve ülke ayarları konsollardakiyle aynı olmalı.

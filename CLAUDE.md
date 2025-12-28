# Kavaid Kısa Video Otomasyonu — Proje Bağlamı

Bu dosya, Claude sohbetinde hazırlanan planın Claude Code'a devridir. Yeni bir oturumda önce bu dosyayı oku.

Ayrıntılı plan dokümanı: https://claude.ai/artifact/RTUBo515czzQJU4mqypUbK ("Kavaid Kısa Video Kanalı Büyüme Planı")

## Amaç

Kavaid (mobil Arapça sözlük uygulaması) için reklam bütçesi olmadan, kendi kısa video kanallarıyla tanıtım yapmak. Her gün ilgi çekici bir Arapça kelimeyi anlatan, parlak ve hareketli animasyonlu, eğitici bir master video üretilir. Bu video beş dile **seslendirmeli olarak** yerelleştirilir ve her pazarın en çok kullanılan 1–3 platformunda paylaşılır. Sürecin tamamı ya da büyük kısmı otomatik çalışmalı; insan yalnızca iki noktada onay verir.

## Kavaid hakkında

- Arapça sözlük ve gramer uygulaması: her kelimenin kökü, türü (isim, fiil, sıfat), çoğulu ve fiil çekimleri (mazi, müzari, mastar, emir); kök harflerine göre arama.
- Uygulama dilleri: Endonezce, Malayca, Urduca, Arapça, İngilizce (ayrıca Türkçe).
- Videolardaki Arapça bilgi (kök, çoğul, çekim) **her zaman Kavaid'in veritabanından** gelir; yapay zekâ Arapça veri üretmez.

## Pazarlar ve platformlar

| Dil | Ana platform | İkincil | Ek | Açılış |
| --- | --- | --- | --- | --- |
| Endonezce | TikTok | YouTube Shorts | Instagram Reels, Facebook Reels | 8 Aralık 2026 |
| Urduca | YouTube Shorts + TikTok | Facebook Reels | Snapchat Spotlight (deneme) | 8 Aralık 2026 |
| Malayca | TikTok | YouTube Shorts | Instagram Reels | 4 Ocak 2027 |
| İngilizce | YouTube Shorts | Instagram Reels | TikTok | 4 Ocak 2027 |
| Arapça | TikTok | YouTube Shorts | Snapchat (Suudi), Facebook Reels (Mısır) | 25 Ocak 2027 |

- Dil başına ayrı hesap: @kavaid.id, @kavaid.my, @kavaid.ur, @kavaid.ar, @kavaid.en.
- TikTok videoları hesabın kayıtlı olduğu ülkeye göre dağıtır. TikTok hesaplarını o ülkede yaşayan yerel bir ortak, yerel SIM ile açar; yayın Türkiye'den yönetilir. VPN kullanılmaz.
- Ramazan 2027'nin tahmini başlangıcı 8 Şubat. "30 günde 30 Ramazan kelimesi" serisi 31 Ocak'a kadar beş dilde hazır ve zamanlanmış olmalı.

## İçerik serileri

1. **Aslında Arapça:** her gün kullanılan bir kelimenin Arapça kökü (ör. Endonezce waktu, kitab; Urduca وقت، کتاب; İngilizce algebra, coffee). Arapçada tersi: başka dillere geçen Arapça kelimeler.
2. **Bir kök, on kelime:** kök ağacı animasyonu (ك ت ب → كتاب، كاتب، مكتب، مكتبة، مكتوب). Kavaid'in ana özelliğini gösterir.
3. **Kur'an kelimesi:** sık okunan surelerden bir kelime. **Müzik yok.** Ayet metni doğrulanmış bir mushaf kaynağından (ör. Tanzil) alınır.
4. **Fark ne?:** benzer iki kelime (ör. نظر / رأى).
5. **3 saniyede bil:** kelime, geri sayım, cevap.
6. **Kavaid'de bak:** uygulamanın ekran kaydı (videoların en fazla 1/7'si).

## Video özellikleri

- 1080×1920 (9:16), 15–40 saniye.
- İskelet (25 sn örneği): 0–2 sn kanca yazısı → 2–6 sn harekeli Arapça kelime + telaffuz → 6–18 sn kök ve türeyen kelimeler animasyonu, hedef dildeki çevirileriyle → 18–23 sn soru veya sürpriz bilgi → 23–25 sn Qalam maskotu + "Kavaid'de ara: [kelime]".
- Maskot: "Qalam" adında, nesne tabanlı animasyonlu bir kalem karakteri. İnsan veya hayvan tasviri yok; kutsal şahıs veya mekân canlandırması asla yok.
- Yazı tipleri: Arapça için Noto Naskh Arabic veya Amiri (harekeli), Urduca için Noto Nastaliq Urdu. Render'da Arap harflerinin bitişik çıktığı mutlaka kontrol edilir.
- Seri başına sabit renk, 1 sn giriş sesi, 1,5 sn Kavaid kapanış kartı. Her seride 2–3 görsel şablon dönüşümlü kullanılır, tek tip toplu üretim görüntüsünden kaçınılır.
- Altyazı videonun içine gömülür. Animasyon süresi seslendirmenin uzunluğuna göre ayarlanır.

## Otomasyon hattı (hedef mimari)

| Adım | Araç | Not |
| --- | --- | --- |
| 1. İçerik takvimi | Google Sheets (başlangıçta `content/calendar.csv` olabilir) | Satır başına: tarih, seri, Arapça kelime, durum |
| 2. Kavaid verisi | Kavaid veritabanından JSON dışa aktarımı | Kök, çoğul, çekim |
| 3. Senaryo ve çeviri | LLM API (Claude veya Gemini) | 5 dilde kanca, anlatım metni, ekran yazısı, açıklama, hashtag; çıktı tabloya yazılır |
| 4. **Onay 1** | Tabloda "onaylandı" sütunu | Her dili yerel ortak kontrol eder |
| 5. Seslendirme | Azure AI Speech TTS (ücretsiz katman: ayda 0,5 milyon karakter nöral ses) | Sesler: id-ID, ms-MY, ur-PK (Uzma/Asad), Arapça, İngilizce. Arapça kelime harekeli metinle ayrı seslendirilir |
| 6. Video render | Remotion (React); bireyler ve ≤3 kişilik ekipler için ücretsiz | Kullanıcının kendi bilgisayarında (Windows 11) render |
| 7. **Onay 2** | Haftalık önizleme klasörü | Yaklaşık 20 dakikalık göz kontrolü |
| 8. Yayın | YouTube Data API, Instagram Content Publishing API, Facebook Reels API; TikTok için denetimli bir zamanlayıcı veya elle yükleme | Sınırlar aşağıda |
| 9. Ölçüm | Platform istatistikleri → tablo | Başta elle |

Yayın sınırları:
- YouTube Data API: varsayılan kotada günde 100 `videos.insert`. Shorts açıklamasındaki linkler tıklanamaz; her Short'a "ilgili video" olarak 1–2 dakikalık "Kavaid nasıl kullanılır" videosu bağlanır.
- Instagram: hesap başına 24 saatte 100 API gönderisi; profesyonel hesap ve Meta geliştirici uygulaması gerekir.
- Facebook Reels API: sayfa başına 24 saatte 30.
- TikTok Content Posting API: geliştirici uygulaması denetimden geçmedikçe paylaşımlar yalnızca gizli (SELF_ONLY) olur. Bu yüzden ilk aşamada TikTok elle veya denetimden geçmiş bir zamanlayıcıyla yüklenir.
- Hesap başına günde 1–2 paylaşım; limitlere yaklaşılmaz.

Yayın saatleri (Türkiye saati, başlangıç varsayımı): Endonezya 15:00–17:00, Malezya 15:00–17:00, Pakistan 18:00–21:00, Arapça hesap 21:00–22:00, İngilizce hesap 22:00.

## Kurallar

- Arapça kök, çoğul ve çekim yalnızca Kavaid verisinden; ayetler yalnızca doğrulanmış mushaf metninden.
- Kur'an kelimesi serisinde müzik yok. Mezhep veya fıkıh hükmü yok; yalnızca dil (kök, anlam, kullanım).
- Yapay sesli videolarda TikTok'un yapay zekâ etiketi açık olur.
- ElevenLabs'in ücretsiz planı ticari kullanıma izin vermez; kullanılacaksa ücretli plan gerekir. Varsayılan seçenek Azure TTS.
- API anahtarları ve token'lar `.env` dosyasında tutulur; asla repoya girmez (`.gitignore`).
- Her adım tek başına çalıştırılabilir ve yeniden denenebilir olmalı (ör. yalnızca bir dilin sesini yeniden üret).

## Önerilen repo yapısı

```
kavaid-shorts/
  CLAUDE.md
  .env.example
  content/calendar.csv
  data/kavaid_export.json        # Kavaid'den örnek dışa aktarım
  pipeline/                       # Python
    generate_scripts.py           # LLM ile 5 dilde metin
    tts.py                        # Azure TTS
    render.py                     # Remotion render çağrısı
    publish_youtube.py
    publish_meta.py               # Instagram + Facebook Reels
    run_week.py                   # haftalık orkestrasyon
  remotion/                       # React video şablonları (seri başına)
  assets/                         # Qalam klipleri, fontlar, sesler
  out/<tarih>/<dil>/              # render çıktıları
```

## Kilometre taşları

1. **M1 (14 Aralık'a kadar):** repo iskeleti, takvim, örnek Kavaid verisi, LLM ile 5 dilde metin üretimi (3 örnek kelimeyle).
2. **M2:** Azure TTS ile 5 dilde seslendirme.
3. **M3:** "Bir kök, on kelime" ve "Aslında Arapça" Remotion şablonları; ses süresine göre zamanlama ve altyazı.
4. **M4:** haftalık toplu render ve önizleme klasörü.
5. **M5:** YouTube otomatik yükleme ve zamanlama.
6. **M6:** Instagram ve Facebook Reels yayını.
7. **4 Ocak 2027:** hat devrede. Aralık'ta videolar elle üretilir.

## Açık sorular (kullanıcıya sor)

- Kavaid verisi hangi formatta, nasıl dışa aktarılır (SQLite, JSON, API)?
- Uygulamada kelimelerin sesli telaffuzu var mı? Varsa bu ses dosyaları kullanılabilir mi?
- Hangi LLM API'si kullanılacak? Anahtar hazır mı?
- Azure, Google Cloud (YouTube) ve Meta geliştirici hesapları açık mı?
- Qalam maskotunun görseli var mı, yoksa sıfırdan mı üretilecek?

## İlk görev

M1'i kur: repo iskeletini oluştur, `.env.example` ve `.gitignore` ekle, 3 örnek kelimelik `calendar.csv` ve örnek `kavaid_export.json` hazırla, `generate_scripts.py` ile her kelime için 5 dilde kanca, anlatım metni, ekran yazısı, açıklama ve hashtag üretip `content/scripts/` altına JSON olarak yaz. Başlamadan önce yukarıdaki açık soruları sor.

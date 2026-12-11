# Üretici (influencer) kodu sistemi — uygulama planı

Tarih: 4 Aralık 2026. İlk üretici: Shehab (kod `SHEHAB`). Sistem çok sayıda üreticiye göre kurulur.
Bu plan, kodu yazacak oturumun (Sonnet) tek başına uygulayabileceği ayrıntıdadır. Mevcut Firestore
promo kod sistemi (`promo_codes`, `PromoCodeService`, `CampaignScreen`) **kullanılmaz ve değiştirilmez**.

## 0. Durum (4 Aralık 2026)

Kod yazıldı ve yerelde denendi (site: yönetim, üretici sayfası, link, kod API'si, webhook ve komisyon
hesabı örnek olaylarla doğru; uygulama: `flutter analyze` temiz, 150 test geçiyor).

- Site: `site/src/lib/creators.ts`, `site/src/pages/{api/creator/*,api/rc-webhook.ts,admin/creators.astro,creator/[token].astro,c/[code].astro}`, şema `site/scripts/creators-schema.sql`.
- D1 `kavaid-creators` oluşturuldu (id `bd1d2e94-c47a-4cc9-b14b-e1d21060041d`), şema uzakta uygulandı, `wrangler.jsonc`'ye `CREATORS` olarak bağlandı.
- Yerel test anahtarları `site/.dev.vars` içinde (git dışı). Üretim anahtarları `site/.secrets-uretici.txt` içinde (git dışı) ve Worker'a tanımlı; site yayında.
- Üretimde `SHEHAB` oluşturuldu (%30, 12 ay), "iOS kodu hazır" işaretli. Link: https://kavaid.app/c/SHEHAB
- Uygulama: `lib/services/creator_code_service.dart`, `PurchaseManager.buyMonthlyWithCreatorOffer/creatorMonthlyOption/refreshAfterExternalPurchase`, `subscription_screen.dart` ("Kodun var mı?"), 12 dilde 15 yeni metin.
- Yapılmadı: Android'de linkten kodu kendiliğinden doldurma (§5.5, yeni paket gerektirir).
- 5 Ara arayüz kararları: düğme adı "Kod gir" (eski "Kodun var mı?"). Ortak pencere `lib/widgets/code_entry_sheet.dart`: önce üretici kodu mu diye sorar, değilse eski promosyon kodu olarak dener (dağıtılmış promosyon kodları çalışmaya devam eder). Profildeki eski "Promosyon Kodu" satırı kalktı; profilin üstünde kod kutusu var. Premium ekranında planların üstünde küçük çerçeveli "Kod gir" düğmesi. Kod uygulanınca "1 ay ücretsiz başla" düğmesi satın almayı başlatır (ücretsiz ay verilemiyorsa yalnız ekranı açar). Premium hesapta kod alanı hiç görünmez.

### 0.1 Mağaza ayarları (5 Aralık 2026, yapıldı)

- **Play:** `premium_monthly` / base plan `edsdfsf` altında teklif `creator-free-month` (geliştirici belirler, 1 ay ücretsiz deneme, etiketler `creator` ve `rc-ignore-offer`), etkin.
- **App Store:** canlı aylık ürün `kavaid_premium_monthly` (grup Kavaid_Abonelikler, 22366825). Offer code `creator-free-month`: yeni aboneler, 1 ay ücretsiz, 175 ülke, tanıtım teklifiyle birleşmez. Custom code `SHEHAB`, sınır 25.000, bitiş yok. (Premium_Grup'taki `premium_monthly` canlı değil, kullanılmaz.)
- **RevenueCat:** webhook "kavaid.app creator codes" → `https://kavaid.app/api/rc-webhook`, Authorization = `RC_WEBHOOK_AUTH`, ortam Both, tüm uygulamalar. Test olayı 200 + `not-creator` döndü. `default` offering'de aylık paket = `premium_monthly:edsdfsf` (Android) ve `kavaid_premium_monthly` (iOS), teklifler bunların üzerinde. Play teklif etiketleri SDK'ya Play'den gelir, içe aktarma gerekmez.
- Kalan: 7.3.0 sürümü ve gerçek cihaz testi (§6). **Shehab 7.3.0 mağazalara çıkmadan paylaşmamalı** (kod alanı yalnız yeni sürümde var).

### 0.2 Yeni program: 7 gün ücretsiz (11 Aralık 2026, yapıldı)

Kullanıcı kararı: **eski üreticiler (SHEHAB, KTEST, ANNOOR, AAOARABI) 1 ay ücretsiz + 30 gün iade beklemesinde kalır; bundan sonra eklenen her üretici 7 gün ücretsiz, iade beklemesi YOK** (11 Ara ikinci karar: kazanç hemen ödenebilir; sonradan gelen iade bir sonraki ödemeden düşülür, panelde "sonrakinden düşülecek" diye görünür). Amaç: üretici ilk kazancını ~2 ay yerine ~1–2 haftada görsün. İade senaryosu yerelde gerçek webhook olaylarıyla denendi (ödeme → ödendi → iade → borç → sonraki ödemelerden düşme → tekrar gelen olay yok sayılır).

- **D1:** `creators.trial_days` (varsayılan 7) ve `hold_days` eklendi (sütun varsayılanı uzakta 14 kaldı; yönetici sayfası yeni üreticiyi 0 ile açar, **elle INSERT yapılırsa `hold_days` = 0 yazılmalı**); eski 4 üretici 30/30'a çekildi (`scripts/creators-migrate-trial.sql`, bir kez çalıştırıldı; yedek oturum notunda). Elle INSERT'te `trial_days` varsayılanı 7'dir, `hold_days` için 0 açıkça yazılmalı.
- **Site:** `/api/creator/<KOD>.json` artık `trial_days` döner. Link sayfası, üretici sayfası, yönetici mesajı ve komisyon bekletmesi üreticinin kendi süresini kullanır. Yönetici sayfası yeni üreticiyi her zaman 7/14 açar ve App Store adımında doğru teklif adını yazar. Yayında (11 Ara).
- **Play:** `premium_monthly` / `edsdfsf` altında teklif `creator-free-7d`: geliştirici belirler, 1 hafta ücretsiz deneme, etiketler `creator7d` + `rc-ignore-offer`, etkin. Eski `creator-free-month` (etiket `creator`) aynen duruyor.
- **App Store:** `kavaid_premium_monthly` altında offer code `creator-free-7d`: yeni aboneler, ilk hafta ücretsiz, 175 ülke, tanıtım teklifiyle birleşmez, henüz custom code yok. **Yeni üreticinin kodu buraya eklenir** (eskiler `creator-free-month` altında kalır).
- **Uygulama (7.3.1'e girer):** `CreatorCodeService.trialDays` sunucudan okunur ve cihazda saklanır. Android'de teklif etiketi `PurchaseManager.creatorOfferTag` (30 → `creator`, 7 → `creator7d`) ile seçilir. Metinler `gunUcretsiz*P1` / `kodUygulandiGunP1` (12 dil). Testler `test/creator_trial_test.dart`.
- **Dikkat (eski sürüm):** 7.3.0 `trial_days`'i bilmez. Yeni bir üreticinin kodunu 7.3.0'da girenler Android'de 1 ay ücretsiz alır (`creator` teklifi). iOS'ta Apple 1 hafta verir, ama uygulama "1 ay" yazar. **Yeni üreticiler 7.3.1 mağazalara çıkınca paylaşmaya başlamalı.**

Not: Astro'nun yerleşik kaynak denetimi başka siteden gelen form isteklerini 403 ile reddediyor; JSON isteklerine (webhook, uygulama) dokunmuyor.

## 1. Ne yapıyoruz (tek paragraf)

Her üreticiye bir kod (`SHEHAB`) ve bir link (`kavaid.app/c/SHEHAB`) verilir. Kullanıcı kodu
uygulamada yazar → hesabına kalıcı olarak "SHEHAB getirdi" yazılır → **aylık abonelikte 1 ay ücretsiz**
alır (iPhone ve Android aynı). Ücretsiz ay bitip ödemeye geçtikçe RevenueCat her ödemeyi
kavaid.app'e bildirir; ödemeler üreticinin hanesine yazılır. Yönetici sayfasında üretici başına
abone, gelir, komisyon görünür; her üretici de kendi gizli sayfasında kendi rakamlarını görür.

## 2. Kararlar

| Konu | Karar |
| --- | --- |
| Kullanıcıya verilen | Aylık planda **1 ay ücretsiz**, sonra normal aylık fiyat. Yıllık plan değişmez. |
| Kimler | Yalnız daha önce hiç abone olmamış hesaplar (Apple ve Google da bunu ister). |
| Giriş | Kod girmek için giriş şart (satın alma zaten girişi şart koşuyor: `PurchaseManager._blockIfSignedOut`). |
| Bir hesap, bir kod | İlk girilen kod kalıcıdır, sonradan değiştirilemez. |
| Takip kaynağı | RevenueCat abone özelliği `creator_code` + RevenueCat webhook → kavaid.app (Cloudflare Worker) → ayrı D1 veritabanı. |
| Komisyon (varsayılan) | Net gelirin %30'u, kullanıcının ilk ücretli ödemesinden itibaren 12 ay. Üretici başına değiştirilebilir. İade edilen ödeme eksi yazılır. |
| Ödeme | Ayda bir, elle (Wise/PayPal). Bir önceki ayın kazancı, 30 gün iade beklemesinden sonra. |
| Neden Firestore değil | Webhook'u alacak sunucu zaten kavaid.app Worker'ı; üretici verisi tek yerde (D1) tutulur. Firebase Functions için Blaze planı gerekmez. |

## 3. Faz 0 — Kullanıcının mağaza ve panel işleri (kod yazılmadan önce)

Bunları kullanıcı yapar (hesap, sözleşme, ödeme ayarı Claude'da değil). Oturum kullanıcıya bu listeyi verir.

### 3.1 Google Play Console
1. Kavaid → Monetize → Products → Subscriptions → **aylık abonelik** → aylık base plan → "Add offer".
2. Offer ID: `creator-free-month`. Eligibility: **Developer determined** (geliştirici belirler).
3. Phase: **Free trial, 1 month**. Sonrası base plan fiyatı.
4. Tags: `creator` ve `rc-ignore-offer` (RevenueCat bu teklifi kimseye kendiliğinden seçmesin; yalnız uygulama kodu girene seçsin).
5. Etkinleştir. Yeni üretici geldiğinde Play'de **hiçbir şey yapılmaz**.

### 3.2 App Store Connect
1. Kavaid → Subscriptions → **aylık abonelik** → Offer Codes → yeni teklif. Referans adı: `creator-free-month`.
2. Customer eligibility: **New subscribers**. Offer type: **Free**, süre **1 month**. Tüm ülkeler.
3. Bu teklifin altında **Custom code** oluştur: kod `SHEHAB`, kullanım sınırı 25.000 (Apple'ın tek seferde izin verdiği üst sınır; dolunca aynı kod yeniden eklenir), bitiş tarihi yok/uzak.
4. **Her yeni üretici için tek mağaza işi budur:** aynı teklifin altına o üreticinin kodunu custom code olarak eklemek. Yeni teklif açılmaz (Apple abonelik başına 10 aktif teklif sınırı).
5. Apple uygulama kimliği: `6749201928` (site/src/lib/seo.ts).

### 3.3 RevenueCat
1. Project → Integrations → Webhooks → yeni webhook:
   - URL: `https://kavaid.app/api/rc-webhook`
   - Authorization header: uzun rastgele bir değer (ör. `Bearer <32+ karakter>`). Aynı değer Worker gizli anahtarı `RC_WEBHOOK_AUTH` olur.
   - Ortam: Production ve Sandbox (Worker sandbox olaylarını ayrı işaretler, komisyona saymaz).
2. Play Store teklif etiketlerinin (`rc-ignore-offer`) RevenueCat'te görünmesi için ürünleri yeniden içe aktar (gerekirse).

### 3.4 Cloudflare
1. Yeni D1 veritabanı: `npx wrangler d1 create kavaid-creators` (sözlük veritabanından **ayrı**; `scripts/load-d1.mjs` sözlüğü yeniden yüklerken üretici verisine dokunmasın).
2. Gizli anahtarlar: `npx wrangler secret put RC_WEBHOOK_AUTH`, `npx wrangler secret put ADMIN_KEY`.

## 4. Faz 1 — Site / Worker (`kavaid/site`)

Astro + Cloudflare Workers. D1 erişim örneği: `src/lib/db.ts` (`import { env } from 'cloudflare:workers'`).

### 4.1 wrangler.jsonc
`d1_databases` dizisine ikinci bağlantı: `{ "binding": "CREATORS", "database_name": "kavaid-creators", "database_id": "<create çıktısı>" }`.
`worker-configuration.d.ts` içine `CREATORS: D1Database; RC_WEBHOOK_AUTH: string; ADMIN_KEY: string;` (ya da `npx wrangler types` ile yeniden üret).

### 4.2 Şema — `site/scripts/creators-schema.sql`
```sql
CREATE TABLE IF NOT EXISTS creators (
  code TEXT PRIMARY KEY,            -- büyük harf, A-Z0-9, 3-20 karakter
  name TEXT NOT NULL,
  contact TEXT,                     -- WhatsApp/e-posta, yalnız yöneticide görünür
  commission_rate REAL NOT NULL DEFAULT 0.30,
  commission_months INTEGER NOT NULL DEFAULT 12,
  dashboard_token TEXT NOT NULL UNIQUE,  -- üretici sayfası için rastgele 24+ karakter
  ios_code_ready INTEGER NOT NULL DEFAULT 0, -- App Store'da custom code açıldı mı
  active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS claims (     -- kodu uygulamada girenler
  app_user_id TEXT PRIMARY KEY,         -- Firebase uid (= RevenueCat app user id)
  code TEXT NOT NULL,
  platform TEXT,
  claimed_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS claims_code ON claims(code);
CREATE TABLE IF NOT EXISTS events (     -- RevenueCat webhook olayları
  id TEXT PRIMARY KEY,                  -- event.id (tekrar gelirse yok sayılır)
  code TEXT,                            -- subscriber_attributes.creator_code.value; yoksa claims'ten
  app_user_id TEXT NOT NULL,
  type TEXT NOT NULL,                   -- INITIAL_PURCHASE, RENEWAL, CANCELLATION, EXPIRATION, ...
  period_type TEXT,                     -- TRIAL / NORMAL / INTRO
  is_trial_conversion INTEGER,
  store TEXT,
  environment TEXT,                     -- PRODUCTION / SANDBOX
  product_id TEXT,
  price_usd REAL,                       -- event.price (iadelerde eksi)
  net_usd REAL,                         -- mağaza payı ve vergi düşülmüş
  event_at TEXT NOT NULL,               -- event_timestamp_ms → ISO
  raw TEXT                              -- olayın JSON'u (hata ayıklama için)
);
CREATE INDEX IF NOT EXISTS events_code ON events(code, event_at);
CREATE TABLE IF NOT EXISTS payouts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code TEXT NOT NULL,
  period TEXT NOT NULL,                 -- '2027-01'
  amount_usd REAL NOT NULL,
  paid_at TEXT NOT NULL DEFAULT (datetime('now')),
  note TEXT
);
```
Uygula: `npx wrangler d1 execute kavaid-creators --remote --file scripts/creators-schema.sql`.

### 4.3 Uç noktalar (`site/src/pages/api/...`, hepsi `Cache-Control: no-store`, `X-Robots-Tag: noindex`)

1. **`GET /api/creator/[code].json`** → `{ valid: true, name }` ya da `{ valid: false }`. Yalnız `active = 1` kodlar. Kodu `toUpperCase()` ve `^[A-Z0-9]{3,20}$` ile doğrula.
2. **`POST /api/creator/claim`** gövde `{ code, uid, platform }`. Kod geçerli değilse 404. `INSERT OR IGNORE INTO claims` (ilk kod kalıcı). Uygulama Firebase ID token'ını `Authorization: Bearer` ile gönderir; Worker token'ı doğrulamak zorunda değil (ilk sürüm), ama uid formatını (20–128 karakter, `[A-Za-z0-9]`) kontrol eder. Not: sayım amaçlıdır; para hesabı yalnız RevenueCat olaylarından yapılır.
3. **`POST /api/rc-webhook`**
   - `Authorization` başlığı `env.RC_WEBHOOK_AUTH` ile birebir aynı değilse 401.
   - Gövde: `{ api_version, event: {...} }`. Alanlar (RevenueCat "Event Types and Fields" belgesiyle doğrula): `id, type, app_user_id, original_app_user_id, aliases, period_type, is_trial_conversion, store, environment, product_id, price, takehome_percentage, tax_percentage, commission_percentage, event_timestamp_ms, subscriber_attributes`.
   - `code` = `event.subscriber_attributes?.creator_code?.value`; yoksa `claims` tablosunda `app_user_id` (ve `aliases`) ile ara; yine yoksa olayı **kaydetme** ve 200 dön (üretici kaynaklı değil).
   - `net_usd`: `price * (1 - (tax_percentage ?? 0) - (commission_percentage ?? 0))`. Alanlar yoksa `price * 0.85` (küçük işletme mağaza payı %15) ve `raw` içinde bırak. Belgede `takehome_percentage`'ın tanımını kontrol et; vergi ve mağaza payını iki kez düşme.
   - `INSERT OR IGNORE INTO events` (aynı `id` ikinci kez gelirse yok sayılır). Hep 200 dön (RevenueCat 200 almazsa tekrar dener).
   - Middleware: `src/middleware.ts` bot engeli RevenueCat'in user-agent'ını engellemiyor, ama Cloudflare panelindeki güvenlik kuralı da kontrol edilmeli; webhook'u RevenueCat panelindeki "Send test event" ile dene.
4. **Komisyon hesabı** (`src/lib/creators.ts`, tek fonksiyon; yönetici ve üretici sayfası ikisi de bunu kullanır):
   - Yalnız `environment = 'PRODUCTION'`.
   - Ücretli olaylar: `price_usd != 0` olan `INITIAL_PURCHASE`, `RENEWAL`, `NON_RENEWING_PURCHASE` ve iadeler (RevenueCat iadeyi eksi fiyatlı `CANCELLATION` olarak gönderir; belgeyle doğrula).
   - Her kullanıcı için ilk ücretli olay tarihinden itibaren `commission_months` ay içindeki olaylar sayılır.
   - Ay bazında: `komisyon = sum(net_usd) * commission_rate`.
   - Sayılar: kodu girenler (`claims`), ücretsiz ayı başlatanlar (`period_type = 'TRIAL'` olan `INITIAL_PURCHASE` sayısı, tekil kullanıcı), ödemeye geçenler (ilk ücretli olayı olan tekil kullanıcı), aktif aboneler (son olayı `EXPIRATION` olmayanlar; yaklaşık).
5. **Yönetici sayfası `GET /admin/creators?key=...`** (`key` ≠ `env.ADMIN_KEY` ise 404). Basit HTML:
   - Üretici listesi: kod, ad, iOS kodu hazır mı, kodu girenler, deneme, ödeyen, bu ay net, bu ay komisyon, ödenmemiş toplam.
   - "Yeni üretici" formu (POST): kod, ad, iletişim, oran, ay. `dashboard_token` = `crypto.randomUUID()` tire'siz. Oluşunca ekranda şunları göster: kod, link `https://kavaid.app/c/<KOD>`, üretici sayfası linki, App Store'da custom code açma hatırlatması, üreticiye gönderilecek hazır mesaj (bkz. §7).
   - "iOS kodu açıldı" işareti, "pasifleştir", "ödendi olarak kaydet" (payouts satırı).
   - Formlar POST; `key` gövdede ya da başlıkta. CSRF riski düşük (gizli anahtar), yine de `Origin` başlığı `https://kavaid.app` değilse reddet.
6. **Üretici sayfası `GET /creator/[token]`**: yalnız o üreticinin rakamları (aylık tablo: kodu girenler, deneme, ödeyen, net, komisyon, ödenen). Kişisel veri yok (uid gösterme). `noindex`. Dil: İngilizce (üreticiler yabancı).
7. **Üretici linki `GET /c/[code]`**: kodu büyük gösteren sade sayfa, "kopyala" düğmesi, iki mağaza düğmesi. Play linki: `https://play.google.com/store/apps/details?id=<paket>&referrer=utm_source%3Dcreator%26utm_campaign%3D<KOD>`. App Store linki: `https://apps.apple.com/app/id6749201928`. Kod geçersizse ana sayfaya yönlendir. Dil: tarayıcı diline göre en/ar/id/ms/ur, yoksa en (site i18n yapısını kullan). Paket adı: `android/app/build.gradle*` içinden `applicationId`.

Site yayını: kullanıcının bilinen akışı (`npm run build` + `npx wrangler deploy`), önce yerelde `astro dev --background` ile dene.

## 5. Faz 2 — Uygulama (`kavaid/lib`)

### 5.1 Yeni servis `lib/services/creator_code_service.dart`
- `static const _prefsKey = 'creator_code_v1';`
- `Future<String?> currentCode()` → önce SharedPreferences, yoksa Firestore `users/{uid}.creatorCode` (çok cihaz), bulunca prefs'e yaz.
- `Future<CreatorApplyResult> apply(String raw)`:
  1. Giriş yoksa → `loginRequired`.
  2. Zaten kod varsa → `alreadyHasCode(code)` (değiştirilemez).
  3. Daha önce abone olmuşsa (`Purchases.getCustomerInfo()` → `allPurchasedProductIdentifiers` içinde abonelik ürünü var ya da `entitlements.all` boş değil) → `notEligible` ("bu kod yeni abonelere").
  4. `GET https://kavaid.app/api/creator/<KOD>.json` (5 sn zaman aşımı). Geçersiz → `invalid`. Ağ hatası → `networkError`.
  5. Kaydet: prefs; Firestore `users/{uid}` `{creatorCode, creatorCodeAt: serverTimestamp}` (merge, yalnız alan yoksa — önce oku); `Purchases.setAttributes({'creator_code': code})`; `POST /api/creator/claim` (hata yutulur).
  6. `success(name)`.
- Girişten sonra / uygulama açılışında: kod prefs'te varsa ve RevenueCat'e yazılmamış olabilir diye `setAttributes` tekrar çağrılabilir (ucuz, idempotent). `PurchaseManager._syncRevenueCatIdentity` sonrası bir kez çağır; `logIn` sonrası özellikler yeni kimliğe yazılsın.

### 5.2 Satın alma (`lib/services/purchase_manager.dart`)
- Aylık ürünü bulma mantığı mevcut (`buyPremiumMonthly`, `_findStoreProduct`). Yeni metot `Future<void> buyMonthlyWithCreatorOffer()`:
  - **Android:** aylık `StoreProduct`'ın `subscriptionOptions` listesinde `tags` içinde `creator` olan seçeneği bul. Bulunursa `Purchases.purchase(PurchaseParams.subscriptionOption(option))` (purchases_flutter 9.16 API'sini kontrol et; yoksa eşdeğeri `Purchases.purchaseSubscriptionOption`). Bulunmazsa normal `buyPremiumMonthly()`'ye düş ve logla.
  - **iOS:** satın alma burada yapılmaz; bkz. 5.4 (Apple kod sayfası).
  - Hata/iptal yönetimi `buyPackage` ile aynı.
- Fiyat metni: Android'de seçeneğin `freePhase` / `pricingPhases` bilgisinden "1 ay ücretsiz, sonra X/ay". iOS'ta sabit metin "1 ay ücretsiz, sonra X/ay" (X = aylık ürün fiyatı).

### 5.3 Abonelik ekranı (`lib/screens/subscription_screen.dart`)
- Plan kartlarının altına küçük metin bağlantısı: **"Kodun var mı?"**. Dokununca alttan sayfa (bottom sheet): metin alanı (büyük harfe çevir, boşlukları sil), "Uygula" düğmesi, sonuç mesajı.
- Kod aktifse: bağlantının yerine yeşil satır "SHEHAB kodu aktif · 1 ay ücretsiz". Aylık kartta "1 ay ücretsiz, sonra X/ay"; aylık plan otomatik seçilir.
- "Abone ol": kod aktif + aylık seçiliyse → Android `buyMonthlyWithCreatorOffer()`, iOS 5.4. Yıllık seçiliyse normal akış.
- Kod girişi için de mevcut `_requireSignIn()` kullanılır.

### 5.4 iOS kod sayfası
- `url_launcher` (pubspec'te var) ile aç: `https://apps.apple.com/redeem?ctx=offercodes&id=6749201928&code=<KOD>` (`LaunchMode.externalApplication`). Kod hazır yazılı gelir; kullanıcı Apple ekranında onaylar.
- Uygulama öne dönünce (`AppLifecycleState.resumed`) `Purchases.getCustomerInfo()` → `PurchaseManager` durumu güncellensin (mevcut `addCustomerInfoUpdateListener` büyük ihtimalle yeterli; yine de resumed'da bir kez tazele).
- Yedek: URL açılamazsa `Purchases.presentCodeRedemptionSheet()` (kodu kullanıcı elle yazar; ekranda kodu göster).

### 5.5 Android otomatik kod (isteğe bağlı, ikinci adım)
- Paket: `android_play_install_referrer` (ya da güncel eşdeğeri). İlk açılışta referrer'da `utm_source=creator&utm_campaign=<KOD>` varsa kodu prefs'e "bekleyen kod" olarak yaz; kullanıcı giriş yapıp abonelik ekranına gelince alan dolu gelsin (onaysız uygulanmaz, kullanıcı "Uygula"ya basar).
- iOS'ta otomatik doldurma yok (gerek de yok; kod videoda söyleniyor).

### 5.6 Metinler (`lib/l10n/app_*.arb`, 13 dil)
Yeni anahtarlar: `kodunVarMi`, `kodGir`, `kodUygula`, `kodAktifP1` ("{code} kodu aktif"), `birAyUcretsizSonraP1` ("1 ay ücretsiz, sonra {price}/ay"), `kodGecersiz`, `kodZatenVarP1`, `kodYeniAbonelere`, `kodAgHatasi`, `kodGirisGerekli`. Önce `app_tr.arb` ve `app_en.arb`, sonra diğer diller; ardından `flutter gen-l10n` (Flutter PATH'te değil; bkz. hafıza notu, tam yolla çalıştır).

### 5.7 Firestore kuralları
`users/{uid}` sahibine zaten açık; `creatorCode` için ek kural gerekmez (para hesabı RevenueCat olaylarından, Firestore alanı yalnız çok cihaz için). `firestore.rules` şu an kaydedilmemiş değişiklik içeriyor; dokunma.

## 6. Faz 3 — Test ve yayın

1. **Site:** yerelde webhook'a örnek RevenueCat olayı (belgedeki "Sample Events") gönder → `events` satırı, komisyon hesabı doğru mu. RevenueCat panelinden "Send test event" → 200.
2. **Android:** Play iç test kanalı + lisans test hesabı. Kod gir → aylık kartta "1 ay ücretsiz" → satın al → Google penceresinde deneme görünüyor mu → RevenueCat'te `creator_code` özelliği ve TRIAL olayı → D1'de olay. Daha önce abone olmuş test hesabında `notEligible` mesajı.
3. **iOS:** TestFlight'ta kod sayfasının açıldığını ve kodun dolu geldiğini kontrol et. Apple teklif kodlarının sandbox/TestFlight'ta denenebilirliği sınırlı olabilir; denenemiyorsa yayından sonra yeni bir Apple hesabıyla gerçek dene (ücretsiz ay olduğu için para çıkmaz, hemen iptal edilir).
4. **Apple inceleme notu:** "The 'Have a code?' field opens Apple's offer code redemption page (App Store offer codes). No content is unlocked outside In-App Purchase."
5. Sürüm: 7.2.0 iOS incelemede; bu özellik bir sonraki sürüme (7.3.0) girer. `flutter analyze` temiz olmalı.

## 7. Faz 4 — İşletme (her yeni üretici için)

1. kavaid.app/admin/creators → "Yeni üretici" (kod, ad, oran, ay). Yeni üretici otomatik olarak 7 gün ücretsiz, beklemesiz açılır (§0.2).
2. App Store Connect → Subscriptions → Kavaid_Abonelikler → **Kavaid Aylık Premium (`kavaid_premium_monthly`)** → Subscription Prices "+" → offer codes listesi → **`creator-free-7d`** (yeni program; eski üreticiler `creator-free-month`) → Custom Codes "+" → kod = üretici kodu, sınır 25.000, "No End Date". Sonra yönetici sayfasında "iOS kodu hazır" işaretle. (**iOS kodu açılmadan üretici paylaşıma başlamamalı.**) Google Play'de yeni üretici için bir şey yapılmaz: tek teklif herkes için ortak.

Komisyon kuralları (`creatorStats`, 5 Ara düzeltmesi, örnek olaylarla denendi):
- Sayılan ödeme: INITIAL_PURCHASE, RENEWAL, NON_RENEWING_PURCHASE, REFUND_REVERSED. PRODUCT_CHANGE fiyatı sayılmaz (ücreti ayrı RENEWAL/INITIAL_PURCHASE ile gelir). İade = CANCELLATION + eksi fiyat, düşülür.
- Net = fiyat × (1 − vergi − mağaza payı); olayda yoksa vergi 0, mağaza payı %15.
- Süre ilk ücretli ödemeden başlar, takvim ayıyla: aylıkta ilk 12 ödeme, yıllıkta yalnız ilk yıl ödemesi (ikinci yıl yenilemesi sayılmaz). Penceredeki ödemenin iadesi 100 güne kadar düşülür.
- Sahiplik sırası: kodu girenler tablosu (ilk kod kalıcı) → abone özelliği `creator_code` → olaydaki `offer_code` (Apple'da kodu doğrudan kullananlar); bulunan kod sonraki yenilemeler için tabloya yazılır.
- Sandbox olayları sayılmaz. Son `hold_days` günün kazancı bekletilir (eski üreticiler 30, yeniler 0: iade sonraki ödemeden düşer).
- Link sayfası `/c/KOD` herkese İngilizce.
3. Üreticiye hazır mesaj (yönetici sayfası üretir):
   > Your code: **SHEHAB** · Link: kavaid.app/c/SHEHAB
   > Your followers get 1 month of Kavaid Premium free (iPhone and Android, new subscribers).
   > You earn 30% of our net revenue from everyone who keeps paying after the free month, for their first 12 months.
   > Your live stats: kavaid.app/creator/<token>
   > Payouts monthly via PayPal/Wise. Refunded payments are not counted.
4. Her ayın 1'i–5'i: yönetici sayfasında iki ay önceki dönemin komisyonu (30 gün iade beklemesi) → öde → "ödendi" kaydet.

## 8. Shehab için geçiş

Sistem yayınlanana kadar Shehab beklemeli. Hemen başlamak isterse geçici çözüm: iki mağazada `SHEHAB` custom code (iOS teklif kodu, Android promosyon kodu) ile 1 ay ücretsiz; o dönemin sayıları mağaza raporlarından elle alınır. Yeni sistemde aynı `SHEHAB` kodu oluşturulur (iOS custom code zaten var olur).

## 9. Açık noktalar (oturum başında kontrol et)

- purchases_flutter 9.16'da `PurchaseParams.subscriptionOption` ve `SubscriptionOption.tags` adları.
- ~~RevenueCat olayında iade biçimi~~ (5 Ara: belgeden doğrulandı, CANCELLATION + CUSTOMER_SUPPORT + eksi fiyat). Apple teklif kodunda `offer_code` alanına custom code mu (SHEHAB) yoksa teklif adı mı geldiği belgede yazmıyor; ilk gerçek kullanımda olayın `raw` alanından bak.
- Developer-determined Play teklifinin RevenueCat `subscriptionOptions` listesinde göründüğü (etiketler `rc-ignore-offer` ile).
- Cloudflare güvenlik kuralının `/api/rc-webhook` isteklerini engellemediği.

# Yayın için kalan adımlar (30 Aralık 2026)

Kod, testler ve Arapça metinler `claude/arapca-ingilizce-2` dalında hazır. Aşağıdakiler uygulamanın sahibinin
bilgisayarını ve mağaza hesaplarını gerektiriyor. Henüz hiçbiri yapılmadı.

## 1. Kodu al

- `git fetch`, sonra çalışma klasöründeki kaydedilmemiş dosyalara bak. `store_listing` içindeki diğer dosyaların
  güncel hâli yalnız o bilgisayarda: silme, üzerine yazma, commit etme (depo herkese açık).
- `claude/arapca-ingilizce-2`, GitHub'daki `iyilestirme/kod-temizligi`nin (7.4.0+5028) üstünde ve ileri sarılabilir.
  Bilgisayardaki dalda gönderilmemiş yeni commit varsa normal birleştir.
- `store_listing` altında yalnız bu klasör değişti.

## 2. Telefonda dene (sürümden önce)

- Yeni kurulum, telefon dili Arapça: tanıtımda "أي قاموس تريد؟" sorusu; iki seçeneği de dene.
- Arapça–İngilizce: Arapça kelime, İngilizce kelime (book, went, look at), İngilizce sesli okunuş, çekim tablosu.
- Arapça–Arapça: Arapça açıklama, çekim tablosu, paylaşma görseli.
- Yayındaki sürümün üstüne güncelleme: Arapça–Arapça kullanan aynı sözlükte kalmalı, listeleri durmalı.
- Türkçe telefonda arama ve çekim tablosu eskisi gibi çalışmalı.
- Profil > Sözlük dili'nden iki yönde geçiş.

## 3. Sürüm

- `pubspec.yaml` sürümünü yükselt. 5028 ya da daha yüksek bir yapı numarası konsolda kullanılmış olabilir, önce bak.
- Android: imzalı AAB o bilgisayarda derlenir (imza anahtarı depoda yok), Play Console'a yüklenir.
- iOS: Codemagic `ios-app-store` iş akışı TestFlight'a gönderir; App Store'a kendisi göndermez.

## 4. Mağaza sayfaları

- Önce yayındaki Arapça metinlerin tamamını kopyala (geri dönüş için; uzun açıklamalar depoda yok).
- Play (Arapça): `play_ar.txt`. App Store (Arapça): `ios_ar-SA.txt`. Sürüm notu: `NOTLAR.md`.
- App Store metinlerini yeni sürümün sayfasına gir. Tanıtım metnini yayındaki sürümde değiştirme: onaysız yayına girer.
- Play'de "Yönetilen yayınlama"yı aç; metin ve sürüm birlikte yayınlansın.
- App Store İngilizce (U.K.) adını denetle ("Arabic English Dictionary" geçiyor mu).
- Diğer dillerin metinlerine dokunma.

## 5. Arapça ekran görüntüleri

- Yeni sürümle, Arapça arayüzde çek. İlki İngilizce kelime kartı, ikincisi Arapça kelime kartı, üçüncüsü çekim tablosu.
- `tool/make_store_graphics.py` başlık ve çerçeveyi ekler; ekranları `store_listing/screens/ar/` klasöründen okur.

## 6. Gönderme

- İncelemeye göndermeden önce sahibine sor. Play'de kademeli başla (%5 → %20 → %100).
- Sonra 3–4 hafta metinlere dokunma, sıralamaları aynı kelimelerde karşılaştır.

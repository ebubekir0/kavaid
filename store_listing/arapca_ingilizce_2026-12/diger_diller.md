# Diğer dillerde değişecek mağaza satırları

Arapça–Arapça sözlük kalktığı için onu anan satırlar. Bunlar da yeni uygulama sürümüyle birlikte değişmeli.
Mağaza metinlerinin güncel hâli yalnız senin bilgisayarında; aşağıdakiler bildirilen satırlar ve bu depoda
bulunanlardır.

## Bilinen satırlar

**Fransızca (Google Play; App Store fr-FR ve fr-CA)**

Eski:

```
Dictionnaire arabe anglais et anglais arabe, plus un dictionnaire arabe arabe avec définitions simples
```

Yeni:

```
Dictionnaire arabe anglais et anglais arabe, avec des exemples traduits
```

**İngilizce (Google Play en-US)** – parantez içleri aynen kalır:

Eski:

```
Meanings also in Urdu (...), Turkish (...), Indonesian (...), Malay (...) and Arabic (معجم عربي عربي)
```

Yeni:

```
Meanings also in Urdu (...), Turkish (...), Indonesian (...) and Malay (...)
```

Dil sayısı yazan cümle varsa ("6 languages" gibi) 5 olmalı: İngilizce, Türkçe, Urduca, Endonezce, Malayca.

## Bu depoda bulunanlar (izlenen dosyalar)

| Dosya | Satır | Ne var | Ne yapılmalı |
|---|---|---|---|
| `store_listing/ar.txt` | 2, 5, 8 | Eski Arapça Play metni: başlık, kısa açıklama, ilk cümle | `play_ar.txt` bunun yerini alıyor. Dosyaya dokunulmadı; yayından sonra silinebilir. |
| `store_listing/README.md` | 7, 14 | `ar.txt` "Arapça–Arapça sözlük" ve eski Arapça ad | Dokunulmadı; kendi sürümünde güncelle. |
| `tool/make_store_graphics.py` | 69, 100–101, 109 | Arapça görsel başlıkları, İngilizce "6 languages" | Bu dalda güncellendi. |
| `docs/YERELLESTIRME_PLANI.md` | 183, 554, 702 ve 5.4 bölümü | Eski plan ve adlar | Geçmiş kaydı; başına "kaldırıldı" notu eklendi. |

Fransızca satır ve en-US satırı depodaki dosyalarda yok; yalnız mağaza konsollarında ve senin bilgisayarında.

## Kendi dosyalarında aranacak kelimeler

Diğer dillerin metinlerinde de geçebilir. Şunları ara: `عربي عربي`, `معجم`, `عربی عربی`, `Arabic-Arabic`,
`Arabic–Arabic`, `Arabic Arabic`, `monolingual`, `arabe arabe`, `arabe-arabe`, `Arab-Arab`, `Arab–Arab`,
`арабско-арабский`, `Arabisch-Arabisch`, `আরবি-আরবি`, `Arapça-Arapça`, `Arapça–Arapça`.

Urducada `معجم` ve Arapçada `معجم القرآن` (Kur'an sözlüğü) gibi başka anlamda geçenler kalabilir.

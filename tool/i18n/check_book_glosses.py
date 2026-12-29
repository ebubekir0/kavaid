"""Öğren anlam dosyalarını (gloss_<dil>.json) denetler ve books_meta.json'daki `available` listesini yazar.

Plan: docs/OGREN_COK_DIL_PLANI.md (Adım 3).

Kullanım (kavaid klasöründen):
    python tool/i18n/check_book_glosses.py            # denetle + available yaz
    python tool/i18n/check_book_glosses.py --dry      # yalnız denetle
    python tool/i18n/check_book_glosses.py --review   # inceleme CSV'leri (content/book_glosses/review_<dil>.csv)

Çıktı: konsol özeti, content/book_glosses/report.md
Uygulama yalnız hatasız kitapları gösterir (available[dil]).
"""
import argparse
import csv
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_book_glosses import BOOKS, LANGS, META, OUT, book_ids, load_book, source_hash  # noqa: E402

ARABIC = re.compile(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]')
LATIN = re.compile(r'[A-Za-z]')
TR_CHARS = re.compile(r'[çğışöüÇĞİŞÖÜ]')
TR_ONLY_CHARS = re.compile(r'[ğışĞİŞ]')  # ç, ö, ü Fransızcada da var
BENGALI = re.compile(r'[\u0980-\u09ff]')
TR_WORDS = {'ve', 'bir', 'için', 'idi', 'onun', 'çok', 'ile', 'gibi', 'değil', 'olarak', 'kadar'}
REVIEW_BOOKS = ('hz_yusuf', 'kucuk_prens')


def check(book_id, lang):
    """(hatalar, uyarılar, anlamlar)"""
    errors, warns = [], []
    path = f'{BOOKS}/{book_id}/gloss_{lang}.json'
    if not os.path.exists(path):
        return ['dosya yok'], [], None
    items = load_book(book_id).get('kelimeler', [])
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    gl = data.get('glosses', [])
    if len(gl) != len(items):
        return [f'uzunluk {len(gl)} ≠ {len(items)}'], [], None
    if data.get('source_hash') != source_hash(items):
        errors.append('source_hash eski (Arapça metin değişmiş, yeniden üret)')
    words = 0
    script_bad = tr_leak = 0
    for i, (it, g) in enumerate(zip(items, gl)):
        if it.get('type') == 'newline':
            if g:
                errors.append(f'[{i}] newline konumunda metin')
            continue
        words += 1
        if not (g or '').strip():
            errors.append(f'[{i}] boş anlam ({it.get("arapca")})')
            continue
        if lang == 'ur':
            if LATIN.search(g) or not ARABIC.search(g):
                script_bad += 1
        elif lang == 'bn':
            if LATIN.search(g) or ARABIC.search(g) or not BENGALI.search(g):
                script_bad += 1
        else:
            if ARABIC.search(g):
                script_bad += 1
            toks = set(re.findall(r'\w+', g.lower()))
            # Özel ad Türkçe ipucuyla aynı yazılmışsa sızıntı değil (ör. عَرُوج → Oruç)
            name = g.strip(' .,،؟!?:')
            if name[:1].isupper() and name in it.get('turkce', ''):
                continue
            # "kadar" Endonezce/Malaycada da kelime
            if (TR_ONLY_CHARS if lang == 'fr' else TR_CHARS).search(g) or toks & (TR_WORDS - {'kadar'}):
                tr_leak += 1
    if words:
        if lang == 'ur' and script_bad / words > 0.10:
            errors.append(f'Urduca yazı oranı düşük: {script_bad}/{words} anlam Arap harfli değil')
        elif lang != 'ur' and script_bad:
            errors.append(f'{script_bad} anlam o dilin harfleriyle değil')
        if tr_leak:
            errors.append(f'{tr_leak} anlamda Türkçe sızıntısı')
    return errors, warns, gl


def write_review(ids):
    os.makedirs(OUT, exist_ok=True)
    for lang in LANGS:
        rows = []
        for b in REVIEW_BOOKS:
            if b not in ids or not os.path.exists(f'{BOOKS}/{b}/gloss_{lang}.json'):
                continue
            items = load_book(b)['kelimeler']
            with open(f'{BOOKS}/{b}/gloss_{lang}.json', encoding='utf-8') as f:
                gl = json.load(f)['glosses']
            for i, (it, g) in enumerate(zip(items, gl)):
                if it.get('type') == 'word':
                    rows.append([b, i, it['arapca'], it.get('turkce', ''), g, ''])
        if not rows:
            continue
        path = f'{OUT}/review_{lang}.csv'
        with open(path, 'w', encoding='utf-8-sig', newline='') as f:
            w = csv.writer(f)
            w.writerow(['kitap', 'sira', 'arapca', 'turkce_ipucu', 'anlam', 'duzeltme'])
            w.writerows(rows)
        print(f'{path}: {len(rows)} satır')


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    ap = argparse.ArgumentParser()
    ap.add_argument('--dry', action='store_true')
    ap.add_argument('--review', action='store_true')
    args = ap.parse_args()
    ids = book_ids()
    if args.review:
        write_review(ids)
        return

    available = {l: [] for l in LANGS}
    lines = ['# Öğren anlam denetimi', '']
    ms_id_same = []
    for lang in LANGS:
        lines += [f'## {lang}', '']
        for b in ids:
            errors, warns, gl = check(b, lang)
            if errors == ['dosya yok']:
                lines.append(f'- {b}: dosya yok')
                continue
            if errors:
                lines.append(f'- **{b}**: ' + '; '.join(errors[:5]) + (f' (+{len(errors) - 5})' if len(errors) > 5 else ''))
            else:
                available[lang].append(b)
            if lang == 'ms' and gl is not None:
                _, _, gid = check(b, 'id')
                if gid:
                    pairs = [(a, c) for a, c in zip(gl, gid) if a]
                    same = sum(1 for a, c in pairs if a.strip().lower() == c.strip().lower())
                    if pairs and same / len(pairs) > 0.95:
                        ms_id_same.append(f'{b} (%{100 * same // len(pairs)})')
        lines += ['', f'Hatasız: {len(available[lang])}/{len(ids)}', '']
    if ms_id_same:
        lines += ['## Uyarı: Malayca ile Endonezce neredeyse aynı', '', *[f'- {x}' for x in ms_id_same], '']

    os.makedirs(OUT, exist_ok=True)
    with open(f'{OUT}/report.md', 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')
    for lang in LANGS:
        print(f'{lang}: {len(available[lang])}/{len(ids)} hatasız')
    print(f'Rapor: {OUT}/report.md')

    if not args.dry and os.path.exists(META):
        with open(META, encoding='utf-8') as f:
            meta = json.load(f)
        meta['available'] = available
        with open(META, 'w', encoding='utf-8') as f:
            json.dump(meta, f, ensure_ascii=False, indent=1)
            f.write('\n')
        print(f'{META}: available güncellendi')


if __name__ == '__main__':
    main()

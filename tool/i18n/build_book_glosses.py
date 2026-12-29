"""Öğren hikâyelerinin kelime anlamlarını Türkçe dışındaki dillere üretir.

Plan: docs/OGREN_COK_DIL_PLANI.md (Adım 2).

Model ve anahtar uygulamadaki lehçe çeviriyle aynı (lib/services/dialect_translation_service.dart):
gemini-3-flash-preview, thinkingLevel MINIMAL; anahtar GEMINI_API_KEY ortam değişkeni ya da
dart_defines.json (git'e girmez, lib/services/api_keys.dart ile aynı kaynak).

Kullanım (kavaid klasöründen):
    python tool/i18n/build_book_glosses.py --langs en id ms ur            # hepsi
    python tool/i18n/build_book_glosses.py --langs ur --books hz_yusuf    # tek dil, tek kitap
    python tool/i18n/build_book_glosses.py --langs en --force             # var olanın üstüne yaz
    python tool/i18n/build_book_glosses.py --meta --langs en id ms ur     # kitap/raf adlarını çevir
    python tool/i18n/build_book_glosses.py --sample hz_yusuf --langs en   # ilk 20 satırı göster

Girdi : assets/books/<kitap>/full_book.json   (kelimeler: [{type, arapca, turkce}])
Çıktı : assets/books/<kitap>/gloss_<dil>.json (kelimeler ile aynı uzunluk ve sırada anlam listesi)
        content/book_glosses/progress.json, errors_<dil>.jsonl

full_book.json'a hiç yazılmaz: sesler md5(arapça) ile bulunur, Arapça metin değişirse ses kaybolur.
"""
import argparse
import concurrent.futures as cf
import hashlib
import json
import os
import random
import sys
import threading
import time
import urllib.error
import urllib.request

BOOKS = 'assets/books'
OUT = 'content/book_glosses'
META = f'{BOOKS}/books_meta.json'
MODEL = os.environ.get('GLOSS_MODEL', 'gemini-3-flash-preview')
API = f'https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent'
LEGACY = {'kitab_kiraah_1', 'kitab_kiraah_2', 'kitab_kiraah_3', 'taysir_sira', 'siyer_nebi'}
LANGS = ('en', 'id', 'ms', 'ur', 'fr', 'bn')
CHUNK = 60
SENTENCE_END = ('.', '،', '؟', '!', '?', ':', '؛')

LANG_NOTES = {
    'en': 'English. Short dictionary-style glosses.',
    'id': 'Bahasa Indonesia (standard). Short glosses.',
    'ms': 'Bahasa Melayu (Malaysia). Use Malaysian words, not Indonesian ones '
          '(e.g. "boleh" not "bisa", "kereta" not "mobil", "sahaja" not "saja", "wang" not "uang").',
    'ur': 'Urdu in Urdu (Perso-Arabic) script. Short glosses; never use Latin letters.',
    'fr': 'French. Short dictionary-style glosses with correct accents; never leave an English or Turkish word. '
          'Prophets and companions as French-speaking Muslims write them (Youssouf, Moussa, Yacoub, Ibrahim, Bilal).',
    'bn': 'Bengali in Bengali script, standard colloquial (চলিত) language of Bangladesh. Short glosses; never use '
          'Latin or Arabic letters; transliterate names (ইউসুফ, মুসা, ইয়াকুব, আল্লাহ). End sentences with "।".',
}
LANG_NAMES = {'en': 'English', 'id': 'Indonesian', 'ms': 'Malay (Malaysia)', 'ur': 'Urdu', 'fr': 'French', 'bn': 'Bengali'}

_lock = threading.Lock()


def log(msg):
    print(time.strftime('%H:%M:%S'), msg, flush=True)


def source_hash(items):
    raw = json.dumps([(x.get('type'), x.get('arapca', '')) for x in items], ensure_ascii=False)
    return hashlib.sha1(raw.encode('utf-8')).hexdigest()[:12]


def load_book(book_id):
    with open(f'{BOOKS}/{book_id}/full_book.json', encoding='utf-8') as f:
        return json.load(f)


def book_ids():
    """Öğren rafında görünen kitaplar (books_meta.json); eski satın alınan kitaplar hariç."""
    with open(META, encoding='utf-8') as f:
        listed = json.load(f)['books']
    return [b for b in sorted(listed)
            if b not in LEGACY and os.path.isfile(f'{BOOKS}/{b}/full_book.json')]


def chunks(items):
    """Kelime indekslerini paragraf/cümle sınırlarından ≤CHUNK'lık parçalara böler."""
    parts, cur = [], []
    for i, it in enumerate(items):
        if it.get('type') == 'newline':
            if cur:
                parts.append(cur)
                cur = []
            continue
        cur.append(i)
        if len(cur) >= CHUNK:
            # son cümle sonuna kadar geri git
            cut = None
            for k in range(len(cur) - 1, len(cur) // 2, -1):
                if items[cur[k]].get('arapca', '').strip().endswith(SENTENCE_END):
                    cut = k + 1
                    break
            cut = cut or len(cur)
            parts.append(cur[:cut])
            cur = cur[cut:]
    if cur:
        parts.append(cur)
    return parts


def call_gemini(body, key, tries=6):
    data = json.dumps(body).encode('utf-8')
    for attempt in range(tries):
        req = urllib.request.Request(API, data=data, method='POST', headers={
            'Content-Type': 'application/json', 'x-goog-api-key': key})
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                out = json.loads(resp.read().decode('utf-8'))
            text = ''.join(p.get('text', '') for p in out['candidates'][0]['content']['parts'])
            return json.loads(text)
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt < tries - 1:
                time.sleep(min(60, 2 ** attempt + random.random() * 2))
                continue
            raise RuntimeError(f'HTTP {e.code}: {e.read()[:300]!r}') from e
        except (urllib.error.URLError, TimeoutError, KeyError, json.JSONDecodeError) as e:
            if attempt < tries - 1:
                time.sleep(2 ** attempt)
                continue
            raise RuntimeError(str(e)) from e


def gloss_body(title, items, idx, lang, context=None):
    """idx: anlamı istenen kelimeler; context: bağlam olarak verilen parça (varsayılan idx)."""
    text = ' '.join(items[i]['arapca'] for i in (context or idx))
    lines = '\n'.join(f'[{n}] {items[i]["arapca"]} — {items[i].get("turkce", "")}' for n, i in enumerate(idx))
    prompt = f"""You are preparing word-by-word glosses for an interactive Arabic graded reader.
Story: {title}
Target language: {LANG_NAMES[lang]} — {LANG_NOTES[lang]}

Full Arabic passage (context):
{text}

Numbered words. After each word there is a Turkish gloss written by our editors; use it ONLY as a hint
to the intended reading. Do NOT translate the Turkish — derive the meaning from the Arabic sentence.

{lines}

Rules:
- For every number give the meaning of that Arabic word AS USED IN THIS SENTENCE, 1–4 words.
- Keep attached particles/pronouns in the gloss when the Arabic word has them (e.g. وَقَالَ → "and he said").
- If the Arabic word ends with punctuation (. ، ؟ ! :), end the gloss with the equivalent punctuation in the target language.
- Proper names: the form used in Islamic contexts in the target language (en: Yusuf, Musa, Yaqub; id/ms: Yusuf, Musa, Yakub; ur: یوسف، موسیٰ، یعقوب; fr: Youssouf, Moussa, Yacoub; bn: ইউসুফ, মুসা, ইয়াকুব). For non-Islamic names use the usual form (Alice, Sherlock Holmes).
- No explanations, no transliteration, no brackets unless the Turkish hint uses them for an optional tense.
- Return exactly {len(idx)} items, numbers 0..{len(idx) - 1}."""
    return {
        'contents': [{'role': 'user', 'parts': [{'text': prompt}]}],
        'generationConfig': {
            'temperature': 0.0,
            'thinkingConfig': {'thinkingLevel': 'MINIMAL'},
            'responseMimeType': 'application/json',
            'responseSchema': {
                'type': 'OBJECT',
                'properties': {'glosses': {'type': 'ARRAY', 'items': {
                    'type': 'OBJECT',
                    'properties': {'i': {'type': 'INTEGER'}, 'g': {'type': 'STRING'}},
                    'required': ['i', 'g']}}},
                'required': ['glosses'],
            },
        },
    }


def _ask(title, items, idx, lang, key, context=None):
    """{idx içindeki sıra: anlam}; eksik dönebilir."""
    res = call_gemini(gloss_body(title, items, idx, lang, context), key)
    got = {}
    for g in res.get('glosses', []):
        i, v = g.get('i'), (g.get('g') or '').strip()
        if isinstance(i, int) and 0 <= i < len(idx) and v and i not in got:
            got[i] = v
    return got


def gloss_chunk(title, items, idx, lang, key):
    got, last = {}, None
    for _ in range(3):
        try:
            missing = [n for n in range(len(idx)) if n not in got]
            if not missing:
                break
            if not got:
                got = _ask(title, items, idx, lang, key)
            else:
                # model bir iki kelimeyi atladıysa yalnız onları, parçanın tamamı bağlamıyla sor
                sub = _ask(title, items, [idx[n] for n in missing], lang, key, context=idx)
                for k, v in sub.items():
                    got[missing[k]] = v
            last = f'{len(got)}/{len(idx)} anlam döndü'
        except RuntimeError as e:
            last = str(e)
    if len(got) == len(idx):
        return [got[n] for n in range(len(idx))]
    raise RuntimeError(last)


def load_progress():
    try:
        with open(f'{OUT}/progress.json', encoding='utf-8') as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def save_progress(progress):
    with _lock:
        os.makedirs(OUT, exist_ok=True)
        tmp = f'{OUT}/progress.json.tmp'
        with open(tmp, 'w', encoding='utf-8') as f:
            json.dump(progress, f, ensure_ascii=False, indent=1, sort_keys=True)
        os.replace(tmp, f'{OUT}/progress.json')


def log_error(lang, rec):
    with _lock:
        os.makedirs(OUT, exist_ok=True)
        with open(f'{OUT}/errors_{lang}.jsonl', 'a', encoding='utf-8') as f:
            f.write(json.dumps(rec, ensure_ascii=False) + '\n')


def build_one(book_id, lang, key, force, progress, pool):
    path = f'{BOOKS}/{book_id}/gloss_{lang}.json'
    book = load_book(book_id)
    items = book.get('kelimeler', [])
    sh = source_hash(items)
    if not force and os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            old = json.load(f)
        if old.get('source_hash') == sh and len(old.get('glosses', [])) == len(items):
            progress[f'{book_id}:{lang}'] = 'ok'
            return True
    title = book.get('title', book_id)
    parts = chunks(items)
    futs = {pool.submit(gloss_chunk, title, items, idx, lang, key): idx for idx in parts}
    glosses = [''] * len(items)
    failed = False
    for fut in cf.as_completed(futs):
        idx = futs[fut]
        try:
            for i, g in zip(idx, fut.result()):
                glosses[i] = g
        except RuntimeError as e:
            failed = True
            log_error(lang, {'book': book_id, 'first': idx[0], 'last': idx[-1], 'error': str(e)})
    if failed:
        progress[f'{book_id}:{lang}'] = 'error'
        save_progress(progress)
        log(f'✗ {book_id} [{lang}] hatalı, errors_{lang}.jsonl')
        return False
    out = {'book_id': book_id, 'lang': lang, 'source_hash': sh, 'model': MODEL, 'glosses': glosses}
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    os.replace(tmp, path)
    progress[f'{book_id}:{lang}'] = 'ok'
    save_progress(progress)
    log(f'✓ {book_id} [{lang}] {sum(1 for x in items if x.get("type") == "word")} kelime')
    return True


# ---------------------------------------------------------------- kitap/raf adları (--meta)

def meta_body(entries, langs):
    names = ', '.join(f'{l} = {LANG_NAMES[l]}' for l in langs)
    notes = '\n'.join(f'- {l}: {LANG_NOTES[l]}' for l in langs)
    prompt = f"""Translate the Turkish UI texts of an Arabic graded-reader library into: {names}.
{notes}
Book titles: use the established title in that language for world classics (e.g. "Savaş ve Barış" → "War and Peace"),
Islamic names in their usual Islamic form ("Hz. Yusuf" → en "Prophet Yusuf", id/ms "Nabi Yusuf", ur "حضرت یوسف").
Keep them short; descriptions one sentence. Return every key.

{json.dumps(entries, ensure_ascii=False, indent=1)}"""
    lang_props = {l: {'type': 'STRING'} for l in langs}
    return {
        'contents': [{'role': 'user', 'parts': [{'text': prompt}]}],
        'generationConfig': {
            'temperature': 0.0,
            'thinkingConfig': {'thinkingLevel': 'MINIMAL'},
            'responseMimeType': 'application/json',
            'responseSchema': {'type': 'OBJECT', 'properties': {'items': {'type': 'ARRAY', 'items': {
                'type': 'OBJECT',
                'properties': {'key': {'type': 'STRING'}, **lang_props},
                'required': ['key', *langs]}}}, 'required': ['items']},
        },
    }


def build_meta(langs, key, force):
    with open(META, encoding='utf-8') as f:
        meta = json.load(f)
    entries = {}
    for sh in meta['shelves']:
        if force or any(l not in sh['title'] for l in langs):
            entries[f'shelf:{sh["id"]}'] = sh['title']['tr']
    for bid, b in meta['books'].items():
        for field in ('title', 'description', 'author'):
            if b.get(field) and (force or any(l not in b[field] for l in langs)):
                entries[f'book:{bid}:{field}'] = b[field]['tr']
    if not entries:
        log('meta: çevrilecek metin yok')
        return
    keys = list(entries)
    for start in range(0, len(keys), 40):
        part = {k: entries[k] for k in keys[start:start + 40]}
        res = call_gemini(meta_body(part, langs), key)
        for it in res.get('items', []):
            k = it.get('key')
            if k not in part:
                continue
            kind, *rest = k.split(':')
            if kind == 'shelf':
                target = next(s for s in meta['shelves'] if s['id'] == rest[0])['title']
            else:
                target = meta['books'][rest[0]][rest[1]]
            for l in langs:
                if (it.get(l) or '').strip():
                    target[l] = it[l].strip()
        log(f'meta: {min(start + 40, len(keys))}/{len(keys)}')
    with open(META, 'w', encoding='utf-8') as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
        f.write('\n')


def sample(book_id, langs, n=20):
    book = load_book(book_id)
    items = book['kelimeler']
    for lang in langs:
        path = f'{BOOKS}/{book_id}/gloss_{lang}.json'
        if not os.path.exists(path):
            print(f'{path} yok')
            continue
        with open(path, encoding='utf-8') as f:
            gl = json.load(f)['glosses']
        print(f'\n{book_id} [{lang}]')
        shown = 0
        for it, g in zip(items, gl):
            if it.get('type') != 'word':
                continue
            print(f'  {it["arapca"]:<18} | {it.get("turkce", ""):<22} | {g}')
            shown += 1
            if shown >= n:
                break


def api_key():
    """Uygulamanın anahtarı: önce ortam, sonra dart_defines.json (asla yazdırılmaz)."""
    key = os.environ.get('GEMINI_API_KEY', '').strip()
    if key:
        return key
    try:
        with open('dart_defines.json', encoding='utf-8') as f:
            return (json.load(f).get('GEMINI_API_KEY') or '').strip()
    except (FileNotFoundError, json.JSONDecodeError):
        return ''


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    ap = argparse.ArgumentParser()
    ap.add_argument('--langs', nargs='+', default=list(LANGS), choices=LANGS)
    ap.add_argument('--books', nargs='+')
    ap.add_argument('--force', action='store_true')
    ap.add_argument('--meta', action='store_true', help='books_meta.json içindeki adları çevir')
    ap.add_argument('--sample', metavar='KITAP', help='üretilmiş anlamlardan ilk 20 satırı göster')
    ap.add_argument('--workers', type=int, default=4)
    args = ap.parse_args()

    if args.sample:
        sample(args.sample, args.langs)
        return
    key = api_key() or sys.exit('Anahtar yok: GEMINI_API_KEY ortamda ya da dart_defines.json içinde olmalı.')
    if args.meta:
        build_meta(args.langs, key, args.force)
        return

    ids = args.books or book_ids()
    bad = [b for b in ids if not os.path.isfile(f'{BOOKS}/{b}/full_book.json') or b in LEGACY]
    if bad:
        sys.exit(f'Geçersiz kitap: {", ".join(bad)}')
    progress = load_progress()
    ok = fail = 0
    with cf.ThreadPoolExecutor(max_workers=args.workers) as pool:
        for lang in args.langs:
            for b in ids:
                if build_one(b, lang, key, args.force, progress, pool):
                    ok += 1
                else:
                    fail += 1
    save_progress(progress)
    log(f'Bitti: {ok} tamam, {fail} hatalı')
    if fail:
        sys.exit(1)


if __name__ == '__main__':
    main()

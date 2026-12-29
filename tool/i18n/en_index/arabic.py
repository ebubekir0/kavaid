"""Arapça taraf: harekeli yazılışları karşılaştırılabilir yapma ve cümlede sözlük kelimesi bulma.

Burada yeni Arapça biçim üretilmez; yalnız uygulamanın verisindeki yazılışlar eşleştirilir.
"""
import collections
import json
import lzma
import os
import re
import sqlite3
import tempfile
import unicodedata

MARKS = 'ًٌٍَُِّْ'
AR_TOKEN = re.compile('[ء-ْٰـٓ-ٕٱ]+')
_noise = re.compile('[ـٰٓ-ٟۖ-ۭ]')
_mark_run = re.compile('[' + MARKS + ']+')
# Harf-i tarifi kelimenin parçası olan yazılışlar
_FIXED_ARTICLE = {'الله', 'اللهم', 'الذي', 'التي', 'الذين', 'اللذان', 'اللتان', 'اللاتي', 'اللواتي', 'اللائي',
                  'الآن', 'الءان'}


def shadda_first(s):
    """Harf üstündeki işaretleri tek sıraya koyar: şedde, sonra hareke."""
    return _mark_run.sub(lambda m: ''.join(sorted(m.group(0), key=lambda c: 0 if c == 'ّ' else 1)), s)


def canon(s):
    """Süs işaretleri atılır, şedde öne alınır, uzatmadan önceki hareke ve sükûn silinir,
    آ -> ءَا; böylece فِي/في, ءَامَنَ/آمَنَ gibi yazım farkları eşitlenir."""
    if not s:
        return ''
    s = unicodedata.normalize('NFC', s).replace('آ', 'ءَا').replace('ٱ', 'ا').replace('ىٰ', 'ى').replace('ٰ', 'َا')
    s = shadda_first(_noise.sub('', s).replace('ی', 'ي').replace('ک', 'ك')).replace('ْ', '')
    s = re.sub('َ(?=ا)|َ(?=ى)|ِ(?=ي(?![َُِّ]))|ُ(?=و(?![َُِّ]))', '', s)
    return s.replace('أ', 'ا').replace('إ', 'ا') if s[:1] in 'أإ' else s


def bare(s):
    return re.sub('[' + MARKS + ']', '', canon(s))


def strip_case(s):
    """Son hareke, tenvin ve nasb elifi atılır (canon'lu yazılış)."""
    return re.sub('[ًٌٍَُِ]+$', '', re.sub('(ًا|اً|ًى)$', '', s))


def no_article(s):
    """(harf-i tarifsiz yazılış, harf-i tarif var mıydı)."""
    m = re.match('^اَ?ل', s)
    if not m or len(bare(s)) < 4:
        return s, False
    r = re.sub('^ِا', 'اِ', s[m.end():])        # الِاجْتِمَاعُ -> اِجْتِمَاعُ
    if len(r) > 1 and r[1] == 'ّ':
        r = r[0] + r[2:]
    return r, True


def noun_stem(h):
    """İsimlerin karşılaştırma anahtarı: harf-i tarifsiz ve son harekesiz."""
    c = canon(h)
    if bare(c) in _FIXED_ARTICLE:
        return c
    r, _ = no_article(c)
    if r[:1] in 'أإ':
        r = 'ا' + r[1:]
    return strip_case(r)


def skeleton(s):
    """Harekesiz, hemzesiz, ى/ي ve ة/ه ayrımı olmayan yazılış."""
    return re.sub('[ءأإؤئ]', 'ا', bare(s)).replace('ى', 'ي').replace('ة', 'ه')


# Çekim tablolarında fiilin yanında duran yardımcı kelimeler
_TABLE_WORDS = {canon(x) for x in (
    'هُوَ هِيَ هُمَا هُمْ هُنَّ أَنْتَ أَنْتِ أَنْتُمَا أَنْتُمْ أَنْتُنَّ أَنَا نَحْنُ لَمْ لَمَّا مَا لَا لَنْ '
    'هو هي هما هم هن انت أنت انتما أنتما انتم أنتم انتن أنتن انا أنا نحن لم لما ما لا لن قد سوف').split()}


def verb_forms(path='assets/data/emsile.db.xz'):
    """({çekimli biçim: {mazi}}, {mazi: muzari}) — uygulamanın çekim tablolarından, canon'lu."""
    db = os.path.join(tempfile.gettempdir(), 'emsile_build.db')
    with open(db, 'wb') as f:
        f.write(lzma.open(path).read())
    forms, present = collections.defaultdict(set), {}

    def add(a, past):
        if ' ' in a.strip():
            return
        a = canon(a)
        if len(bare(a)) < 2 or a in _TABLE_WORDS or re.search('[ًٌٍ]', a):
            return
        forms[a].add(past)
        if a.endswith('ُ') and a[:1] in 'يتنا':         # cezm ve nasb hâli
            forms[a[:-1]].add(past)
            forms[a[:-1] + 'َ'].add(past)

    con = sqlite3.connect(db)
    rows = con.execute('SELECT mazi, muzari, emsile_24, cekim_mazi, cekim_muzari, cekim_emir FROM emsile').fetchall()
    con.close()
    for mazi, muzari, table, *conjugations in rows:
        past = canon(mazi)
        present[past] = canon(muzari)
        add(mazi, past)
        add(muzari, past)
        for blob in conjugations:
            for x in json.loads(blob or '[]'):
                if x.get('arapca'):
                    add(x['arapca'], past)
        for x in json.loads(table or '[]'):
            if x['isim'] in ('Fiil-i Mâzi', 'Fiil-i Muzâri', 'Emr-i Hâzır') and x.get('arapca'):
                add(x['arapca'], past)
    return forms, present


def without_prefixes(token):
    """Kelimenin kendisi ve önündeki و ف س ب ل ك harfleri atılmış olası hâlleri (canon'lu)."""
    c = canon(token)
    starts = {c}
    m = re.match('^[وف]َ(.+)$', c)
    if m and len(bare(m.group(1))) >= 2:
        starts.add(m.group(1))
    for s in list(starts):
        m = re.match('^(سَ|بِ|لِ|كَ|لَ|اَ)(.+)$', s)
        if m and len(bare(m.group(2))) >= 2:
            r = m.group(2)
            starts.add(r)
            if m.group(1) == 'لِ' and r.startswith('ل'):    # لِلْكِتَابِ
                q = r[1:]
                if len(q) > 1 and q[1] == 'ّ':
                    q = q[0] + q[2:]
                starts.add(q)
    return starts

"""İngilizce–Arapça yönün dizinini üretir: İngilizce madde başı -> tür kümeleri hâlinde Arapça karşılıklar.

Arapça arayüzde İngilizce bir kelime aranınca gösterilen madde (book: اسم كِتَابٌ، فعل يَحْجِزُ) buradan gelir.
Bütün Arapça karşılıklar uygulamanın kendi kayıtlarıdır; sıraları uygulamanın örnek cümlelerindeki
kullanım sıklığına göredir. Yeni Arapça veri üretilmez.

Kullanım (kavaid klasöründen; ~1 dakika):
    python tool/i18n/build_en_index.py --wordnet <klasör>/dict --cmudict <klasör>/cmudict.dict
  WordNet 3.1  : npm paketi wordnet-db 3.1.14 (package/dict)  — kelime türleri, eş anlamlılar
  CMU sözlüğü  : PyPI paketi cmudict 1.1.3 (cmudict/data/cmudict.dict) — Amerikan okunuşu
  İkisi de depoya konmaz; lisans metinleri assets/data/lang/en_ar_notices.txt içindedir.

Girdi : assets/data/sozluk.json.xz, assets/data/lang/en.json.xz, assets/data/emsile.db.xz, en_index/overrides.txt
Çıktı : assets/data/lang/en_ar.txt.xz (okuyan: lib/services/english_index.dart)
        1. satır: biçim adı, sözlük verisinin sürümü. Sonrakiler madde başına göre sıralı:
          madde ⇥ ağırlık ⇥ okunuş ⇥ kümeler ⇥ örnekler ⇥ yalın biçimleri
            kümeler : tür[/okunuş/]:yazılış#kayıt;yazılış#kayıt|tür:…   (#kayıt yoksa kartı da yok)
            örnekler: kayıt.sıra,kayıt.sıra      yalın biçimleri: '<see' önce see gösterilir, '>build' sonra
          madde ⇥ >go,…   yalnız çekimli biçim       madde ⇥ =color   aynı kelimenin başka yazımı
        assets/data/kullanim.txt.xz (okuyan: lib/services/word_usage.dart)
        1. satır: biçim adı, sozluk.json.xz sürümü. 2. satır: her kayda bir harf, 2·log2(1 + geçtiği örnek cümle).
Sözlük verisi değişince yeniden üretilmeli; test/english_index_test.dart uyuşmayan sürümü yakalar.
"""
import argparse
import collections
import json
import lzma
import math
import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [ROOT, os.path.join(ROOT, 'en_index')]
import english  # noqa: E402
from arabic import AR_TOKEN, bare, canon, verb_forms  # noqa: E402
from candidates import Candidates, _PREPOSITIONS  # noqa: E402
from dictionary_source import load_dictionary  # noqa: E402
from entries import FUNCTION_WORDS, Entries  # noqa: E402
from evidence import CHUNK, Evidence, Reader, example_pairs, in_parallel  # noqa: E402
from overrides import NO_RECORD, Overrides, excluded_records  # noqa: E402
from phrasal import Phrasal  # noqa: E402

FORMAT = 'kavaid-en-ar-1'
USAGE_FORMAT = 'kavaid-kullanim-1'
OUT = 'assets/data/lang/en_ar.txt.xz'
USAGE = 'assets/data/kullanim.txt.xz'
OVERRIDES = os.path.join(ROOT, 'en_index', 'overrides.txt')
MAX_EXAMPLES = 2
WORDNET_TYPES = 'nvar'
BASE_FIRST = {'saw', 'sent', 'bit'}     # geçmiş zaman anlamı kendi maddesinden (testere, gönderilmiş, gem) çok yaygın


def base_version():
    """sozluk.json.xz sürümü (embeddedWordsVersion)."""
    return re.search(r"embeddedWordsVersion = '(.+?)'",
                     open('lib/data/embedded_words_meta.dart', encoding='utf-8').read()).group(1)


def dictionary_version():
    """Uygulamanın İngilizce sözlük için kullandığı veri sürümü (EmbeddedWords.currentVersion)."""
    pack = re.search(r"'en': \(.*?version: '(.+?)'", open('lib/data/lang_packs_meta.dart', encoding='utf-8').read())
    return f'{base_version()}_en_{pack.group(1)}'


def write_xz(path, text):
    packed = lzma.compress(text.encode('utf-8'), preset=9 | lzma.PRESET_EXTREME)
    with open(path, 'wb') as f:
        f.write(packed)
    return len(packed)


class Index:
    def __init__(self, words, translations):
        forms, present = verb_forms()
        self.words, self.translations = words, translations
        self.cands = Candidates(words, translations, present, excluded_records(OVERRIDES, words))
        self.reader = Reader(self.cands, forms, present)
        self.evidence = Evidence(self.cands, self.reader)
        self.builder = Entries(self.cands, self.evidence, present)
        self.phrasal = Phrasal(self.cands, self.evidence, self.builder)
        self.overrides = Overrides(OVERRIDES, self.cands, self.builder)
        if self.overrides.errors:
            raise SystemExit('overrides.txt:\n  ' + '\n  '.join(self.overrides.errors))
        self.entries = {}           # kelime -> [(tür, [(yazılış, kayıt, puan, öbek)])]
        self.bases = {}             # kelime -> [(yalın, önce mi)]
        self.aliases = {}           # kelime -> '>go' | '=color'

    # ---------------------------------------------------------------- maddeler

    def weight(self, low):
        """Suggestion sırası ve yalın biçim seçimi için yaygınlık: örnek cümlelerde ve WordNet'te geçme sayısı."""
        used = self.phrasal.total.get(low) or self.evidence.en.get(low, 0)
        return round(10 * math.log2(1 + used + sum(english.WNPOS.get(low, {}).values()) / 4))

    def _is_headword(self, low):
        if ' ' not in low or low in self.overrides.entries:
            return True
        w = low.split()
        if w[0] == 'be':
            return False
        return low in english.WNPOS or len(w) == 2 and w[1] in _PREPOSITIONS and any(
            self.evidence.both[(low, key)] >= 2 for key in self.cands.table.get((low, 'v'), ()))

    def _entry(self, low):
        chosen = self.overrides.entries.get(low)
        if chosen is None:
            verbs = self.phrasal.build(low)
            if verbs:
                return [('v', verbs)]
            return [] if low in FUNCTION_WORDS else self.builder.build(low)
        groups = [(pos, [(text, i, None, self.cands.keys[i] if i != NO_RECORD else None) for text, i in items])
                  for pos, _, items in chosen]
        if any(added for _, added, _ in chosen):
            groups += [g for g in self.builder.build(low) if g[0] not in {p for p, _ in groups}]
        return groups

    def build_entries(self):
        table = {low for low, _ in self.cands.table} | set(self.overrides.entries)
        lows = sorted({x for x in table if self._is_headword(x)} | set(self.phrasal.headwords()))
        chunks = [lows[a:a + 500] for a in range(0, len(lows), 500)]
        for part in in_parallel(lambda ls: [(low, self._entry(low)) for low in ls], chunks):
            self.entries.update((low, groups) for low, groups in part if groups)

    # ---------------------------------------------------------------- çekimli biçimler, yazım farkları

    def _own_first(self, low, readings, ratio):
        """'building' önce kendi maddesiyle, 'saw' önce see ile açılır."""
        if low in BASE_FIRST:
            return False
        kinds = {k for _, _, k in readings}
        top = {pos: items[0][2] or 9 for pos, items in self.entries[low]}
        if low in self.overrides.entries or ratio >= 0.15 or kinds & {'cmp', 'sup'}:
            return True
        if kinds <= {'pl', '3s'}:
            return True
        if low in english.FORMS and 'past' in kinds:
            return False                                    # found, felt, saw, broke
        return max(top.get('a', 0), top.get('n', 0) if 'ing' in kinds else 0) >= (3 if 'pp' in kinds else 4)

    def link_forms(self):
        count = lambda w: sum(english.WNPOS.get(w, {}).values())
        for low in sorted(x for x in self.entries if ' ' not in x):
            readings = [r for r in english.lemmas(low) if r[2] != 'base' and r[0] in self.entries and r[0] != low]
            if not readings:
                continue
            ratio = count(low) / max(1, max(count(b) for b, _, _ in readings))
            strong = max(items[0][2] or 9 for _, items in self.entries[low])
            bases = list(dict.fromkeys(b for b, _, _ in readings))
            if low not in self.overrides.entries and ratio < 0.15 and strong < 3:
                activity = _activity(low, self.entries.pop(low))
                if activity:
                    self.entries[low] = [('n', activity)]   # driving: önce drive, sonra سِيَاقَةٌ
                    self.bases[low] = [(b, True) for b in bases]
                else:
                    self.aliases[low] = '>' + ','.join(bases)   # led, sizes: kendi maddesi zayıf, yalını yeter
            else:
                own_first = self._own_first(low, readings, ratio)
                self.bases[low] = [(b, not own_first) for b in bases]
        for low, readings in english.FORMS.items():
            bases = list(dict.fromkeys(b for b, _, _ in sorted(readings) if b in self.entries))
            if low not in self.entries and bases:
                self.aliases[low] = '>' + ','.join(sorted(bases, key=lambda b: -self.weight(b)))

    def runtime_bases(self, form):
        """Uygulamanın kurallı biçimler için yapacağı seçim (english_index.dart: basesOf)."""
        best = {}
        for base, pos, kind in english.regular_bases(form):
            if pos in {p for p, _ in self.entries.get(base, ())}:
                if (pos, kind) not in best or self.weight(base) > self.weight(best[(pos, kind)]):
                    best[(pos, kind)] = base
        return list(dict.fromkeys(sorted(best.values(), key=lambda b: -self.weight(b))))

    def correct_runtime_bases(self):
        """Kuralın yanlış yalın seçeceği yazılışlar açıkça yazılır (ör. hoping: hop değil hope)."""
        fixed = 0
        for low, groups in list(self.entries.items()):
            if ' ' in low or '-' in low:
                continue
            for pos in {p for p, _ in groups} & set('nva'):
                for form in regular_forms(low, pos):
                    if form in self.entries or form in self.aliases:
                        continue
                    right = [b for b, _, k in english.lemmas(form) if k != 'base' and b in self.entries]
                    chosen = self.runtime_bases(form)
                    if right and (not chosen or chosen[0] not in right):
                        self.aliases[form] = '>' + ','.join(dict.fromkeys(right))
                        fixed += 1
        return fixed

    def add_spellings(self):
        """colour = color: WordNet'in aynı eş kümede verdiği, yalnız yazımı farklı biçimler."""
        for (low, _), others in english.SYNONYMS.items():
            if ' ' in low or low in self.entries or low in self.aliases or not low.isalpha():
                continue
            same = [y for y in others if y in self.entries and _same_word(low, y)]
            if same:
                self.aliases[low] = '=' + max(same, key=self.weight)

    # ---------------------------------------------------------------- örnekler

    def pick_examples(self):
        """Her tür kümesi için, karşılığın gerçekten geçtiği kısa ve yalın bir örnek: kelime -> ['kayıt.sıra']."""
        self.phrasal.add_to(self.evidence._phrases)
        wanted = collections.defaultdict(set)
        for low, groups in self.entries.items():
            for _, items in groups:
                for text, i, _, key in items[:3]:
                    wanted[key or ('~', bare(text))].add(low)
        ease = {w: math.log2(1 + n) for w, n in self.evidence.en.items()}

        def scan(span):
            found = collections.defaultdict(list)
            for i in range(*span):
                if i in self.cands.excluded:
                    continue
                for k, arabic, text in example_pairs(self.words[i], self.translations[i]):
                    if not re.match(r"^[A-Z\"'“].*[.!?\"”]$", text) or not arabic:
                        continue
                    tokens = AR_TOKEN.findall(arabic)
                    keys = set().union(*(self.reader.arabic(t) for t in tokens)) if tokens else set()
                    keys |= {('~', bare(t)) for t in tokens}
                    hits = [key for key in keys if key in wanted]
                    if not hits:
                        continue
                    present = self.evidence.english_in(text)
                    words = [w.lower() for w in re.findall(r"[A-Za-z']+", text)]
                    cost = (abs(len(words) - 6) * 0.5 + max(0, len(words) - 9)
                            - 0.8 * sum(ease.get(w, 0) for w in words) / max(1, len(words))
                            + (2 if re.search(r'[0-9;:()\"“]', text) else 0) + (1 if '?' in text else 0))
                    for key in hits:
                        for low in wanted[key] & present:
                            exact = low in words or ' ' in low
                            r = found[(low, key)]
                            own = self.cands.keys[i] == key         # kelimenin kendi kaydının örneği
                            r.append((cost + (0 if exact else 0.7) - (2.5 if own else 0), i, k))
                            if len(r) > 6:
                                r.sort()
                                del r[3:]
            return {q: sorted(r)[:3] for q, r in found.items()}

        n = len(self.words)
        best = collections.defaultdict(list)
        for part in in_parallel(scan, [(x, min(x + CHUNK, n)) for x in range(0, n, CHUNK)]):
            for q, r in part.items():
                best[q] += r
        out = {}
        for low, groups in self.entries.items():
            chosen, used = [], set()
            # önce her kümenin ilk karşılığı, sonra sıradaki karşılıklar
            order = [(rank, g, items[rank]) for g, (_, items) in enumerate(groups) for rank in range(min(3, len(items)))]
            groups_done = set()
            for rank, g, (text, i, _, key) in sorted(order, key=lambda x: (x[0], x[1])):
                if len(chosen) == MAX_EXAMPLES or g in groups_done and len(groups) > 1 and rank == 0:
                    continue
                for cost, rec, k in sorted(best.get((low, key or ('~', bare(text))), ())):
                    sentence = self.translations[rec][1][k]
                    if sentence.lower() not in used:
                        used.add(sentence.lower())
                        chosen.append((g, rank, f'{rec}.{k}'))
                        groups_done.add(g)
                        break
            out[low] = [ref for _, _, ref in sorted(chosen)]
        return out

    # ---------------------------------------------------------------- yazma

    def usage(self):
        """Her kaydın kelimesi (ya da başlığın kendisi) kaç örnek cümlede geçiyor; yazımı hatalı kayıtlarda 0."""
        spelled = collections.Counter(
            c for i, w in enumerate(self.words) for _, arabic, _ in example_pairs(w, self.translations[i])
            for c in {canon(t) for t in AR_TOKEN.findall(arabic)})

        def count(i):
            if i in self.cands.excluded:
                return 0
            return max(self.evidence.ar.get(self.cands.keys[i], 0), spelled.get(canon(self.words[i]['harekeliKelime']), 0))

        return ''.join(chr(97 + round(2 * math.log2(1 + count(i)))) for i in range(len(self.words)))

    def lines(self, examples):
        for low, groups in self.entries.items():
            spelling = self.cands.spelling.get(low)
            head = max(spelling.items(), key=lambda x: (x[1], x[0] == low))[0] if spelling else low
            sounds = {pos: english.ipa(low, pos if pos in WORDNET_TYPES else 'x') for pos, _ in groups}
            main = next((s for s in sounds.values() if s), '')
            parts = []
            for pos, items in groups:
                own = f'/{sounds[pos]}/' if sounds[pos] and sounds[pos] != main else ''
                parts.append(f'{pos}{own}:' + ';'.join(
                    text if i == NO_RECORD else f'{text}#{i}' for text, i, _, _ in items))
            bases = ','.join(('<' if first else '>') + b for b, first in self.bases.get(low, ()))
            yield low, '\t'.join([head, str(self.weight(low)), main, '|'.join(parts), ','.join(examples[low]), bases])
        for low, target in self.aliases.items():
            yield low, f'{low}\t{target}'


_AGENT = re.compile('^(مُ(?!.َا.َ.َةٌ)|.َا.ِ)')


def _activity(low, groups):
    """-ing biçiminin mastar karşılıkları (selling: بَيْعٌ); yapanı anlatanlar (بَائِعٌ، مُمْسِكٌ) dışında. Zayıfsa boş."""
    if not low.endswith('ing') or 'n' not in english.WNPOS.get(low, {}):
        return []
    items = [x for x in dict(groups).get('n', ()) if not _AGENT.match(x[0])]
    return items if items and (items[0][2] or 0) >= 2 else []


def _same_word(a, b):
    """Yalnız İngiliz/Amerikan yazım farkı mı?"""
    def plain(w):
        for old, new in (('our', 'or'), ('ise', 'ize'), ('isa', 'iza'), ('isi', 'izi'), ('yse', 'yze'), ('tre', 'ter'),
                         ('ogue', 'og'), ('ence', 'ense'), ('aeo', 'eo'), ('ae', 'e'), ('oe', 'e'), ('grey', 'gray'),
                         ('ll', 'l'), ('mme', 'm'), ('que', 'k'), ('ough', 'o'), ('plow', 'plo'), ('axe', 'ax')):
            w = w.replace(old, new)
        return w
    return a != b and plain(a) == plain(b)


def regular_forms(w, pos):
    """Kurallı çekim: denetim için (uygulama yalnız ters yönü bilir)."""
    vowels = 'aeiou'
    consonant_y = w.endswith('y') and w[-2:-1] not in vowels
    double = len(w) > 2 and w[-1] not in vowels + 'wxyh' and w[-2] in vowels and w[-3] not in vowels
    s = w[:-1] + 'ies' if consonant_y else w + 'es' if w.endswith(('s', 'x', 'z', 'ch', 'sh')) else w + 's'
    if pos == 'n':
        return [s]
    stem = w[:-1] if w.endswith('e') and not w.endswith(('ee', 'oe', 'ye')) else w + w[-1] if double and len(w) < 6 else w
    if pos == 'v':
        past = w[:-1] + 'ied' if consonant_y else (stem if stem != w[:-1] else w[:-1]) + 'ed'
        return [s, past, (w[:-2] + 'y' if w.endswith('ie') else stem) + 'ing']
    base = w[:-1] + 'i' if consonant_y else stem
    return [base + 'er', base + 'est'] if len(w) < 7 else []


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--wordnet', required=True, help='WordNet 3.1 dict klasörü')
    ap.add_argument('--cmudict', required=True, help='cmudict.dict dosyası')
    ap.add_argument('--out', default=OUT)
    args = ap.parse_args()
    english.load_wordnet(args.wordnet)
    english.load_cmu(args.cmudict)
    with lzma.open('assets/data/lang/en.json.xz', 'rt', encoding='utf-8') as f:
        translations = json.load(f)

    index = Index(load_dictionary(), translations)
    index.build_entries()
    index.link_forms()
    fixed = index.correct_runtime_bases()
    index.add_spellings()
    examples = index.pick_examples()
    lines = [line for _, line in sorted(index.lines(examples))]
    text = f'{FORMAT}\t{dictionary_version()}\n' + '\n'.join(lines) + '\n'
    size = write_xz(args.out, text)
    write_xz(USAGE, f'{USAGE_FORMAT}\t{base_version()}\n{index.usage()}\n')
    with_example = sum(1 for x in examples.values() if x)
    print(f'{args.out}: {len(index.entries)} madde ({with_example} örnekli), {len(index.aliases)} başka biçim '
          f'({fixed} elle düzeltilen kurallı), {len(text.encode()) / 1e6:.2f} MB -> {size / 1e6:.2f} MB')


if __name__ == '__main__':
    main()

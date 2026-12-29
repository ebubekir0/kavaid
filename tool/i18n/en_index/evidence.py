"""Uygulamanın örnek cümle çiftlerinden sayım: bir İngilizce kelime ile bir Arapça öbek kaç cümlede
karşılıklı geçiyor. Hangi karşılığın gerçekten ve ne sıklıkta kullanıldığını bu gösterir."""
import collections
import multiprocessing
import re

from arabic import AR_TOKEN, bare, canon, no_article, strip_case, without_prefixes
from english import lemmas

_attached_pronoun = re.compile('(?:هُما|هِما|كُما|هُم|هِم|هُنَّ|هِنَّ|كُم|كُنَّ|ها|نا|ني|هُ|هِ|كَ|كِ|ي)$')
_english_word = re.compile(r"[A-Za-z][A-Za-z'’\-]*")
CHUNK = 2000


_job = None


def _run(part):
    return _job(part)


def in_parallel(job, parts):
    """Linux'ta 4 işlemle, Windows'ta sırayla (orada alt işlem hazır veriyi paylaşmaz)."""
    global _job
    if 'fork' not in multiprocessing.get_all_start_methods():
        return [job(p) for p in parts]
    _job = job                                  # alt işlemler hazır veriyi kopyalamadan görür
    with multiprocessing.get_context('fork').Pool(4) as pool:
        return pool.map(_run, parts)


def example_pairs(record, item):
    """Kaydın örnekleri: (sıra, Arapça, İngilizce); sıra uygulamadaki örnek listesinin sırasıdır."""
    if isinstance(item, list):
        k = 0
        for o in record.get('ornekCumleler') or []:
            if not isinstance(o, dict):
                continue
            if k >= len(item[1]):
                return
            yield k, o.get('arapcaCümle') or o.get('arapcaCumle') or '', item[1][k]
            k += 1


class Reader:
    """Cümledeki kelimelerin hangi sözlük maddeleri olabileceğini bulur."""

    def __init__(self, cands, verb_forms, present_forms):
        self.verbs = collections.defaultdict(set)
        for form, pasts in verb_forms.items():
            for past in pasts:
                self.verbs[form].add(('v', present_forms[past]))
        for i, w in enumerate(cands.words):
            if cands.keys[i] and cands.keys[i][0] == 'v':
                conj = w.get('fiilCekimler') or {}
                for f in (conj.get('maziForm'), conj.get('muzariForm')):
                    f = canon(f or '')
                    if f and ' ' not in f:
                        self.verbs[f].add(cands.keys[i])
                self.verbs[canon(w['harekeliKelime'])].add(cands.keys[i])
        self.nouns = collections.defaultdict(set)
        for key in cands.groups:
            if key[0] == 'n':
                self.nouns[key[1]].add(key)
        self.plurals = cands.plural_of              # حَقَائِقُ geçişi حَقِيقَةٌ için de sayılır
        self._ar, self._en = {}, {}

    def arabic(self, token):
        r = self._ar.get(token)
        if r is not None:
            return r
        out, whole, exact = set(), canon(token), False
        for c in sorted(without_prefixes(token), key=lambda x: (-len(x), x)):
            # kelimenin bütünü sözlükteyse tek harfi ek sayıp başka kelimeye bağlama (وَلَدٌ -> لَدٌ)
            if exact and c != whole and len(whole) - len(c) <= 2 and not whole.startswith(('ال', 'اَل')):
                break
            spellings = {c}
            m = _attached_pronoun.search(c)
            if m and len(bare(c[:m.start()])) >= 2:
                x = c[:m.start()]
                spellings.add(x)
                if x.endswith('و'):
                    spellings.add(x + 'ا')
                if x.endswith('ا'):
                    spellings.add(x[:-1] + 'ى')
            for x in spellings:
                if x in self.verbs:
                    out |= self.verbs[x]
                n, article = no_article(x)
                if not article and x in self.verbs and re.search('[َُِ]$', x) and not (
                        x.endswith(('ُ', 'ِ')) and x[:1] not in 'يتنا'):
                    continue
                if n[:1] in 'أإ':
                    n = 'ا' + n[1:]
                stem = strip_case(n)
                for q in (stem, stem[:-1] + 'ة' if stem.endswith('ت') else None):
                    if q:
                        out |= self.nouns.get(q, set()) | self.plurals.get(q, set())
            exact = c == whole and bool(out)
        self._ar[token] = out
        return out

    def english(self, word):
        word = word.lower().replace('’', "'")
        r = self._en.get(word)
        if r is None:
            w = word[:-2] if word.endswith("'s") else word
            r = self._en[word] = frozenset([w] + [b for b, _, _ in lemmas(w)])
        return r


class Evidence:
    """ar/en: tek tek geçtiği cümle sayısı; both: birlikte; own: birlikte, ama kelimenin kendi kaydındaki örnekte."""

    def __init__(self, cands, reader):
        self.cands, self.reader = cands, reader
        phrases = collections.defaultdict(list)          # ilk kelime -> [(kelimeler, öbek)]
        wanted = collections.defaultdict(set)            # Arapça öbek -> aday İngilizce maddeler
        for (low, _), groups in cands.table.items():
            words = low.split()
            if len(words) > 1:
                phrases[words[0]].append((words, low))
            for key in groups:
                wanted[key].add(low)
        self._phrases, self._wanted = phrases, wanted
        self.ar, self.en, self.both, self.own = (collections.Counter() for _ in range(4))
        n = len(cands.words)
        for part in in_parallel(self._count, [(x, min(x + CHUNK, n)) for x in range(0, n, CHUNK)]):
            for total, counted in zip((self.ar, self.en, self.both, self.own), part):
                total.update(counted)

    def english_in(self, text):
        """Cümlede geçen İngilizce maddeler (yalın biçimleriyle; öbekler dâhil)."""
        tokens = [self.reader.english(w) for w in _english_word.findall(text)]
        found = set().union(*tokens) if tokens else set()
        for p in range(len(tokens) - 1):
            for b in tokens[p]:
                for words, low in self._phrases.get(b, ()):
                    if p + len(words) <= len(tokens) and all(
                            words[q] in tokens[p + q] for q in range(1, len(words))):
                        found.add(low)
        return found

    def _count(self, span):
        ar, en, both, own = (collections.Counter() for _ in range(4))
        for i in range(*span):
            for _, arabic, english in example_pairs(self.cands.words[i], self.cands.english[i]):
                keys = set()
                for t in AR_TOKEN.findall(arabic):
                    keys |= self.reader.arabic(t)
                found = self.english_in(english)
                en.update(found)
                ar.update(keys)
                for key in keys:
                    for low in self._wanted.get(key, ()):
                        if low in found:
                            both[(low, key)] += 1
                            if self.cands.keys[i] == key:
                                own[(low, key)] += 1
        return ar, en, both, own

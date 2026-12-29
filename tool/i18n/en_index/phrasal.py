"""Edatlı fiiller (look at, listen to, depend on). Hangi Arapça fiilin hangi harf-i cerle bu anlama
geldiği kayıtların harf-i cer bilgisinden okunur (نَظَرَ ||HARFI_CER:إلى=to look at …); karşılık o
harf-i cerle birlikte gösterilir: يَنْظُرُ إِلَى. Sıra, örnek cümlelerde birlikte geçme sayısına göredir."""
import collections
import math
import re

from arabic import AR_TOKEN, bare
from candidates import _PREPOSITIONS
from english import WNPOS, lemmas
from evidence import CHUNK, example_pairs, in_parallel

ENGLISH = set(_PREPOSITIONS) | {'into', 'after', 'through', 'between', 'around'}
# harekesiz yazılışı -> gösterilen yazılış
ARABIC = {'ب': 'بِـ', 'ل': 'لِـ', 'على': 'عَلَى', 'إلى': 'إِلَى', 'عن': 'عَنْ', 'من': 'مِنْ', 'في': 'فِي', 'مع': 'مَعَ',
          'بين': 'بَيْنَ', 'حول': 'حَوْلَ', 'ضد': 'ضِدَّ'}
_MARKS = re.compile('[\u064B-\u0652\u0670ـ…. ]')
_PRONOUN = '(?:ه|ها|هم|هما|هن|ك|كم|كما|كن|ي|نا)?$'
_IN_SENTENCE = {'على': '^و?(?:على|علي' + _PRONOUN + ')', 'إلى': '^و?[إا]ل(?:ى$|ي' + _PRONOUN + ')',
                'من': '^و?(?:من' + _PRONOUN + '|من[يه])', 'عن': '^و?(?:عن' + _PRONOUN + '|عن[يه])',
                'في': '^و?في' + _PRONOUN, 'مع': '^و?مع' + _PRONOUN, 'ب': '^ب..', 'ل': '^ل..',
                'بين': '^و?بين', 'حول': '^و?حول', 'ضد': '^ضد'}
_IN_SENTENCE = {k: re.compile(v) for k, v in _IN_SENTENCE.items()}
MAX_ITEMS = 4
MIN_SCORE = 2.4


def government(item):
    """Kaydın harf-i cer bilgisi: [(harf, 'look at', kaçıncı anlam)]."""
    out = []
    for part in item[0].split('||')[1:] if isinstance(item, list) else ():
        name, _, glosses = part.partition(':')[2].partition('=')
        harf = _MARKS.sub('', name)
        if harf not in ARABIC:
            continue
        for n, g in enumerate(glosses.split(',')):
            g = re.sub(r'\([^)]*\)|…|\.\.\.|\b(?:someone|something|somebody)\b', ' ', g.lower())
            words = g.split()
            if words[:1] == ['to'] and 3 <= len(words) <= 4:
                out.append((harf, ' '.join(words[1:]), n))
    return out


class Phrasal:
    def __init__(self, cands, evidence, builder):
        self.c, self.e, self.builder = cands, evidence, builder
        self.found = collections.defaultdict(lambda: collections.defaultdict(list))  # look at -> öbek -> [(sıra, kayıt, harf)]
        for i, key in enumerate(cands.keys):
            if key and key[0] == 'v':
                for harf, phrase, n in government(cands.english[i]):
                    if self._is_phrase(phrase):
                        self.found[phrase][key].append((n, i, harf))
        for (low, cls), groups in cands.table.items():      # edatsız karşılıklar: deal with = يُعَالِجُ
            if cls == 'v' and low in self.found:
                for key, records in groups.items():
                    if not any(tag for _, _, tag in records):
                        self.found[low][key] += [(n, i, None) for n, i, _ in records]
        self._count()

    @staticmethod
    def _is_phrase(phrase):
        w = phrase.split()
        return w[-1] in ENGLISH and w[0] != 'be' and 'v' in WNPOS.get(w[0], {}) and (len(w) == 2 or phrase in WNPOS)

    def _count(self):
        """Cümlede 'look at' ile نَظَرَ + إلى birlikte kaç kez geçiyor."""
        first = collections.defaultdict(list)
        for phrase in self.found:
            w = phrase.split()
            first[w[0]].append((w, phrase))

        def scan(span):
            total, together, with_harf = (collections.Counter() for _ in range(3))
            for i in range(*span):
                for _, arabic, english in example_pairs(self.c.words[i], self.c.english[i]):
                    words = [w.lower() for w in re.findall(r"[A-Za-z']+", english)]
                    phrases = {phrase for p, word in enumerate(words)
                               for b in {word} | {b for b, pos, _ in lemmas(word) if pos == 'v'}
                               for w, phrase in first.get(b, ()) if words[p + 1:p + len(w)] == w[1:]}
                    if not phrases:
                        continue
                    total.update(phrases)
                    tokens = AR_TOKEN.findall(arabic)
                    plain = [bare(t) for t in tokens]
                    keys = [self.e.reader.arabic(t) for t in tokens]
                    for phrase in phrases:
                        for key, records in self.found[phrase].items():
                            at = next((p for p, k in enumerate(keys) if key in k), None)
                            if at is None:
                                continue
                            together[(phrase, key)] += 1
                            for harf in {h for _, _, h in records if h}:
                                if any(_IN_SENTENCE[harf].search(x) for x in plain[at + 1:]):
                                    with_harf[(phrase, key, harf)] += 1
            return total, together, with_harf

        n = len(self.c.words)
        self.total, self.together, self.with_harf = (collections.Counter() for _ in range(3))
        for part in in_parallel(scan, [(x, min(x + CHUNK, n)) for x in range(0, n, CHUNK)]):
            for whole, counted in zip((self.total, self.together, self.with_harf), part):
                whole.update(counted)

    def _harf(self, phrase, key):
        """Fiilin bu anlamda aldığı harf-i cer; bilgi edatsız kullanımı da veriyorsa ve cümleler onu gösteriyorsa None."""
        support = collections.Counter(h for _, _, h in self.found[phrase][key])
        harfs = [h for h in support if h]
        if not harfs:
            return None
        best = max(harfs, key=lambda h: (self.with_harf[(phrase, key, h)], support[h]))
        if None in support and self.with_harf[(phrase, key, best)] < 0.5 * self.together[(phrase, key)]:
            return None
        return best

    def score(self, phrase, key):
        records = self.found[phrase][key]
        n = self.together[(phrase, key)]
        return (1.4 * math.log2(1 + n) + 0.5 * math.log2(1 + len({i for _, i, _ in records}))
                + (0.5 if min(r[0] for r in records) == 0 else 0) + 0.1 * math.log2(1 + self.e.ar[key]))

    def build(self, phrase):
        """[(yazılış, kayıt, puan, öbek)]; harf-i cer bilgisi zayıfsa boş (genel kural karar verir)."""
        if phrase not in self.found:
            return []
        ranked = sorted(((self.score(phrase, key), key) for key in self.found[phrase]), reverse=True)
        if ranked[0][0] < MIN_SCORE:
            return []
        out, shown = [], set()
        limit = max(1.4, 0.5 * ranked[0][0])
        for score, key in ranked:
            if score < limit and out or len(out) == MAX_ITEMS:
                break
            i = self.builder.record_order(key, [(n, i, None) for n, i, _ in self.found[phrase][key]])[0]
            text = self.builder.display(key, i, 'v')
            harf = self._harf(phrase, key)
            text = f'{text} {ARABIC[harf]}' if harf else text
            if bare(text) not in shown:
                shown.add(bare(text))
                out.append((text, i, score, key))
        return out

    def headwords(self):
        """Madde yapılacak öbekler: WordNet'tekiler ve örnek cümlelerde gerçekten geçenler."""
        return [p for p in self.found if p in WNPOS or self.total[p] >= 3 and any(
            self.together[(p, key)] >= 2 for key in self.found[p])]

    def add_to(self, phrases):
        """Örnek ararken bu öbekler de tanınsın (Evidence.english_in)."""
        for phrase in self.headwords():
            words = phrase.split()
            if all(words != w for w, _ in phrases[words[0]]):
                phrases[words[0]].append((words, phrase))

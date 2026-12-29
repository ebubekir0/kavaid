"""Elle seçilen karşılıklar (overrides.txt): işlev kelimeleri ve verideki yanıltıcı kayıtların öne geçtiği maddeler.

Karşılık yazılmaz, seçilir: her biri uygulamanın verisinde bulunamazsa liste reddedilir.
"""
import collections
import re
import unicodedata

from arabic import canon, noun_stem, skeleton
from entries import ADVERBIAL
from phrasal import ARABIC

NO_RECORD = -1


def excluded_records(path, words):
    """'! kayıt başlık' satırları: yazımı hatalı olduğu için karşılık yapılmayan kayıtlar."""
    out = set()
    for line in open(path, encoding='utf-8'):
        m = re.match(r'!\s*(\d+)\s+(.+?)(?:\s*\(.*\))?\s*$', line)
        if m:
            i = int(m.group(1))
            if canon(words[i]['harekeliKelime']) != canon(m.group(2)):
                raise SystemExit(f'overrides.txt: {i}. kayıt {m.group(2)} değil, {words[i]["harekeliKelime"]}')
            out.add(i)
    return out


class Overrides:
    """entries: kelime -> [(tür, eklenir mi, [(yazılış, kayıt | -1)])]; boş liste: madde yapılmaz."""

    def __init__(self, path, cands, entries):
        self.c, self._display = cands, entries.display
        self._by_headword, self._by_canon = collections.defaultdict(list), collections.defaultdict(list)
        self._by_present = collections.defaultdict(list)
        for i, w in enumerate(cands.words):
            h = (w['harekeliKelime'] or '').strip()
            self._by_headword[h].append(i)
            self._by_canon[canon(h)].append(i)
            present = ((w.get('fiilCekimler') or {}).get('muzariForm') or '').strip()
            if present and cands.keys[i] and cands.keys[i][0] == 'v':
                self._by_present[canon(present)].append(i)
        self._sentences = unicodedata.normalize('NFC', '\n'.join(
            o.get('arapcaCümle') or '' for w in cands.words for o in w.get('ornekCumleler') or []
            if isinstance(o, dict)))
        self.errors, self.entries = [], {}
        for line in open(path, encoding='utf-8'):
            line = line.strip()
            if line and line[0] not in '#!':
                self._parse(line)

    def _parse(self, line):
        left, right = line.split('=', 1)
        for low in (x.strip() for x in left.split(',')):
            if low in self.entries:
                self.errors.append(f'{low}: iki kez yazılmış')
            self.entries[low] = groups = []
            if right.strip() == '-':
                continue
            for block in right.split('|'):
                pos, texts = block.split(':', 1)
                pos = pos.strip()
                groups.append((pos.lstrip('+'), pos.startswith('+'), [
                    self._find(low, pos.lstrip('+'), t.strip()) for t in texts.split('،') if t.strip()]))

    def _in_sentences(self, text):
        text = re.escape(unicodedata.normalize('NFC', text))
        return re.search('(?<![ء-ْٰٱ])' + text + '(?![ء-ْٰٱ])', self._sentences) is not None

    def _find(self, low, pos, text):
        verb, _, harf = text.rpartition(' ')
        if pos in 'va' and harf in ARABIC.values():         # يَنْظُرُ إِلَى، فَخُورٌ بِـ: kayıt kelimenin kendisi
            found, i = self._find_word(low, pos, verb)
            return f'{found} {harf}', i
        return self._find_word(low, pos, text)

    def _find_word(self, low, pos, text):
        """Yazılışın kaydı. '~x': kaydı yok, yalnız örnek cümlelerde geçiyor; '123:x': belirli kayıt."""
        words, types = self.c.words, self.c.types
        if text[0] == '~':
            if not self._in_sentences(text[1:]):
                self.errors.append(f'{low}: örnek cümlelerde yok: {text[1:]}')
            return text[1:], NO_RECORD
        present = lambda i: canon((words[i].get('fiilCekimler') or {}).get('muzariForm') or '')
        m = re.match(r'^(\d+):(.+)$', text)
        if m:
            i, text = int(m.group(1)), m.group(2)
            head = words[i]['harekeliKelime']
            # aynı kelimenin cümlede geçen başka hâli de olur: 3343:الْيَوْمَ
            if canon(text) not in (canon(head), present(i)) and not (
                    skeleton(noun_stem(head)) in (skeleton(noun_stem(text)), skeleton(text)) and self._in_sentences(text)):
                self.errors.append(f'{low}: {i}. kayıt {text} değil')
            return text, i
        found = self._by_headword.get(text) or self._by_canon.get(canon(text)) or []
        if pos == 'v' and self._by_present.get(canon(text)):
            found = self._by_present[canon(text)]
        if not found and pos != 'v':            # başlığı الـ'lı ya da başka hâlde olan kayıt: maddede bu yazılışla gösterilir
            for stem in (noun_stem(text), noun_stem(text) + 'ي'):
                found = found or [i for i in self.c.groups.get(('n', stem), ()) if types[i] not in ADVERBIAL
                                  and canon(self._display(('n', stem), i, pos)) == canon(text)]
        if not found:
            self.errors.append(f'{low}: sözlükte yok: {text}')
            return text, NO_RECORD
        meant = {low, 'to ' + low}

        def rank(i):
            head = canon(words[i]['harekeliKelime'])
            matches = 0 if meant & set(self.c.glosses(i)) else 1
            if pos == 'v':                      # mazi başlıklı kayıt önce
                past = canon((words[i].get('fiilCekimler') or {}).get('maziForm') or '')
                return (0 if head == past else 1, matches, i)
            return (matches, 1 if types[i] in ('imperative', 'passive', 'prohibitive') else 0,
                    0 if words[i]['harekeliKelime'].strip() == text else 1, i)

        return text, min(found, key=rank)

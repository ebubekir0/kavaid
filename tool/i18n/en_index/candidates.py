"""Uygulamanın İngilizce anlamlarından ters dizin: İngilizce kelime -> aday Arapça kayıtlar.

Arapça kayıtlar 'öbek'lere toplanır: aynı fiilin mazi/muzari kayıtları, aynı ismin الـ'lı, tenvinli
kayıtları bir öbektir. Öbek anahtarı fiilde ('v', muzari), ötekilerde ('n', yalın yazılış).
"""
import collections
import re

from arabic import bare, canon, noun_stem, strip_case
from english import FORMS, SYNONYMS, WNPOS, lemmas

# Aday etiketleri: doğrudan anlam (boş) dışındakileri örnek cümleler doğrulamalı
PREPOSITION = 'edat'      # kayıttaki anlam 'wait for', aranan 'wait'
SYNONYM = 'eş anlam'      # kayıttaki anlam aranan kelimenin WordNet eş anlamlısı
SINGULAR = 'tekil'        # kayıttaki anlam çoğul ('ancestors'), aranan tekili


def _fold(s):
    s = s.lower().replace('i̇', 'i')
    for a, b in zip('ışğüöçâîû', 'isguocaiu'):
        s = s.replace(a, b)
    return re.sub("['’`]", '', s)


def record_type(tur):
    """Kaydın Türkçe tür etiketinden kaba tür (uygulamadaki word_type_label.dart'ın karşılığı)."""
    s = _fold(tur or '')
    has = s.__contains__
    if has('deyim'):
        return 'idiom'
    if has('cumle') or has('ifade') or has('obeg'):
        return 'expression'
    if has('mechul') and (has('mazi') or has('muzari')):
        return 'passive'
    if has('nehiy') or has('nehy'):
        return 'prohibitive'
    if has('nakis') or has('mazi') or has('muzari'):
        return 'verb'
    if has('emir') and has('fiil'):
        return 'imperative'
    if has('mastar') or has('masdar'):
        return 'masdar'
    if has('tafdil'):
        return 'elative'
    if has('fail') or has('meful') or has('mefool'):
        return 'participle'
    if has('ozel isim'):
        return 'proper'
    if has('mevsul'):
        return 'rel'
    if has('isaret'):
        return 'dem'
    if has('soru'):
        return 'int'
    if has('tamlama'):
        return 'phrase'
    if has('zamir'):
        return 'prep+pron' if has('harf') or has('edat') else 'pron'
    first = s.split(',')[0]
    if 'sifat' in first:
        return 'adj'
    if 'zarf' in first:
        return 'adv'
    if re.search(r'\bhal\b', s):
        return 'hal'
    if has('sayi'):
        return 'num'
    if 'isim' in first:
        return 'prep+noun' if 'cer' in s else 'noun'
    if (has('harf-i cer') or has('harfi cer')) and not has('cerli'):
        return 'prep'
    if any(map(has, ('edat', 'harf', 'unlem', 'nida', 'baglac'))):
        return 'particle'
    if has('isim'):
        return 'noun'
    if has('fiil'):
        return 'verb'
    return None


def pieces(meaning):
    """Anlam metnini virgüllerden böler; ayraç içindeki virgüller bölmez."""
    out, cur, depth = [], '', 0
    for ch in (meaning or '').split('||')[0]:
        if ch in '([':
            depth += 1
        if ch in ')]':
            depth = max(0, depth - 1)
        if ch in ',;،' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    out.append(cur.strip())
    return [g for g in out if g]


_article = re.compile(r'^(?:the|a|an)\s+', re.I)
_subject = re.compile(r'^(?:he/it|she/it|it/he|he|it)\s+(.+)$', re.I)


def clean(gloss):
    """(ayraçları ve süsleri atılmış anlam, ayraç içindekiler)."""
    notes = re.findall(r'\(([^)]*)\)', gloss)
    g = re.sub(r'\s*[\(\[][^)\]]*[\)\]]', '', gloss).strip()
    g = g.strip(' .!?"“”‘’…').replace('…', '').replace('...', '').strip()
    return re.sub(r'\s+', ' ', g), notes


def plain_glosses(item):
    """Kaydın İngilizce anlamları: küçük harfli, articlesiz."""
    return [_article.sub('', clean(g)[0]).lower() for g in pieces(item[0])] if isinstance(item, list) else []


_SAME_IN_PAST = set('put cut set hit shut read let cost hurt spread split burst cast beat bet shed rid slit upset '
                    'thrust quit knit'.split())


def _base_verb(phrase):
    """'forgot', 'looks for', 'is buying' -> yalın biçimli fiil öbeği; çözülemezse None."""
    w = phrase.split(' ')
    if len(w) > 1:
        if w[0] in ('did', 'does', 'do') and w[1] == 'not':
            return None
        if w[0] in ('will', 'would', 'can', 'could', 'may', 'might', 'must', 'should'):
            return None
        verb = [x for x in lemmas(w[1]) if x[1] == 'v']
        if w[0] in ('has', 'had', 'have') and (any(k in ('pp', 'past') for _, _, k in verb) or w[1] == 'been'):
            return None
        if w[0] in ('is', 'was', 'are') and w[1].endswith('ing'):
            g = [b for b, _, k in verb if k == 'ing']
            if g and not WNPOS.get(w[1], {}).get('a', 0) > 2:
                return ' '.join([g[0]] + w[2:])
    found = [x for x in lemmas(w[0]) if x[1] == 'v']
    if not found:
        return None
    inflected = [x for x in found if x[2] != 'base']         # found -> find, saw -> see
    base = w[0] if w[0] in _SAME_IN_PAST else (inflected or found)[0][0]
    return ' '.join([base] + w[1:])


# Bu kelimelerle başlayan anlamlar çekimli/ekli kayıtlardandır (his ancestors, they went): madde olmaz
_NOT_HEADWORD = set('he she it they we you i his her their your my its our two those she/it he/it and so let o do did '
                    'was were is are has had will would both then that'.split())
_FUNCTION_TYPES = ('pron', 'particle', 'prep', 'dem', 'rel', 'int', 'num', 'prep+pron')
_ONLY_ATTACHED = re.compile(r'(his|her|their|my|your|our|its|two|both|the two|for|to|and|in|by|with|from|of|like|so|then'
                            r'|as for)\b')
# Edatıyla ayrı anlam kazanan fiiller: edatsız maddeye taşınmaz
_PHRASAL = set("""look for|look after|look into|look like|call for|call on|stand for|laugh at|long for|deal with|part with
take after|take to|go into|go with|go for|go to|come from|come to|come with|come in|come of|get to|get in|get from|get with
make for|make of|make with|run into|run for|break into|break with|set on|set to|see to|do with|do for|count on|put on|put in
put with|turn to|turn into|turn on|turn in|bring in|bring to|bring about|give in|give to|keep to|keep from|keep with|live on
pass for|pass on|care for|stand on|fall on|fall in|fall into|fall for|hold on|hold to|take on|take in|take for|take from
carry on|carry with|work on|work for|have to|have on|be in|be on|be with|be for|be of|be to|be at|be from|be about|become of
act on|act for|act with|act as|act like|strike at|strike on|get on|provide for|provide with|fill in|fill with|charge with
cover with|supply with|burden with|afflict with|join with|mix with|serve as|regard as|treat as|see as|know of|know about
hear of|hear from|hear about|learn of|learn about""".replace('\n', '|').split('|'))
_PREPOSITIONS = ('for', 'to', 'of', 'with', 'from', 'at', 'about', 'on', 'upon', 'in', 'against', 'over', 'by')


class Candidates:
    """types/keys: kayıt başına tür ve öbek; groups: öbek -> kayıtlar;
    table: (İngilizce, 'v'|'x') -> {öbek: [(anlam sırası, kayıt, etiket)]}; plural_of: çoğul yazılış -> tekil öbekler."""

    def __init__(self, words, english, present_forms, excluded=frozenset()):
        self.words, self.english, self.excluded = words, english, excluded
        self.types = [record_type((w.get('dilbilgiselOzellikler') or {}).get('tur')) for w in words]
        self.keys = [None] * len(words)
        self.groups = collections.defaultdict(list)
        self._gloss_cache = {}
        for i, w in enumerate(words):
            self.keys[i] = key = self._group_key(i, w, present_forms)
            if key:
                self.groups[key].append(i)
        self.groups = dict(self.groups)
        self.table = collections.defaultdict(lambda: collections.defaultdict(list))
        self.spelling = collections.defaultdict(collections.Counter)
        for i in range(len(words)):
            if self.keys[i] is None:
                continue
            for g, cls, position in self._headwords(i):
                self.spelling[g.lower()][g] += 1
                self.table[(g.lower(), cls)][self.keys[i]].append((position, i, None))
        self._add_verbs_with_prepositions()
        self.plural_of = self._plurals()
        self._add_singulars()
        self._add_synonyms()
        self.table = {k: dict(v) for k, v in self.table.items()}

    def glosses(self, i):
        r = self._gloss_cache.get(i)
        if r is None:
            r = self._gloss_cache[i] = plain_glosses(self.english[i])
        return r

    def _group_key(self, i, w, present_forms):
        h, t = canon(w['harekeliKelime']), self.types[i]
        if not h or i in self.excluded or ' ' in (w['harekeliKelime'] or '').strip() and t not in (
                'phrase', 'adv', 'particle', 'prep', 'idiom', 'expression'):
            return None
        conj = w.get('fiilCekimler') or {}
        past, present = canon(conj.get('maziForm') or ''), canon(conj.get('muzariForm') or '')
        if t == 'verb':
            if past and h in (past, present):
                return ('v', present or past)
            if present and strip_case(h) == strip_case(present):
                return ('v', present)
            return ('v', present_forms[h]) if h in present_forms else None
        if t in ('imperative', 'prohibitive', 'passive', 'prep+pron', 'expression', 'idiom', None):
            return None
        g = [x.lower() for x in pieces(self.english[i][0])] if isinstance(self.english[i], list) else []
        if g and all(_ONLY_ATTACHED.match(x) for x in g) and t in (
                'noun', 'phrase', 'masdar', 'participle', 'adj', 'proper'):
            return None                     # أَجْدَادُهُ (his ancestors), جَانِبَيْنِ (two sides), لِتَحْقِيقِ (to achieve)
        return ('n', noun_stem(w['harekeliKelime']))

    def _headwords(self, i):
        """Kaydın anlamlarından madde başı olabilecekler: (İngilizce, 'v'|'x', anlam sırası)."""
        item, t = self.english[i], self.types[i]
        if not isinstance(item, list):
            return
        for position, gloss in enumerate(pieces(item[0])):
            g, notes = clean(gloss)
            if not re.match(r"^[A-Za-z][A-Za-z' \-]*$", g):
                continue
            low = g.lower()
            if low.startswith('to ') and t == 'verb':
                v = low[3:].strip()
                if v and ('v' in WNPOS.get(v.split()[0], {}) or v.split()[0] == 'be'):
                    yield v, 'v', position
                continue
            if t == 'verb':
                m = _subject.match(low)
                v = _base_verb(m.group(1)) if m else None
                if v:
                    yield v, 'v', position
                continue
            g = _article.sub('', g)
            if g.lower().split()[0] in _NOT_HEADWORD and t not in _FUNCTION_TYPES:
                continue
            if any(n in ('pl.', 'dual', 'f.pl.', 'm.pl.') for n in notes):
                continue
            yield g, 'x', position

    def _add_verbs_with_prepositions(self):
        """'wait for' anlamlı kayıt 'wait' için de adaydır; edatla anlamı değişenler hariç."""
        for low, cls in list(self.table):
            w = low.split()
            if cls != 'v' or len(w) != 2 or w[1] not in _PREPOSITIONS or low in _PHRASAL:
                continue
            for key, found in self.table[(low, cls)].items():
                if key not in self.table[(w[0], cls)]:
                    self.table[(w[0], cls)][key] = [(p + 1, i, PREPOSITION) for p, i, _ in found]

    def _gloss_words(self, i, cache={}):
        r = cache.get(i)
        if r is None:
            r = set()
            for g in self.glosses(i):
                for w in re.findall('[a-z]{3,}', g):
                    if w not in ('the', 'and', 'for', 'with', 'from'):
                        r.add(w)
                        r |= {b for b, _, _ in lemmas(w)}
            cache[i] = r
        return r

    def _plurals(self):
        """Kayıtlardaki cogulForm'dan: çoğul yazılış -> tekil öbekler. Çoğulun kendi kaydı da varsa
        anlamları uyuşmalı (yazılışı aynı olan başka kelime olmasın)."""
        out = collections.defaultdict(set)
        for i, w in enumerate(self.words):
            if not self.keys[i] or self.keys[i][0] != 'n':
                continue
            for p in re.split('[،,/]| و', (w.get('dilbilgiselOzellikler') or {}).get('cogulForm') or ''):
                p = p.strip()
                if not p or ' ' in p:
                    continue
                stem = noun_stem(p)
                if stem == self.keys[i][1] or len(bare(stem)) < 3:
                    continue
                own = self.groups.get(('n', stem))
                if own and not any(self._gloss_words(i) & self._gloss_words(j) for j in own):
                    continue
                out[stem].add(self.keys[i])
        return dict(out)

    def _add_singulars(self):
        """أَجْدَادٌ (ancestors) -> tekili جَدٌّ, 'ancestor' için aday; tekilin kendi anlamında da geçmeli."""
        for low, cls in list(self.table):
            if cls != 'x' or ' ' in low or not low.endswith('s') and low not in FORMS or 'n' in WNPOS.get(low, {}):
                continue
            for base, pos, kind in lemmas(low):
                if pos != 'n' or kind != 'pl':
                    continue
                for key, found in list(self.table[(low, cls)].items()):
                    singulars = self.plural_of.get(key[1], set())
                    if any(s in self.table.get((base, cls), {}) for s in singulars):
                        continue
                    for s in singulars:
                        r = [i for i in self.groups[s] if self.types[i] in ('noun', 'masdar', 'participle', 'adj')
                             and base in self._gloss_words(i)]
                        if r:
                            self.table[(base, cls)][s] = [(min(x[0] for x in found) + 1, i, SINGULAR) for i in r]

    def _add_synonyms(self):
        for (low, pos), others in SYNONYMS.items():
            cls = 'v' if pos == 'v' else 'x'
            if not re.match('^[a-z]+$', low):
                continue
            for y in others:
                for key, found in self.table.get((y, cls), {}).items():
                    r = [x for x in found if x[2] not in (PREPOSITION, SYNONYM)]
                    if r and key not in self.table.get((low, cls), {}):
                        self.table[(low, cls)][key] = [(p + 2, i, SYNONYM) for p, i, _ in r]

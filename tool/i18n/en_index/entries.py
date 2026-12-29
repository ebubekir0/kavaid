"""Adaylardan sözlük maddesi: hangi karşılıklar, hangi tür altında, hangi sırayla.

Sıra, uygulamanın kendi cümlelerinde birlikte kullanılma sıklığına göredir. Gösterilen yazılış ya
kaydın kendisi ya da aynı kelimenin verinin başka yerinde geçen yalın (merfu, tenvinli) hâlidir.
"""
import collections
import math
import re

from arabic import AR_TOKEN, bare, canon, no_article, shadda_first, skeleton, strip_case
from candidates import PREPOSITION, SYNONYM
from english import PERSON, WNPOS, is_plural

MAX_PER_TYPE = 6
ADVERBIAL = ('adv', 'hal', 'prep+noun', 'particle')
# İşlev kelimeleri: karşılıkları yalnız elle seçilir (overrides.txt); ordaki dışında madde yapılmaz
FUNCTION_WORDS = set("""a an the i you he she it we they me him her us them my your his its our their mine yours hers
ours theirs myself yourself himself herself itself ourselves yourselves themselves this that these those who whom whose
which what where when why how and or but nor so if unless although though because since while whereas until till than as
whether in on at by for with without from to into onto of off about above below under over between among amongst through
throughout during before after against towards toward beside besides behind beneath underneath near inside outside within
across along around round up down out upon via despite except like unlike per beyond opposite not no yes some any every
each all both either neither another other such much many more most few little less least several enough own same be is am
are was were been being have has had do does did will would shall should can could may might must ought someone somebody
something anyone anybody anything everyone everybody everything nobody nothing none nowhere somewhere anywhere everywhere
here there now then again too also very just only even still already yet ever never always else""".split())
_PREPOSITION_START = set('in on at by for with without from to into of under over between among during before after '
                         'against through beyond within like as'.split())
# WordNet'te olmayan birleşik sıfatlar: well-loved, long-haired, bejeweled
_ADJECTIVE_ENDING = re.compile('(?:[^e]ed|able|ible|ful|less|ous|ish|like|worthy|proof|looking|minded|free|known|made|'
                               'born|sized|shaped)$')
# Karşılığın müennes kalması doğru olanlar
_FEMALE = re.compile('^(?:female|pregnant|menstruating|nursing|nurse|wife|woman|lady|queen|mother|daughter|sister|aunt|'
                     'girl|widow|bride|nun|maid|midwife|witch|whore|prostitute|niece|nanny|singer|dancer|'
                     '.*(?:ess|woman|wife|girl|mother|daughter|maid))$')


def _letters(key):
    """Aynı kelimenin yazım/hareke çeşitleri aynı harflere iner: حُبّ/حَبّ, قاضٍ/القاضي, أخ/أخو."""
    r = skeleton(key)
    if r in ('اخو', 'ابو', 'اخا', 'ابا', 'اخي', 'ابي'):
        r = r[:2]
    return r[:-1] if len(r) > 3 and r[-1] == 'ي' and not key.endswith('يّ') else r


def _not_verb(word):
    return {p: c for p, c in WNPOS.get(word, {}).items() if p != 'v'}


class Entries:
    def __init__(self, cands, evidence, present_forms):
        self.c, self.e, self.present_forms = cands, evidence, present_forms
        self.words, self.types = cands.words, cands.types
        self._by_letters = collections.defaultdict(list)
        for key in cands.groups:
            if key[0] == 'n':
                self._by_letters[skeleton(key[1])].append(key)
        self.attested = self._nominatives()
        plurals = ((w.get('dilbilgiselOzellikler') or {}).get('cogulForm') or '' for w in self.words)
        self._nominative_plurals = {canon(x)[:-3]: x for x in plurals if x.endswith('ُونَ')}

    # ---------------------------------------------------------------- gösterilen yazılış

    def _nominatives(self):
        """Verideki tenvinli yazılışlar: yalın yazılış -> {merfu yazılış: sayı}. 'ى' ve '~' önekli anahtarlar:
        maksur isimler ve yalnız esreli geçenler."""
        out = collections.defaultdict(collections.Counter)
        for w in self.words:
            texts = [w['harekeliKelime'] or ''] + [
                o.get('arapcaCümle') or '' for o in w.get('ornekCumleler') or [] if isinstance(o, dict)]
            for text in texts:
                for x in AR_TOKEN.findall(shadda_first(text)):
                    c = canon(x)
                    if c.endswith('ٌ'):
                        out[c[:-1]][x] += 4
                    elif re.search('(?:ِي|ئ)(?:ًا|اً)$', x):
                        continue                    # قَاسِيًا -> قَاسٍ, مُضِيئًا -> مُضِيءٌ: son hareke değiştirmek yetmez
                    elif re.search('(?:ًى|ىً)$', x):
                        out['ى' + c[:-2]][re.sub('َ?(?:ًى|ىً)$', 'ًى', x)] += 1
                    elif c.endswith(('ًا', 'اً')):
                        out[c[:-2]][re.sub('(?:ًا|اً)$', 'ٌ', x)] += 1
                    elif c.endswith('ً'):
                        out[c[:-1]][re.sub('ً', 'ٌ', x)] += 1
                    elif c.endswith('ٍ'):
                        out['~' + c[:-1]][re.sub('ٍ', 'ٌ', x)] += 1
        return out

    @staticmethod
    def _top(counter):
        return max(counter.items(), key=lambda x: (x[1], x[0]))[0]

    @staticmethod
    def _nominative_ending(h):
        """خُبْزًا -> خُبْزٌ, سَنَةٍ -> سَنَةٌ, الْكَذِبَ -> الْكَذِبُ (yalnız son hareke)."""
        h = re.sub('يْ?ئ(?:ًا|اً)$', 'يءٌ', h)
        x = re.sub('(?:ًا|اً)$', 'ٌ', h)
        if x != h:
            return x
        article = re.match('^ا[َ]?ل', h)
        if re.search('ةُ$', h) and not article:
            return h[:-1] + 'ٌ'
        if re.search('[ًٍ]$', h):
            return h[:-1] + 'ٌ'
        if article and re.search('[َِ]$', h) and not re.search('(ينَ|ونَ|انِ|يْنِ)$', h):
            return h[:-1] + 'ُ'
        return h

    def _is_defective(self, i):
        """Kökünün son harfi illetli mi (قَاضٍ, صَافٍ: tenvinli esre bu isimlerde yalın hâldir)."""
        return (self.words[i].get('koku') or '').strip()[-1:] in ('ي', 'و', 'ى', 'ا')

    def display(self, key, i, pos=None):
        """Maddede gösterilecek yazılış: fiilde muzari, isimde yalın merfu hâl."""
        if key[0] == 'v':
            return (self.words[i].get('fiilCekimler') or {}).get('muzariForm') or self.words[i]['harekeliKelime']
        h = self.words[i]['harekeliKelime'].strip()
        shown = self._noun_display(key, i, pos, shadda_first(h))
        return h if canon(shown) == canon(h) else shown

    def _noun_display(self, key, i, pos, h):
        if pos == 'a' and key[1].endswith('ة'):         # حَارَّةٌ kaydı: müzekkeri veride geçiyorsa o gösterilir
            w = self.attested.get(canon(strip_case(key[1][:-1])))
            if w and sum(w.values()) >= 3:
                return self._top(w)
        defective = self._is_defective(i)
        if ' ' in h or pos == 'r' or self.types[i] in ADVERBIAL + ('idiom', 'expression'):
            return h
        if defective:                                   # صَافِيًا -> صَافٍ
            h = re.sub('ِي(?:ًا|اً|ٌ)$', 'ٍ', h)
        c = canon(h)
        if c.endswith(('ٌ', 'ًى')) or c.endswith('ٍ') and not c.endswith('ةٍ') and defective:
            return h
        if key[1].endswith('ى'):
            w = self.attested.get('ى' + key[1][:-1])
            return self._top(w) if w and no_article(c)[1] else h
        w = self.attested.get(key[1])
        if not w and not (defective and not key[1].endswith('ة')):
            w = self.attested.get('~' + key[1])
        if w and not re.search('[^ّ]ِي[ٌُ]?$', self._top(w)):
            return self._top(w)
        if re.search('ِي[ُْ]?$', h):                    # الْقَاسِي -> verideki قَاسٍ
            w = self.attested.get('~' + key[1][:-1])
            return self._top(w).replace('ٌ', 'ٍ') if w else re.sub('[ُْ]$', '', h)
        if pos == 'a' and re.search('ِيّ[ُِ]$', h) and no_article(c)[1]:       # nisbe sıfatı: الْجُنُوبِيُّ -> جُنُوبِيٌّ
            x = re.sub('^ِا', 'اِ', re.sub('^اَ?لْ?', '', h))
            return re.sub('[ُِ]$', 'ٌ', x[0] + re.sub('^ّ', '', x[1:]))
        return self._nominative_ending(h)

    def _is_doubtful(self, key, i):
        """Yalnız الـ'lı ve eğik hâlde (الدَّنَسِ) duran, yalın hâli verinin hiçbir yerinde geçmeyen, kendi
        örnekleri dışında da hemen hiç kullanılmayan kayıt."""
        h = shadda_first(self.words[i]['harekeliKelime'].strip())
        return (key[0] == 'n' and ' ' not in h and self._nominative_ending(h) != h and no_article(canon(h))[1]
                and self.e.ar[key] < 7
                and not self.attested.get(key[1]) and not self.attested.get('~' + key[1]))

    # ---------------------------------------------------------------- hangi kayıt, hangi tür

    def record_order(self, key, found):
        """Karşılığın kartı: yalın, belirsiz, merfu başlıklı ve anlamında bu kelime geçen kayıt önce."""
        def rank(position, i):
            c = canon(self.words[i]['harekeliKelime'].strip())
            if key[0] == 'v':
                conj = self.words[i].get('fiilCekimler') or {}
                past = canon(conj.get('maziForm') or '')
                form = 0 if c == past else 1 if c == canon(conj.get('muzariForm') or '') else 2
                return (0 if past in self.present_forms else 1, form, position, i)
            article = no_article(c)[1]
            plain = c.endswith(('ُ', 'ى', 'ي', 'ا'))
            if c.endswith(('ٌ', 'ًى')) or c.endswith('ٍ') and not c.endswith('ةٍ') and self._is_defective(i):
                group = 0
            elif not article and plain and not c.endswith('ًا'):
                group = 1
            else:
                group = 2 if article and plain else 4 if article else 3
            return (group, position, i)

        r = sorted(found, key=lambda x: rank(x[0], x[1]))
        if key[0] == 'n' and rank(*r[0][:2])[0] >= 2:   # yalın hâli başka kayıtta: aynı öbekten, ortak anlamlı olan
            meanings = set(self.c.glosses(r[0][1]))
            others = sorted((rank(0, i), i) for i in self.c.groups[key] if self.types[i] not in ADVERBIAL
                            and rank(0, i)[0] <= 1 and meanings & set(self.c.glosses(i)))
            if others:
                r.insert(0, (r[0][0], others[0][1], None))
        return [i for _, i, _ in r]

    def part_of_speech(self, low, found):
        """İngilizce kelimenin bu karşılıktaki türü: n, a, r."""
        wn = _not_verb(low)
        if not set(wn) & {'n', 'a'} and is_plural(low):     # needs: WordNet'te yalnız zarf
            wn = {'n': 1}
        ty = collections.Counter(self.types[i] for _, i, _ in found).most_common(1)[0][0]
        adverbial = ty in ('adv', 'hal', 'prep+noun')
        if not wn:
            if ' ' in low:
                if low.split()[0] in _PREPOSITION_START:
                    return 'r'
            elif low.endswith('ly') and (adverbial or ty in ('masdar', 'noun')):
                return 'r'
            if ty in ('adj', 'elative') or ' ' not in low and (
                    ty == 'participle' or ty == 'noun' and _ADJECTIVE_ENDING.search(low)):
                return 'a'
            return 'r' if adverbial else 'n'
        if ty in ('noun', 'masdar', 'phrase', 'proper') and set(wn) & {'n', 'a'}:
            wn = {p: c for p, c in wn.items() if p != 'r'}
        if low.endswith('ing') and ty in ('masdar', 'participle'):
            return 'n' if ty == 'masdar' else 'a'       # playing: لَعِبٌ isim, لَاعِبٌ sıfat
        if len(wn) == 1:
            return next(iter(wn))
        if adverbial or ty == 'particle':
            return next(p for p in 'ran' if p in wn)
        votes = collections.Counter()                   # kaydın öteki anlamları hangi türden?
        for _, i, _ in found:
            for g in self.c.glosses(i):
                if g == low or not g:
                    continue
                x = set(_not_verb(g))
                if len(x) == 1:
                    votes[next(iter(x))] += 1
                elif not x and g.split()[0] in ('very', 'most', 'more'):
                    votes['a'] += 1
        if votes['a'] != votes['n']:
            p = 'a' if votes['a'] > votes['n'] else 'n'
            if p in wn and not (ty == 'masdar' and p == 'a' and 'n' in wn):
                return p
        if ty in ('adj', 'elative', 'participle'):
            return next(p for p in 'anr' if p in wn)
        if ty == 'masdar':
            return next(p for p in 'nar' if p in wn)
        if ty in ('noun', 'phrase') and 'n' in wn and wn.get('a', 0) <= 5 * wn['n']:
            return 'n'
        return max(wn, key=lambda p: wn[p])

    # ---------------------------------------------------------------- puan ve birleştirme

    def score(self, low, key, position):
        """Birlikte geçtiği cümle sayısı x (Arapça kelime geçince İngilizcenin de geçme oranı)."""
        both, own, total = self.e.both[(low, key)], self.e.own[(low, key)], self.e.ar[key]
        return (math.log2(1 + (both - own) * both / max(1, total)) + 0.35 * math.log2(1 + own)
                + {0: 1.2, 1: 0.7, 2: 0.35}.get(position, 0) + 0.12 * math.log2(1 + total))

    def _share(self, low, key):
        return self.e.both[(low, key)] / max(1, self.e.ar[key])

    def _plain_form(self, key):
        """حَدِيثَةٌ -> حَدِيثٌ, خَضْرَاءُ -> أَخْضَرُ, مَاهِرُونَ -> مَاهِرٌ: aynı anlamı paylaşan kaydın öbeği."""
        stem, letters = key[1], bare(key[1])
        exact, loose = [], []
        if stem.endswith('ة'):
            x = canon(strip_case(stem[:-1]))
            exact += [x, re.sub('[ِ]?ي$', '', x), re.sub('ئ$', 'ء', x)]     # مَلِيئَةٌ -> مَلِيءٌ
        m = re.match('^(.)(.)(.)اء$', letters)
        if m:
            loose.append('ا' + ''.join(m.groups()))
        for ending, long in (('ون', 'و'), ('ين', 'ي'), ('ات', 'ا')):
            if stem.endswith(long + ending[1]) and len(letters) > 4:
                x = strip_case(stem[:-2])
                exact += [x + 'ة', x] if ending == 'ات' else [x]
        groups = self.c.groups
        meanings = {g for i in groups[key] for g in self.c.glosses(i)}
        words = {w for g in meanings for w in g.split() if len(w) > 3}

        def shares(q, by_word):
            return any(self.types[i] not in ADVERBIAL and (
                set(self.c.glosses(i)) & meanings
                or by_word and {w for g in self.c.glosses(i) for w in g.split()} & words) for i in groups[q])

        for x in exact:
            if ('n', x) in groups and ('n', x) != key and shares(('n', x), not stem.endswith('ة')):
                return ('n', x)
        for x in loose:
            for q in self._by_letters.get(x, ()):
                if shares(q, False):
                    return q
        return None

    def _has_prefix(self, key):
        """وَالْإِضْرَابُ, بِابْتِسَامَةٍ: önündeki و/ف/ب/ل/ك olmadan da sözlükte olan isim."""
        m = re.match('^(?:[وف]َ?(?=ال)|[وف]َ|[بل]ِ|كَ)(.+)$', key[1])
        if not m:
            return False
        x, article = no_article(m.group(1))
        same = self._by_letters.get(skeleton(x), ())
        if article:
            return bool(same)
        meanings = {g for i in self.c.groups[key] for g in self.c.glosses(i)}
        return any(set(self.c.glosses(i)) & meanings for q in same for i in self.c.groups[q])

    def _confirmed(self, low, pos, key, tag):
        """Kelimenin kendi anlamı olmayan adayı örnek cümleler doğruluyor mu?"""
        if tag not in (PREPOSITION, SYNONYM):
            return True
        n = self.e.both[(low, key)] - self.e.own[(low, key)]
        if tag == PREPOSITION:
            return n >= 2 and self._share(low, key) >= 0.3
        wn = WNPOS.get(low, {})
        if len(wn) > 1 and wn.get(pos, 0) < 0.5 * sum(wn.values()):
            return False                                # 'book' fiili, 'hold' eş kümesinden dolmasın
        return n >= 3 and self._share(low, key) >= 0.12

    def _merge_forms(self, low, pos, groups):
        """Müennes, çoğul ve ön ekli kayıtlar kelimenin yalın kaydında birleşir."""
        merged = collections.defaultdict(list)          # öbek -> içinde birleşen öbekler
        only_plural = lambda i, key: re.search('(ِينَ|ُونَ)$', self.words[i]['harekeliKelime'].strip()) and (
            key[1][:1] == 'م' or skeleton(key[1])[:-2] in self._by_letters)
        if pos in 'na':
            for key in list(groups):
                if len(groups) > 1 and self._has_prefix(key):
                    del groups[key]
                    continue
                if pos == 'n' and not re.search('(و|ي|ا)[نت]$', key[1]) or pos == 'a' and _FEMALE.match(low):
                    continue
                plain = self._plain_form(key)
                if plain:
                    score, found = groups.pop(key)
                    merged[plain].append(key)
                    if plain in groups:
                        groups[plain] = (max(score, groups[plain][0]) + 0.3, groups[plain][1])
                    else:
                        r = [(0, i, None) for i in self.c.groups[plain] if self.types[i] not in ADVERBIAL]
                        groups[plain] = (score + 0.3, r or found)
        for key in list(groups):                        # صِغَارٌ: صَغِيرٌ zaten varsa
            if len(groups) > 1 and any(q in groups and q != key for q in self.c.plural_of.get(key[1], ())):
                del groups[key]
        if pos in 'na':
            if pos == 'n' and low in PERSON and not _FEMALE.match(low):
                for key in list(groups):                # teacher: مُعَلِّمٌ varken مُعَلِّمَةٌ ayrıca yazılmaz
                    male = ('n', canon(strip_case(key[1][:-1])))
                    if key[1].endswith('ة') and male in groups and (
                            re.search('^مُ|^.َ.َّا.$|^.ا.ِ.$|يّ$', male[1])
                            or re.search(r'\b(?:female|woman|lady|girl)\b', ' '.join(
                                g for i in self.c.groups[key] for g in self.c.glosses(i)))):
                        groups[male] = (max(groups[male][0], groups.pop(key)[0]), groups[male][1])
                        merged[male].append(key)
            for key in list(groups):                    # مُخْلِصِينَ tek başına karşılık olmaz
                if len(groups) > 1 and all(only_plural(i, key) for _, i, _ in groups[key][1]):
                    del groups[key]
        if pos == 'n':                                  # isim karşılığı varken sıfat kayıtları geride
            adjectival = {key for key in groups if all(
                self.types[i] in ('adj', 'participle', 'elative') for _, i, _ in groups[key][1])}
            if any(key not in adjectival and groups[key][0] >= 2 for key in groups):
                for key in adjectival:
                    score, found = groups[key]
                    groups[key] = (score - (2.5 if key[1].endswith(('يّ', 'يَّة')) else 1.2), found)
        return merged

    def _one_per_word(self, ranked):
        """Aynı harflerle yazılan (yanlış harekeli kopya, الـ'lı/الـ'sız) kayıtlardan biri kalır."""
        seen, out = {}, []
        indefinite = lambda i: not no_article(canon(self.words[i]['harekeliKelime']))[1]
        for score, key, i in ranked:
            letters = _letters(key[1])
            if letters not in seen:
                seen[letters] = len(out)
                out.append((score, key, i))
                continue
            n = seen[letters]
            a, b = out[n][1][1], key[1]
            if (a == b or a == b + 'ي' or b == a + 'ي') and indefinite(i) and not indefinite(out[n][2]):
                out[n] = (out[n][0], key, i)            # الْقَاضِي yerine قَاضٍ
        return out

    def _cut(self, low, ranked, groups, merged):
        """Zayıf karşılıklar atılır; az kalırsa ilk anlamı bu olan yaygın kelimelerle üçe tamamlanır."""
        best = ranked[0][0]
        limit = max(2.4, 0.36 * best) if best >= 4.5 else max(1.8, 0.45 * best) if best >= 3 else min(1.5, best)
        position = lambda x: min(r[0] for r in groups[x[1]][1]) if x[1] in groups else 0
        kept = [x for x in ranked if x is ranked[0] or x[0] >= limit and not (
            position(x) >= 2 and self._share(low, x[1]) < 0.06)]
        if len(kept) < 3:
            kept += [x for x in ranked if x not in kept and x[0] >= 1.6 and position(x) <= 1
                     and sum(self.e.ar[k] for k in [x[1], *merged.get(x[1], ())]) >= 5][:3 - len(kept)]
        return kept

    def _in_plural(self, items):
        """criminals: مُجْرِمٌ kaydı, kaydın kendi çoğul bilgisiyle (مُجْرِمُونَ) gösterilir; çoğulu bilinmeyen
        tekil karşılıklar, çoğul olanı varken düşer."""
        out, shown, singular = [], set(), []
        for text, i, score, key in items:
            plural = (self.words[i].get('dilbilgiselOzellikler') or {}).get('cogulForm') or ''
            if text.endswith('ِينَ'):                    # مُسْلِمِينَ kaydı: tekil kaydın çoğul bilgisindeki مُسْلِمُونَ
                text = self._nominative_plurals.get(canon(text)[:-3], text)
            text = re.sub('َاتٍ$', 'َاتٌ', text)
            if key[0] == 'n' and not self._is_plural_record(key, i):
                plural = re.split('[,،/]', plural)[0].strip()
                if not plural:
                    singular.append((text, i, score, key))
                    continue
                text = plural
            if canon(text) not in shown:
                shown.add(canon(text))
                out.append((text, i, score, key))
        return out or singular

    def _is_plural_record(self, key, i):
        return key[1] in self.c.plural_of or bool(re.search('(?:ُون|ِين|َات)$', key[1])) or any(
            is_plural(g) for g in self.c.glosses(i)[:2])

    @staticmethod
    def _keep_in_one_type(low, result):
        """main: رَئِيسِيٌّ hem isim hem sıfat altında durmaz; kelimenin yaygın türünde kalır."""
        if 'n' in result and 'a' in result:
            wn = WNPOS.get(low, {})
            minor = 'n' if wn.get('a', 0) >= wn.get('n', 0) else 'a'
            major = {canon(x[0]) for x in result['a' if minor == 'n' else 'n']}
            result[minor] = [x for x in result[minor] if canon(x[0]) not in major]
            if not result[minor]:
                del result[minor]

    def build(self, low):
        """[(tür, [(yazılış, kayıt, puan, öbek)])]; karşılık yoksa boş."""
        by_pos = collections.defaultdict(dict)
        for cls in 'vx':
            for key, found in (self.c.table.get((low, cls)) or {}).items():
                pos = 'v' if cls == 'v' else self.part_of_speech(low, found)
                if pos in 'na':
                    found = [r for r in found if self.types[r[1]] not in ADVERBIAL]
                if found and self._confirmed(low, pos, key, found[0][2]):
                    by_pos[pos][key] = (self.score(low, key, min(r[0] for r in found)), found)
        result = {}
        for pos, groups in by_pos.items():
            merged = self._merge_forms(low, pos, groups)
            ranked = sorted(((score, key, self.record_order(key, found)[0]) for key, (score, found) in groups.items()),
                            key=lambda x: (-x[0], x[2]))
            shown, out = set(), []
            for score, key, i in self._cut(low, self._one_per_word(ranked), groups, merged):
                text = self.display(key, i, pos)
                if canon(text) not in shown:            # صَادِقٌ iki kez (müzekker ve müennes kayıt)
                    shown.add(canon(text))
                    out.append((text, i, score, key))
            out = [x for x in out if not self._is_doubtful(x[3], x[1])] or out
            result[pos] = (self._in_plural(out) if pos == 'n' and is_plural(low) else out)[:MAX_PER_TYPE]
        self._keep_in_one_type(low, result)
        if low.endswith('ing') and 'n' in result and 'a' in result and 'a' not in WNPOS.get(low, {}):
            del result['a']                             # meeting: مُلْتَقٍ ayrı bir sıfat maddesi değil
        top = max((r[0][2] for r in result.values()), default=0)
        for pos in list(result):                        # başka türde güçlü karşılık varken zayıf tür kümesi
            s = result[pos][0][2]
            if len(result) > 1 and (s < 1.75 and top >= 6 or s < 1.2 and top >= 2):
                del result[pos]
        wn = WNPOS.get(low, {})
        return sorted(result.items(), key=lambda kv: -math.log2(1 + wn.get(kv[0], 0)) - kv[1][0][2] / 2)

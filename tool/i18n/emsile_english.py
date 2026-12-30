"""Çekim (emsile) bölümünün İngilizce fiil anlamları: hepsi mastar biçiminde ("to open").

Sözlükteki İngilizce anlam kaydın çekimine uyar: يَفْتَحُ "he opens", أَجْلَسْتُ "I seated". Çekim
tablosunda ise fiilin kendisi anlatılır. Burada yalnız İngilizcenin biçimi değişir; anlam
sözlükteki anlamdır. Kuralla çözülmeyenler emsile_english.txt'te elle yazılıdır.
"""
import collections
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'en_index'))
from english import FORMS, IRREGULAR_BASES, REGULAR_PAST_TOO, regular_bases  # noqa: E402

HAND_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'emsile_english.txt')

_note = re.compile(r'\((?:m|f|pl|sg|dual|masc|fem|masculine|feminine|plural|singular|two|both)\b[^)]*\)\s*')
_lead = re.compile(r'^(?:and|so|then|that)\s+')
_subject = re.compile(r'^(?:s?he/s?he/it|he/it|she/it|it/he|it/she|she/he|he/she|the two of them|they both|both of them'
                      r'|he|she|it|they|you|we|i)\s+(?:both\s+|all\s+)?')
_modal = re.compile(r'^(?:may|might|will|would|can|could|should|must|shall)\s+')
_reflexive = re.compile(r'\b(?:himself/herself|herself/himself|himself|herself|themselves|yourself|yourselves|myself'
                        r'|ourselves)\b')
_possessive = re.compile(r'\b(?:his/her|her/his|his|her|their|your|my|our)\b(?=\s+\w)')


# Sözlükte "to …" biçiminde hiç geçmeyen, çekimlisi geçen fiiller
_MORE_VERBS = """abate abdicate affix amplify amputate bark barbecue beggar beseech blackmail blaspheme boycott breastfeed
burnish camouflage chance chime chisel cluck confess conform contest converge coo crackle curl curry deafen dehydrate demonize
destabilize devalue disgorge displease disrupt economize elegize elongate emancipate embroil enrapture enthrall exhale
exhort extort fake fantasize fart fast flatten flock forest foretell fret fry function garnish grill hammer hoist humor
interrupt imbue impact impel infuriate ink ladle major meditate merit mind nationalize need nickname orbit outperform outthrow
overrun pain parallel paralyze paste pasture peer perspire pickle pillow pin plague populate preach prescribe prod project
proliferate prosecute pulse quadruple quarantine quench ram ready recollect reiterate rein reopen reproduce resent reverse rid rock
sabotage salt saturate saw sculpt sear seat shrivel sieve sizzle ski slack slight slumber smack smooth sneeze soak spice
steep steer stock stump summer sweeten tally telephone tense thrill toil top tyrannize uncover uphold vilify whine""".split()


# english.py'nin düzensiz fiil listesinde olmayanlar
_MORE_FORMS = {'beseeched': 'beseech', 'breastfed': 'breastfeed', 'foretold': 'foretell', 'outthrew': 'outthrow',
               'overran': 'overrun', 'smoothes': 'smooth'}
_NOT_VERBS = set('a an the his her its their one oneself someone something and or of for in on at by with from'.split())


class Unresolved(ValueError):
    pass


def split_glosses(text):
    """Virgülle ayrılmış anlamlar; ayraç içindeki virgül bölmez."""
    out, cur, depth = [], '', 0
    for ch in (text or '').split('||')[0]:
        depth += (ch in '([') - (ch in ')]')
        if ch in ',،' and depth <= 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    out.append(cur.strip())
    return [p for p in out if p]


class Infinitives:
    def __init__(self, english_pack):
        """Fiil listesi sözlüğün kendi "to …" anlamlarından çıkar."""
        self.verbs = collections.Counter()
        for item in english_pack:
            for g in split_glosses(item[0]) if isinstance(item, list) else ():
                m = re.match(r'to ([a-z-]+)', g.lower())
                if m and m.group(1) not in _NOT_VERBS:
                    self.verbs[m.group(1)] += 1
        for w in ['be', 'not'] + _MORE_VERBS:
            self.verbs[w] += 1
        self.log = collections.Counter()

    def _inflected(self, w, kinds):
        if w in _MORE_FORMS and 'ing' not in kinds:
            return _MORE_FORMS[w]
        found = [b for b, pos, k in sorted(FORMS.get(w, ())) if pos == 'v' and k in kinds]
        if found:
            return found[0]
        best = [b for b, pos, k in regular_bases(w) if pos == 'v' and k in kinds and b in self.verbs
                and not (k == 'past' and b in IRREGULAR_BASES and b not in REGULAR_PAST_TOO)]
        return max(best, key=lambda b: self.verbs[b], default=None)

    def base(self, w, tense):
        """tense: 'past', '3s' (he opens), 'base' (they open, open!)."""
        w = w.lower()
        order = {'past': [('past', 'pp')], '3s': [('3s', 'prs')], 'base': []}[tense]
        for kinds in order:
            b = self._inflected(w, kinds)
            if b:
                return b
        if w in ('am', 'is', 'are', 'was', 'were'):
            return 'be'
        if w in self.verbs:
            return w
        for kinds in (('past', 'pp'), ('3s', 'prs')):
            b = self._inflected(w, kinds)
            if b:
                return b
        raise Unresolved(w)

    def convert(self, gloss, tense):
        """Tek anlam -> "to …"; çözülemezse Unresolved."""
        g = re.sub(r'\s+', ' ', _note.sub('', gloss.replace('…', '').strip().rstrip('!.'))).strip()
        g = _lead.sub('', g[:1].lower() + g[1:])
        g = re.sub(r'^for (?:him|her|it|them) to ', 'to ', g)
        if g.startswith('to '):
            return g
        m = _subject.match(g)
        if m:
            subject, g = m.group(0).strip(), g[m.end():]
            if tense == 'present':
                tense = 'base' if subject.split()[0] in ('they', 'you', 'we', 'i', 'the', 'both') else '3s'
        elif tense == 'present':
            tense = '3s'
        g, modal = _modal.subn('', g)
        words = g.split(' ')
        if modal:
            verb, rest = self.base(words[0], 'base'), words[1:]
        else:
            verb, rest = self._verb(words, tense)
        self.log[(words[0], verb, tense)] += 1
        return self._tail(' '.join(['to', verb] + self._coordinated(rest, tense)))

    def _verb(self, words, tense):
        w, nxt = words[0], words[1] if len(words) > 1 else ''
        if w in ('is', 'was', 'are', 'were', 'am') and nxt.endswith('ing'):
            b = self._inflected(nxt, ('ing',))              # he is swimming -> to swim
            if b:
                return b, words[2:]
        if w in ('has', 'had', 'have') and nxt and nxt not in self.verbs:
            b = self._inflected(nxt, ('pp', 'past'))        # he has arrived -> to arrive
            if b:
                return b, words[2:]
        if w in ('did', 'does', 'do') and nxt == 'not':
            return 'not', words[2:]
        if w.endswith('ly') and nxt and w not in self.verbs:    # he boldly attempts -> to boldly attempt
            b, rest = self._verb(words[1:], tense)
            return f'{w} {b}', rest
        return self.base(w, tense), words[1:]

    def _coordinated(self, rest, tense):
        """he takes and gives -> to take and give."""
        out = list(rest)
        for i in range(1, len(out)):
            if out[i - 1] in ('and', 'or'):
                b = self._inflected(out[i], ('past',) if tense == 'past' else ('3s', 'prs'))
                if b and out[i] != b:
                    self.log[('… and/or ' + out[i], b, ' '.join(rest))] += 1
                    out[i] = b
        return out

    @staticmethod
    def _tail(g):
        """Cümlenin kişisi gider: his hand -> one's hand, he broke it -> to break, befell him -> befall someone."""
        g = _possessive.sub("one's", _reflexive.sub('oneself', g))
        g = re.sub(r' (?:it|them)$', '', g)
        return re.sub(r'\bit\b', 'something', re.sub(r'\b(?:him|her|them|you|me|us)\b', 'someone', g))


def hand_written(path=HAND_FILE):
    """{fiil id: (mazi, [anlam])}"""
    out = {}
    for line in open(path, encoding='utf-8'):
        line = line.split('#')[0].strip()
        if line:
            head, _, meanings = line.partition(':')
            vid, mazi = head.split()
            assert int(vid) not in out, f'iki kez yazılmış: {line}'
            out[int(vid)] = (mazi, split_glosses(meanings))
    return out

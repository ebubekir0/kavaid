"""İngilizce taraf: WordNet kelime türleri, çekimli biçimden yalın biçime dönüş, okunuş (IPA)."""
import collections
import os
import re

WN_FILES = {'noun': 'n', 'verb': 'v', 'adj': 'a', 'adv': 'r'}

# --- Düzensiz fiiller: yalın | geçmiş | ortaç (birden çok biçim / ile) ---
IRREGULAR_VERBS = """
arise arose arisen|awake awoke/awaked awoken|be was/were/am/is/are/being been|bear bore borne/born|beat beat beaten
become became become|befall befell befallen|beget begot/begat begotten|begin began begun|behold beheld beheld
bend bent bent|beseech besought besought|beset beset beset|bet bet bet|bid bade/bid bidden|bind bound bound
bite bit bitten|bleed bled bled|blow blew blown|break broke broken|breed bred bred|bring brought brought
broadcast broadcast broadcast|build built built|burn burnt burnt|burst burst burst|buy bought bought|cast cast cast
catch caught caught|choose chose chosen|cling clung clung|come came come|cost cost cost|creep crept crept|cut cut cut
deal dealt dealt|dig dug dug|dive dove dived|do did/does done|draw drew drawn|dream dreamt dreamt|drink drank drunk
drive drove driven|dwell dwelt dwelt|eat ate eaten|fall fell fallen|feed fed fed|feel felt felt|fight fought fought
find found found|flee fled fled|fling flung flung|fly flew flown|forbid forbade forbidden|forecast forecast forecast
foresee foresaw foreseen|forget forgot forgotten|forgive forgave forgiven|forsake forsook forsaken|freeze froze frozen
get got gotten|give gave given|go went/goes gone|grind ground ground|grow grew grown|hang hung hung|have had/has had
hear heard heard|hide hid hidden|hit hit hit|hold held held|hurt hurt hurt|keep kept kept|kneel knelt knelt
knit knit knit|know knew known|lay laid laid|lead led led|lean leant leant|leap leapt leapt|learn learnt learnt
leave left left|lend lent lent|let let let|lie lay lain|light lit lit|lose lost lost|make made made|mean meant meant
meet met met|mislead misled misled|mistake mistook mistaken|misunderstand misunderstood misunderstood|mow mowed mown
outdo outdid outdone|overcome overcame overcome|overdo overdid overdone|overhear overheard overheard
overtake overtook overtaken|overthrow overthrew overthrown|pay paid paid|prove proved proven|put put put|quit quit quit
read read read|rebuild rebuilt rebuilt|redo redid redone|repay repaid repaid|rend rent rent|rewrite rewrote rewritten
rid rid rid|ride rode ridden|ring rang rung|rise rose risen|run ran run|saw sawed sawn|say said said|see saw seen
seek sought sought|sell sold sold|send sent sent|set set set|sew sewed sewn|shake shook shaken|shear sheared shorn
shed shed shed|shine shone shone|shoot shot shot|show showed shown|shrink shrank shrunk/shrunken|shut shut shut
sing sang sung|sink sank sunk|sit sat sat|slay slew slain|sleep slept slept|slide slid slid|sling slung slung
slit slit slit|smell smelt smelt|sow sowed sown|speak spoke spoken|speed sped sped|spell spelt spelt|spend spent spent
spill spilt spilt|spin spun spun|spit spat spat|split split split|spoil spoilt spoilt|spread spread spread
spring sprang sprung|stand stood stood|steal stole stolen|stick stuck stuck|sting stung stung|stink stank stunk
stride strode stridden|strike struck struck/stricken|string strung strung|strive strove striven|swear swore sworn
sweep swept swept|swell swelled swollen|swim swam swum|swing swung swung|take took taken|teach taught taught
tear tore torn|tell told told|think thought thought|throw threw thrown|thrust thrust thrust|tread trod trodden
undergo underwent undergone|understand understood understood|undertake undertook undertaken|undo undid undone
uphold upheld upheld|upset upset upset|wake woke woken|wear wore worn|weave wove woven|weep wept wept|win won won
wind wound wound|withdraw withdrew withdrawn|withhold withheld withheld|withstand withstood withstood
wring wrung wrung|write wrote written"""
# Düzensiz olmakla birlikte -ed'li geçmişi de kullanılan fiiller
REGULAR_PAST_TOO = set("""awake beat bet bid bend burn dream dwell hang kneel knit lean leap learn light mow prove quit
sew shear shine show smell sow speed spell spill spoil strive swell weave wed wind wet thrive dive forecast broadcast
cost abide""".split())
IRREGULAR_NOUNS = """child children|man men|woman women|person people|foot feet|tooth teeth|goose geese|mouse mice
louse lice|ox oxen|die dice|penny pence|leaf leaves|life lives|wife wives|knife knives|wolf wolves|shelf shelves
half halves|calf calves|loaf loaves|thief thieves|self selves|elf elves|sheaf sheaves|scarf scarves|hoof hooves
crisis crises|analysis analyses|basis bases|thesis theses|hypothesis hypotheses|diagnosis diagnoses|oasis oases
axis axes|emphasis emphases|parenthesis parentheses|synthesis syntheses|phenomenon phenomena|criterion criteria
bacterium bacteria|medium media|datum data|curriculum curricula|memorandum memoranda|stratum strata|ovum ova
millennium millennia|stimulus stimuli|nucleus nuclei|fungus fungi|cactus cacti|radius radii|syllabus syllabi
alumnus alumni|index indices|matrix matrices|vertex vertices|appendix appendices|vertebra vertebrae|larva larvae
formula formulae|antenna antennae|businessman businessmen|businesswoman businesswomen|policeman policemen
policewoman policewomen|fisherman fishermen|craftsman craftsmen|salesman salesmen|workman workmen|chairman chairmen
spokesman spokesmen|statesman statesmen|horseman horsemen|nobleman noblemen|gentleman gentlemen|fireman firemen
clergyman clergymen|mailman mailmen|postman postmen|foreman foremen|watchman watchmen|layman laymen
grandchild grandchildren|stepchild stepchildren|schoolchild schoolchildren|kinsman kinsmen|countryman countrymen
housewife housewives|midwife midwives|werewolf werewolves|bookshelf bookshelves|penknife penknives
passer-by passers-by|passerby passersby|mother-in-law mothers-in-law|father-in-law fathers-in-law
sister-in-law sisters-in-law|brother-in-law brothers-in-law|son-in-law sons-in-law|daughter-in-law daughters-in-law"""
IRREGULAR_ADJECTIVES = """good better best|bad worse worst|ill worse worst|far farther farthest|far further furthest
little less least|many more most|much more most|old elder eldest"""
_split = re.compile(r'[|\n]')

FORMS = collections.defaultdict(set)   # çekimli biçim -> {(yalın, tür, biçim)}
IRREGULAR_BASES = set()
for _row in _split.split(IRREGULAR_VERBS.strip()):
    _b, _p, _pp = _row.split()
    IRREGULAR_BASES.add(_b)
    for _kind, _forms in (('past', _p), ('pp', _pp)):
        for _x in _forms.split('/'):
            if _x != _b:
                FORMS[_x].add((_b, 'v', _kind))
# yardımcı fiillerin geniş zaman biçimleri 'geçmiş' değildir
for _x, _b, _kind in (('am', 'be', 'prs'), ('is', 'be', 'prs'), ('are', 'be', 'prs'), ('being', 'be', 'ing'),
                      ('has', 'have', '3s'), ('does', 'do', '3s'), ('goes', 'go', '3s')):
    FORMS[_x] = {(_b, 'v', _kind)}
FORMS['could'].add(('can', 'v', 'past'))
FORMS['would'].add(('will', 'v', 'past'))
for _row in _split.split(IRREGULAR_NOUNS):
    _b, _pl = _row.split(' ')
    FORMS[_pl].add((_b, 'n', 'pl'))
for _row in _split.split(IRREGULAR_ADJECTIVES):
    _b, _c, _s = _row.split(' ')
    FORMS[_c].add((_b, 'a', 'cmp'))
    FORMS[_s].add((_b, 'a', 'sup'))
# Düzensiz listede olduğu hâlde kurallı okuması da sayılan yazılışlar (saw: see'nin geçmişi, ama 'saw' da bir kelime)
ALSO_REGULAR = {'saw', 'found', 'lay', 'left', 'ground', 'wound', 'rose', 'bore', 'felt', 'shot', 'data', 'media'}

WNPOS = {}          # kelime -> {tür: etiketli kullanım sayısı}
SYNONYMS = {}       # (kelime, tür) -> sıralı eş anlamlılar


PERSON = set()          # ilk anlamı insan olan isimler: teacher, soldier


def load_wordnet(folder):
    first_sense = {}
    for line in open(os.path.join(folder, 'index.noun'), encoding='latin-1'):
        if not line.startswith('  '):
            a = line.split()
            first_sense[a[0].replace('_', ' ')] = a[-int(a[2])]
    for line in open(os.path.join(folder, 'data.noun'), encoding='latin-1'):
        a = line.split(' ')
        if line[:1].isdigit() and a[1] == '18':
            words = (a[4 + 2 * q].replace('_', ' ') for q in range(int(a[3], 16)))      # özel adlar büyük harfli
            PERSON.update(w for w in words if first_sense.get(w) == a[0])
    for name, pos in WN_FILES.items():
        for line in open(os.path.join(folder, 'index.' + name), encoding='latin-1'):
            if not line.startswith('  '):
                WNPOS.setdefault(line.split(' ', 1)[0].replace('_', ' '), {})[pos] = 0
    sense_pos = {'1': 'n', '2': 'v', '3': 'a', '4': 'r', '5': 'a'}
    for line in open(os.path.join(folder, 'index.sense'), encoding='latin-1'):
        key, _, _, count = line.split()
        lemma, rest = key.split('%', 1)
        lemma, pos = lemma.replace('_', ' '), sense_pos[rest[0]]
        if pos in WNPOS.get(lemma, {}):
            WNPOS[lemma][pos] += int(count)
    syn = collections.defaultdict(set)
    for name, pos in WN_FILES.items():
        for line in open(os.path.join(folder, 'data.' + name), encoding='latin-1'):
            if line.startswith('  '):
                continue
            a = line.split(' ')
            words = [re.sub(r'\(.*\)$', '', a[4 + 2 * q]).replace('_', ' ').lower() for q in range(int(a[3], 16))]
            for x in words:
                syn[(x, pos)].update(y for y in words if y != x)
    SYNONYMS.update({k: sorted(v) for k, v in syn.items()})


def is_plural(w):
    """books, children: yalnız çoğul biçim olarak kullanılan yazılış (glasses, news gibi ayrı anlamlılar değil)."""
    own = sum(WNPOS.get(w, {}).values())
    bases = [b for b, _, k in lemmas(w) if k == 'pl' and 'n' in WNPOS.get(b, {})]
    return bool(bases) and (w not in WNPOS or any(sum(WNPOS[b].values()) > 2 * own for b in bases))


def regular_bases(w):
    """Kurallı çekimden olası yalın biçimler: [(yalın, tür, biçim)], öncelik sırasıyla.
    Uygulamadaki karşılığı: lib/services/english_forms.dart (ikisi birlikte değişmeli)."""
    out = []

    def add(b, pos, kind):
        if len(b) >= 2 and (b, pos, kind) not in out:
            out.append((b, pos, kind))

    if w.endswith('s') and not w.endswith('ss') and len(w) > 3:
        for pos, kind in (('n', 'pl'), ('v', '3s')):
            if w.endswith('ies') and len(w) > 4:
                add(w[:-3] + 'y', pos, kind)
            if w.endswith(('ses', 'xes', 'zes', 'ches', 'shes', 'oes')):
                add(w[:-2], pos, kind)
            add(w[:-1], pos, kind)
    if w.endswith('ed') and len(w) > 3:
        if w.endswith('ied') and len(w) > 4:
            add(w[:-3] + 'y', 'v', 'past')
        add(w[:-1], 'v', 'past')
        add(w[:-2], 'v', 'past')
        if len(w) > 4 and w[-3] == w[-4]:
            add(w[:-3], 'v', 'past')
        if w.endswith('cked'):
            add(w[:-3], 'v', 'past')
    if w.endswith('ing') and len(w) > 4:
        if w.endswith('ying'):
            add(w[:-4] + 'ie', 'v', 'ing')
        add(w[:-3] + 'e', 'v', 'ing')
        add(w[:-3], 'v', 'ing')
        if len(w) > 5 and w[-4] == w[-5]:
            add(w[:-4], 'v', 'ing')
        if w.endswith('cking'):
            add(w[:-4], 'v', 'ing')
    for suffix, kind in (('er', 'cmp'), ('est', 'sup')):
        if w.endswith(suffix) and len(w) > len(suffix) + 2:
            s = w[:-len(suffix)]
            if s.endswith('i'):
                add(s[:-1] + 'y', 'a', kind)
            add(s + 'e', 'a', kind)
            add(s, 'a', kind)
            if len(s) > 2 and s[-1] == s[-2]:
                add(s[:-1], 'a', kind)
    return out


_lemma_cache = {}


def lemmas(w):
    """[(yalın, tür, biçim)] — kelimenin kendisi WordNet'te varsa o da ('base')."""
    w = w.lower()
    out = _lemma_cache.get(w)
    if out is not None:
        return out
    out = [(w, p, 'base') for p in WNPOS.get(w, {})]
    own = sum(WNPOS.get(w, {}).values())
    irregular = sorted(FORMS.get(w, ()))
    out += irregular
    if not irregular or w in ALSO_REGULAR:
        best = {}
        for b, p, k in regular_bases(w):
            if p not in WNPOS.get(b, {}) or b in ('ha', 'ca'):
                continue
            if k == 'past' and b in IRREGULAR_BASES and b not in REGULAR_PAST_TOO:
                continue                                    # seed, see'nin geçmişi değil
            c = WNPOS[b][p]
            if own >= 5 and own > 4 * (c + 1):
                continue                                    # evening, number, forest: kendi başına kelime
            if (p, k) not in best or c > best[(p, k)][1]:
                best[(p, k)] = (b, c)                       # singing: singe değil sing
        out += [x for x in ((b, p, k) for (p, k), (b, _) in best.items()) if x not in out]
    _lemma_cache[w] = out
    return out


# ------------------------------------------------------------------ okunuş

CMU = {}            # kelime -> [ARPAbet listeleri]
_VOWELS = {
    'AA': 'ɑː', 'AE': 'æ', 'AH': 'ʌ', 'AO': 'ɔː', 'AW': 'aʊ', 'AY': 'aɪ', 'EH': 'e', 'ER': 'ɜːr', 'EY': 'eɪ',
    'IH': 'ɪ', 'IY': 'iː', 'OW': 'oʊ', 'OY': 'ɔɪ', 'UH': 'ʊ', 'UW': 'uː'}
_UNSTRESSED = {'AH': 'ə', 'ER': 'ər', 'IY': 'i', 'UW': 'u'}
_CONSONANTS = {
    'B': 'b', 'CH': 'tʃ', 'D': 'd', 'DH': 'ð', 'F': 'f', 'G': 'ɡ', 'HH': 'h', 'JH': 'dʒ', 'K': 'k', 'L': 'l', 'M': 'm',
    'N': 'n', 'NG': 'ŋ', 'P': 'p', 'R': 'r', 'S': 's', 'SH': 'ʃ', 'T': 't', 'TH': 'θ', 'V': 'v', 'W': 'w', 'Y': 'j',
    'Z': 'z', 'ZH': 'ʒ'}
_ONSETS = {tuple(x.split()) for x in """P R|P L|B R|B L|T R|D R|K R|K L|G R|G L|F R|F L|TH R|SH R|S P|S T|S K|S M|S N
S L|S W|T W|D W|K W|G W|TH W|HH W|P Y|B Y|K Y|M Y|F Y|V Y|HH Y|S P R|S P L|S T R|S K R|S K W|S K Y|S P Y|S F
""".replace('\n', '|').split('|') if x}
# Türüne göre okunuşu değişen, kuralla (aşağıda) çözülmeyen kelimeler: tür -> ARPAbet
HETERONYMS = {
    'read': {'v': 'R IY1 D', 'n': 'R IY1 D'},
    'live': {'v': 'L IH1 V', 'a': 'L AY1 V', 'r': 'L AY1 V'},
    'close': {'v': 'K L OW1 Z', 'a': 'K L OW1 S', 'r': 'K L OW1 S', 'n': 'K L OW1 Z'},
    'use': {'v': 'Y UW1 Z', 'n': 'Y UW1 S'},
    'abuse': {'v': 'AH0 B Y UW1 Z', 'n': 'AH0 B Y UW1 S'},
    'excuse': {'v': 'IH0 K S K Y UW1 Z', 'n': 'IH0 K S K Y UW1 S'},
    'house': {'n': 'HH AW1 S', 'v': 'HH AW1 Z'},
    'wind': {'n': 'W IH1 N D', 'v': 'W AY1 N D'},
    'wound': {'n': 'W UW1 N D', 'v': 'W UW1 N D'},
    'lead': {'v': 'L IY1 D', 'n': 'L EH1 D'},
    'tear': {'n': 'T IH1 R', 'v': 'T EH1 R'},
    'tears': {'n': 'T IH1 R Z'},
    'minute': {'n': 'M IH1 N AH0 T', 'a': 'M AY0 N UW1 T'},
    'bow': {'v': 'B AW1', 'n': 'B OW1'},
    'row': {'n': 'R OW1', 'v': 'R OW1'},
    'sow': {'v': 'S OW1', 'n': 'S AW1'},
    'bass': {'n': 'B EY1 S'},
    'dove': {'n': 'D AH1 V'},
    'refuse': {'v': 'R AH0 F Y UW1 Z', 'n': 'R EH1 F Y UW2 Z'},
    'desert': {'n': 'D EH1 Z ER0 T', 'v': 'D IH0 Z ER1 T'},
    'content': {'n': 'K AA1 N T EH0 N T', 'a': 'K AH0 N T EH1 N T', 'v': 'K AH0 N T EH1 N T'},
    'separate': {'v': 'S EH1 P ER0 EY2 T', 'a': 'S EH1 P R AH0 T'},
    'perfect': {'a': 'P ER1 F IH0 K T', 'v': 'P ER0 F EH1 K T'},
    'polish': {'v': 'P AA1 L IH0 SH', 'n': 'P AA1 L IH0 SH'},
    'august': {'n': 'AA1 G AH0 S T', 'a': 'AO0 G AH1 S T'},
    'object': {'n': 'AA1 B JH EH0 K T', 'v': 'AH0 B JH EH1 K T'},
    'project': {'n': 'P R AA1 JH EH0 K T', 'v': 'P R AH0 JH EH1 K T'},
    'present': {'n': 'P R EH1 Z AH0 N T', 'a': 'P R EH1 Z AH0 N T', 'v': 'P R IY0 Z EH1 N T'},
    'the': {'x': 'DH AH0'}, 'a': {'x': 'AH0'}, 'to': {'x': 'T UW1'}, 'for': {'x': 'F AO1 R'},
    'and': {'x': 'AE1 N D'}, 'of': {'x': 'AH1 V'}, 'us': {'x': 'AH1 S'}, 'it': {'x': 'IH1 T'}
}


def load_cmu(path):
    for line in open(path, encoding='utf-8'):
        line = line.split('#')[0].strip()
        if line:
            word, phones = line.split(' ', 1)
            CMU.setdefault(re.sub(r'\(\d+\)$', '', word), []).append(phones.split())


def _ipa(phones, word=''):
    phones = list(phones)
    vowels = [i for i, p in enumerate(phones) if p[-1].isdigit()]
    primary = next((i for i in vowels if phones[i][-1] == '1'), None)
    for i in vowels:                            # yardımcı vurgu yalnız ana vurgudan önce ve ona bitişik değilse yazılır
        if phones[i][-1] == '2' and primary is not None and (
                i > primary or vowels.index(i) == vowels.index(primary) - 1):
            phones[i] = phones[i][:-1] + '3'
    if word.startswith('un') and phones[0] == 'AH0' and word not in ('until', 'unless'):
        phones[0] = 'AH3'                       # unhappy: ʌnˈhæpi
    first = vowels[0] if vowels else 0
    if vowels and phones[first] == 'IY0' and re.match('(be|de|pre|re|e)', word) and not (
            phones[first + 1:first + 2] or ['AA1'])[0][-1].isdigit():
        phones[first] = 'IH0'                   # return: rɪˈtɜːrn (ama create: kriˈeɪt)
    if word.endswith('y') and phones[-1] == 'IY3':
        phones[-1] = 'IY0'                      # patiently: ˈpeɪʃəntli
    marks = {}
    if len(vowels) > 1:
        for n, i in enumerate(vowels):
            stress = phones[i][-1]
            if stress not in '12':
                continue
            start = vowels[n - 1] + 1 if n else 0
            onset = i                       # hecenin başı: izin verilen en uzun ünsüz öbeği
            for s in range(start, i + 1):
                cluster = tuple(phones[s:i])
                if n == 0 or len(cluster) == 0 or (len(cluster) == 1 and cluster[0] != 'NG') or cluster in _ONSETS:
                    onset = s
                    break
            marks[onset] = 'ˈ' if stress == '1' else 'ˌ'
    out = []
    for i, p in enumerate(phones):
        out.append(marks.get(i, ''))
        if p[-1].isdigit():
            base = p[:-1]
            out.append(_UNSTRESSED[base] if p[-1] == '0' and base in _UNSTRESSED else _VOWELS[base])
        else:
            out.append(_CONSONANTS[p])
    text = ''.join(out)
    return re.sub('(?<=[ʒʃ])əw(?=[əeɪ])', 'u', text)            # graduate: ˈɡrædʒuət, usual: ˈjuːʒuəl


def _stressed_syllable(phones):
    vowels = [p for p in phones if p[-1].isdigit()]
    return next((n for n, p in enumerate(vowels) if p[-1] == '1'), 0), len(vowels)


def ipa(word, pos):
    """Kelimenin bu türdeki Amerikan okunuşu; bilinmiyorsa ''. Çok kelimeli maddede kelimeler tek tek okunur."""
    word = word.lower()
    if ' ' in word:
        parts = [ipa(w, 'x') for w in word.split(' ')]
        return ' '.join(parts) if all(parts) else ''
    special = HETERONYMS.get(word)
    if special:
        phones = special.get(pos) or special.get('x') or next(iter(special.values()), None)
        if phones:
            return _ipa(phones.split(), word)
    variants = CMU.get(word)
    if not variants:
        if '-' in word:
            parts = [ipa(w, 'x') for w in word.split('-') if w]
            return ' '.join(parts) if parts and all(parts) else ''
        return ''
    chosen = variants[0]
    if len(variants) > 1:
        if word.endswith('ate') and pos in 'nav' and len(word) > 5:         # estimate, graduate, delegate
            want = 'EY' if pos == 'v' else 'AH'
            chosen = next((v for v in variants if len(v) > 1 and v[-2][:2] == want), chosen)
        elif pos in ('n', 'v') and {'n', 'v'} <= set(WNPOS.get(word, {})):  # record: ˈrekərd / rɪˈkɔːrd
            want = 0 if pos == 'n' else 1
            two = [v for v in variants if _stressed_syllable(v)[1] == 2]
            if len({_stressed_syllable(v)[0] for v in two}) == 2:
                chosen = next(v for v in two if _stressed_syllable(v)[0] == want)
    return _ipa(chosen, word)

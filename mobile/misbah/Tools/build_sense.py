#!/usr/bin/env python3
"""البحث بالمعنى في الأذكار والأحاديث: كل كلمة لها متجه تعلّمناه من البخاري ورياض الصالحين وبلوغ المرام والتفسير الميسر،
وكل ذكر أو حديث له متجه من كلماته. ونفس تقطيع الكلمات بالضبط موجود بـ Misbah/Mushaf/Meaning.swift.
python3 Tools/build_sense.py <مجلد مصادر الحديث> Misbah/Resources [--try]"""
import json, math, re, struct, sys, unicodedata
from collections import Counter
import numpy as np, scipy.sparse as sp
from scipy.sparse.linalg import svds
src, res = sys.argv[1:3]; DIM = 72
def plain(s):
    o = []
    for c in s:
        u = ord(c)
        if 0x64B <= u <= 0x65F or u in (0x670, 0x640) or 0x6D6 <= u <= 0x6ED or 0x8D3 <= u <= 0x8FF: continue
        o.append({0x623: 'ا', 0x625: 'ا', 0x622: 'ا', 0x671: 'ا', 0x649: 'ي', 0x629: 'ه'}.get(u, c))
    return ''.join(o)
def fold(s): return plain(s).replace('ؤ', 'و').replace('ئ', 'ي')
def split(s): return [w for w in re.findall(r'[^\W\d_]+', fold(s)) if len(w) > 1]
HEADS = ["وبال", "وال", "بال", "فال", "كال", "ولل", "لل", "ال"]; TAILS = ["هما", "كما", "هم", "هن", "كم", "ها", "نا", "ون", "ين", "ان", "ات", "وا", "يه", "ه", "ي"]
def cut(s):
    for e in TAILS:
        if s.endswith(e) and len(s) - len(e) >= 3: return s[:-len(e)]
    return s
def article(w):
    for p in HEADS:
        if w.startswith(p) and len(w) - len(p) >= 3: return cut(w[len(p):])
def stem(w, sure):
    if 'والد' in w: return 'والد'
    a = article(w)
    if a is not None: return a
    s = cut(w)
    if len(w) > 4 and w[0] in 'وفبلك' and s not in sure: return cut(w[1:])
    return s
def load(p): return json.load(open(p, encoding='utf-8'))
clean = lambda t: re.sub('[\u200b-\u200f]', '', t)
hadith = [t for b in load(f'{res}/hadith.json') for c in b['ch'] for t in c['i']]
index = load(f'{res}/Quran/mushaf-index.json')
taf = load(f'{res}/Quran/tafsir.json'); taf = taf.get('t', taf) if isinstance(taf, dict) else taf
SY = [l.split('=') for l in open(f'{res}/synonyms.txt', encoding='utf-8').read().split('\n') if '=' in l and not l.startswith('#')]
cats = load(f'{res}/athkar.json')['cats'] + load(f'{res}/extra.json')['cats']
def verse(ref):                                    # نص الآيات من المصحف نفسه عشان معناها يدخل بالبحث
    p = ref.split(':'); s = int(p[0]) - 1; f, c = index['surahs'][s]['f'], index['surahs'][s]['c']
    if len(p) == 1: r = range(f, f + c)
    elif len(p) == 2: a, b = (list(map(int, p[1].split('-'))) * 2)[:2]; r = range(f + a - 1, f + b)
    else: r = range(f + int(p[1]) - 1, f + int(p[1]))
    return ' '.join(str(taf[a]) for a in r)[:2500]
items = []                                         # (باب، رقم) لكل ذكر
for c in cats:
    for k, d in enumerate(c['i']): items.append((c['id'], k, (c['n'] + ' ') * 2 + (d.get('t') or ' '.join(verse(q) for q in d.get('q') or []))))
corpus = [clean(h['arabic']) for n in ('bukhari', 'bulugh_almaram') for h in load(f'{src}/{n}.json')['hadiths']] + hadith + [str(t) for t in taf] + [t for *_, t in items] * 3
SKIP = set('الله ﷺ عن في من الي علي على ما هل ان لا يا الذي التي هذا هذه كل قال قالت قالوا فقال فقالت يقول قلت حدثنا حدثني اخبرنا اخبرني رسول النبي رضي عنه عنها عنهما وسلم صلي عليه انه انها كان كانت بن بنت ابن ابي ابو ام عبد ثم او اذا قد لم لن له لها لهم به بها بهم فيه فيها منه منها منهم الا مع بعد قبل حتي ذلك تلك هو هي هم نحن انت انا رواه متفق البخاري مسلم الترمذي داود النسايي ماجه صحيح حسن حديث روايه وقال لما بين احد هريره عمر عايشه عباس انس مسعود جابر الخدري سعيد زيد عمرو معاذ عمران وعن وعنه سفيان شعبه نافع مالك زهري قتاده محمد اسماعيل ابراهيم موسي يحيي يوسف سليمان هشام عروه يونس احمد شيء اي اما هولاء يوم الناس رجل'.split())
NAME = {'بن', 'بنت', 'ابن', 'ابي', 'ابو', 'ابا'}
def words(t):                                      # بدون أسماء الناس: «سهل بن سعد» ما هو من السهولة
    w = split(t); return [x for i, x in enumerate(w) if not (i + 1 < len(w) and w[i + 1] in ('بن', 'بنت')) and not (i and w[i - 1] in NAME)]
docs = [words(t) for t in corpus]
surf = set(w for d in docs for w in d); sure = {article(w) for w in surf if 'والد' not in w} - {None}
st = {w: stem(w, sure) for w in surf}; skip = {st.get(w, stem(w, sure)) for w in SKIP}
sd = [[st[w] for w in d if st[w] not in skip and len(st[w]) > 1] for d in docs]
freq = Counter(w for d in sd for w in d); keep = {st.get(w, stem(w, sure)) for l in SY for w in split(' '.join(l))}
vocab = sorted(w for w, n in freq.items() if n >= 4 or (w in keep and n >= 2)); ID = {w: i for i, w in enumerate(vocab)}; V = len(vocab)
# كم مرة تطلع الكلمتين قريب من بعض
rows, cols, vals = [], [], []
for d in sd:
    x = [ID.get(w, -1) for w in d]
    for i, a in enumerate(x):
        if a < 0: continue
        for j in range(i + 1, min(len(x), i + 9)):
            if x[j] >= 0 and x[j] != a: rows += [a, x[j]]; cols += [x[j], a]; vals += [1 / (j - i) ** 0.5] * 2
M = sp.csr_matrix((vals, (rows, cols)), shape=(V, V)); s = np.asarray(M.sum(1)).ravel(); p = s ** 0.75; p /= p.sum(); tot = s.sum()
C = M.tocoo(); pm = np.log(np.maximum(C.data * tot / (s[C.row] * p[C.col] * tot), 1e-9)); pos = pm > 0
P = sp.csr_matrix((pm[pos], (C.row[pos], C.col[pos])), shape=(V, V))
u, sv, _ = svds(P, k=DIM, random_state=0); W = u * np.sqrt(sv); W -= W.mean(0); W /= np.linalg.norm(W, axis=1, keepdims=True) + 1e-9
df = Counter(w for d in sd for w in set(d)); idf = np.array([math.log(1 + len(sd) / df[w]) for w in vocab])
def vec(text, near=None):
    c = Counter(ID[w] for w in (stem(x, sure) for x in words(text)) if w in ID)
    if not c: return np.zeros(DIM)
    k = np.array(list(c)); v = (W[k] * (idf[k] * np.array([1 + math.log(c[i]) for i in k]))[:, None]).sum(0); return v / (np.linalg.norm(v) + 1e-9)
I8 = lambda a: np.clip(np.round(a * 127 / np.abs(a).max(1, keepdims=True).clip(1e-6)), -127, 127).astype(np.int8)
A = np.stack([vec(t) for *_, t in items]); H = np.stack([vec(t) for t in hadith])
with open(f'{res}/sense.bin', 'wb') as f:
    f.write(struct.pack('<4I', DIM, V, len(A), len(H))); f.write('\n'.join(vocab).encode() + b'\0')
    f.write(bytes(int(w in sure) for w in vocab)); f.write(np.clip(idf * 20, 0, 255).astype(np.uint8).tobytes()); f.write(I8(W).tobytes()); f.write(I8(A).tobytes()); f.write(I8(H).tobytes())
    for t in [t for *_, t in items] + hadith:      # كلمات كل نص، عشان الجوال ما يقطّعها من جديد
        w = [ID[x] for x in (stem(x, sure) for x in words(t)) if x in ID]; k = sorted(set(w)); f.write(struct.pack(f'<2H{len(k)}H', min(65535, len(w)), len(k), *k))
assert V < 65536; print('تمام', V, len(sure), A.shape, H.shape)
if '--try' in sys.argv:
    syn = {}
    for a, b in SY:
        for w in split(a.lower()): syn.setdefault(stem(w, sure), []).extend(stem(x, sure) for x in split(b))
    dt = [Counter(stem(x, sure) for x in words(t)) for *_, t in items]; ht = [Counter(stem(x, sure) for x in words(t)) for t in hadith]
    def ask(q):
        w = [x for x in (stem(x, sure) for x in split(q.lower())) if x not in skip]; e = []
        for x in w: e += syn.get(x, [x])
        k = [ID[x] for x in e if x in ID]; v = (W[k] * idf[k][:, None]).sum(0) if k else np.zeros(DIM); v /= np.linalg.norm(v) + 1e-9
        for name, X, T, txt in (('ذكر', A, dt, [t for *_, t in items]), ('حديث', H, ht, hadith)):
            lex = np.array([sum(idf[ID[x]] / (1 + 0.02 * sum(c.values())) for x in set(e) if x in ID and c[x]) for c in T]); lex = lex / (lex.max() + 1e-9); sc = 0.6 * X @ v + 0.4 * lex
            print(f'[{q}] {name}:'); [print('   %.2f' % sc[i], txt[i][:150].replace('\n', ' ')) for i in np.argsort(-sc)[:4]]
    for q in ['ضايق صدري', 'خايف من المستقبل', 'عندي اختبار', 'ما أقدر أنام', 'علي ديون', 'بر الوالدين', 'السفر بالطيارة', 'كيف أتعامل مع جاري', 'شخص مريض عندي', 'العصبية', 'i feel anxious about my exam', 'patience', 'فضل الصدقة', 'الصلاة على النبي']: ask(q)

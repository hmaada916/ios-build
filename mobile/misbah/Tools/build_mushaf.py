"""يبني ملفات المصحف من المصادر ويدقّقها: mushaf.json و tafsir.json وتوقيت التلاوات.
الاستخدام: python3 -I build_mushaf.py <مجلد المصادر> <مجلد الإخراج>
المصادر:
  hafs.json      npm @quran.ws/text (CC BY 4.0): كلمات وسطور مصحف المدينة من ملف مجمع الملك فهد UthmanicHafs v3.0 (2026)
  pages/NNN.json npm quran-qcf4 (MIT): مكان عنوان السورة والبسملة بكل صفحة، ومطابقة السطور
  quran_old.json النص السابق بالتطبيق (quranenc.com) للمطابقة حرفًا حرفًا
  font-map.json  npm quran-qcf4: رقم الخط لكل صفحة
  kfq.json       fawazahmed0/quran-api: التفسير الميسر (مجمع الملك فهد)
  siraj.json     fawazahmed0/quran-api: السراج في بيان غريب القرآن (quranenc.com)
  meta.json      npm quran-meta (MIT): بدايات الأرباع والسجدات
  qa/*.json      github.com/cpfair/quran-align (CC BY 4.0): توقيت كل كلمة لتلاوات everyayah.com
"""
import json, re, sys, os, bisect, struct, itertools, difflib
src, out = sys.argv[1], sys.argv[2]
J = lambda n: json.load(open(os.path.join(src, n), encoding='utf-8'))
d = J('hafs.json'); W = d['words']; N = len(W)
AS = d['ayah_starts'] + [N]; P = d['page_starts'] + [N]; L = d['line_starts']; S = d['surahs']
first = [s['first_ayah'] for s in S]; ay = lambda s, a: first[s - 1] + a - 1
assert len(AS) == 6237 and len(P) == 605 and len(S) == 114 and [s['ayah_count'] for s in S][:3] == [7, 286, 200]

# علامات الوقف والسجدة والحزب على كلماتها
words = list(W); sajda = []; hizb = []
for pos, t in d['marks']:
    m = d['mark_types'][t]
    if m['kind'] == 'sajdah_line': continue
    if m['kind'] == 'sajdah': sajda.append(bisect.bisect_right(AS, pos) - 1)
    if m['kind'] == 'division': hizb.append(bisect.bisect_right(AS, pos) - 1)
    words[pos] = m['sign'] + ' ' + words[pos] if m['side'] == 'before' else words[pos] + m['sign']

# مطابقة الحروف مع النص السابق
def plain(s): return re.sub('[^\u0621-\u063a\u0641-\u064a]', '', re.sub('[ٱأإآ]', 'ا', s).replace('ى', 'ي').replace('ٰ', ''))
old = [v for s in J('quran_old.json') for v in s['v']]
bad = [i for i in range(6236) if plain(old[i]) != plain(''.join(W[AS[i]:AS[i + 1]]))]
print('letters vs quranenc text, different ayahs:', len(bad))
for i in bad[:6]: print('  ', plain(old[i])[:90], '|', plain(''.join(W[AS[i]:AS[i + 1]]))[:90])

# شكل كل صفحة: h عنوان، b بسملة، t سطر
kinds, off = [], 0
for pg in range(1, 605):
    q = J(f'pages/{pg:03d}.json'); k = ''; cnt = []
    for l in q['lines']:
        t = [w['type'] for w in l['words']]
        if 'surah_header' in t: k += 'h'
        elif 'bismillah' in t: k += 'b'
        else: k += 't'; cnt.append(sum(x == 'word' for x in t))
    mine = [x for x in L if P[pg - 1] <= x < P[pg]] + [P[pg]]
    assert k.count('t') == len(mine) - 1, pg
    off += sum(abs(a - (mine[i + 1] - mine[i])) for i, a in enumerate(cnt)) > 0
    kinds.append(k)
print('pages whose word count per line differs from QCF4 (كلمات موصولة):', off)
assert sum(k.count('h') for k in kinds) == 114 and sum(k.count('b') for k in kinds) == 112
counts = [L[i + 1] - L[i] for i in range(len(L) - 1)] + [N - L[-1]]

meta = J('meta.json')
# مرجع الأرباع طبعة المجمع نفسها: إذا اختلفت القائمة بآية نأخذ علامة المصحف (الحجر 49)
for h in set(hizb) - set(meta['rub']):
    near = min(meta['rub'], key=lambda x: abs(x - h)); assert abs(near - h) == 1
    print('rub fixed to mushaf mark:', near, '->', h); meta['rub'][meta['rub'].index(near)] = h
NAME = {'سبإ': 'سبأ', 'الشوري': 'الشورى', 'النبإ': 'النبأ'}
def AR(s): s = re.sub('[\u064b-\u0653\u0670]', '', s); return NAME.get(s, s)
json.dump({'w': '\n'.join(words), 'p': '\n'.join(x or plain(W[i]) for i, x in enumerate(d['rasm_imlai'])), 'lines': counts, 'pages': P[:-1], 'ayahs': AS[:-1], 'kinds': kinds,
           'juz': [bisect.bisect_right(AS, x) - 1 for x in d['juz_starts']], 'rub': meta['rub'], 'sajda': sajda,
           'surahs': [{'n': AR(s['name_ar']), 'd': s['name_ar'], 'm': s['revelation'] == 'makki', 'f': s['first_ayah'], 'c': s['ayah_count']} for s in S]},
          open(os.path.join(out, 'mushaf.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
assert len(meta['rub']) == 240 and set(hizb) <= set(meta['rub']), set(hizb) - set(meta['rub'])
print('sajda', len(sajda), 'hizb marks', len(hizb))

# خط المصحف الحديث (QCF4، مجمع الملك فهد 1441): كل كلمة حرف واحد بخط صفحتها. نربط كل حرف بكلمته في hafs.json
plainw = [plain(x) for x in W]
fmap = J('font-map.json'); qcf = []; odd = 0
for pg in range(1, 605):
    q = J(f'pages/{pg:03d}.json'); ls = []; font = 0
    for l in q['lines']:
        if l['words'][0]['type'] in ('surah_header', 'bismillah'):
            w = l['words'][0]; assert len(l['words']) == 1
            ls.append(('h' if w['type'] == 'surah_header' else 'b') + w['char'] + (str(w['sura']) if w['type'] == 'surah_header' else '')); continue
        ls.append(['', '']); font = int(l['words'][0]['font'][-2:])
        for w in l['words']:
            assert int(w['font'][-2:]) == font
            ls[-1][0] += w['char']; ls[-1][1] += {'word': 'w', 'end': 'e', 'quarter': 'q'}[w['type']]
    qcf.append({'f': font, 'l': ls})
# ربط كلمات كل آية بالترتيب، ومع اختلاف العدد نطابق الحروف
sk = lambda t: re.sub('[اويء]', '', plain(t))
sim = lambda a, b: difflib.SequenceMatcher(None, a, b, autojunk=False).ratio()
def merged(T, js):
    r, k = [], 0
    for j in range(len(T) - len(js)):
        r.append(T[k] + (T[k + 1] if j in js else '')); k += 2 if j in js else 1
    return r
byay = {}
for pi, pg in enumerate(qcf):
    q = J(f'pages/{pi + 1:03d}.json')
    for li, l in enumerate(q['lines']):
        for wi, w in enumerate(l['words']):
            if w['type'] == 'word': s_, a_ = map(int, w['verse_key'].split(':')); byay.setdefault(ay(s_, a_), []).append((pi, li, wi, w['text']))
idx = {}
for i in range(6236):
    g = byay[i]; n = AS[i + 1] - AS[i]
    if len(g) == n:
        for k, x in enumerate(g): idx[x[:3]] = AS[i] + k
        continue
    odd += 1; T = [sk(x[3]) for x in g]; H = [sk(W[AS[i] + k]) for k in range(n)]; m_ = len(g) - n; assert 0 < m_ < 3
    # حرفين بالخط لكلمة وحدة: نجرب مكان الدمج ونأخذ أقرب تطابق
    best = max(itertools.combinations(range(n), m_), key=lambda js: sum(sim(t, h) for t, h in zip(merged(T, js), H)))
    k = j = 0
    while k < len(g):
        idx[g[k][:3]] = AS[i] + j
        if j in best: k += 1; idx[g[k][:3]] = AS[i] + j; print('  split:', W[AS[i] + j], '=', g[k - 1][3], '+', g[k][3])
        k += 1; j += 1
print('ayahs with split words in QCF4:', odd)
pages = []
for pi, pg in enumerate(qcf):
    o = []
    for li, l in enumerate(pg['l']):
        if isinstance(l, str): o.append(l); continue
        o.append(['', l[0], l[1], [idx[(pi, li, wi)] for wi, c in enumerate(l[1]) if c == 'w']])
    base = min(x for l in o if not isinstance(l, str) for x in l[3])
    pages.append({'f': pg['f'], 'l': [l if isinstance(l, str) else [l[1], l[2], ' '.join(str(x - base) for x in l[3])] for l in o], 'b': base})
seen = [x for i in range(6236) for x in [idx[g[:3]] for g in byay[i]]]
assert seen == sorted(seen) and len(set(seen)) == N
json.dump(pages, open(os.path.join(out, 'qcf4.json'), 'w'), ensure_ascii=False, separators=(',', ':'))

# الميسر + معاني الكلمات
mu = {(x['chapter'], x['verse']): x['text'].strip() for x in J('kfq.json')['quran']}
si = {(x['chapter'], x['verse']): x['text'] for x in J('siraj.json')['quran']}
taf, gh, ng = [], [], 0
for s in S:
    for a in range(1, s['ayah_count'] + 1):
        taf.append(mu[(s['number'], a)])
        t = si.get((s['number'], a), ''); m = re.search(r'\((.*)\)\s*$', t, re.S); it = []
        if m:
            for part in re.split(r'[,،]\s+(?=[^:,،]{1,60}:)', m.group(1)):
                w, _, x = part.partition(':')
                if x.strip(): it.append([w.strip(' ,،').replace('آلم', 'الم'), x.strip(' ,،.')])
        ng += len(it); gh.append(it)
print('tafsir', len(taf), 'min', min(map(len, taf)), 'gharib', ng)
json.dump({'t': taf, 'g': gh}, open(os.path.join(out, 'tafsir.json'), 'w'), ensure_ascii=False, separators=(',', ':'))

# التوقيت: لكل كلمة بداية ونهاية بوحدة 10 مللي ثانية (UInt16)
for name in sys.argv[3:]:
    raw = open(os.path.join(src, 'qa', name + '.json'), encoding='utf-8').read(); q = json.loads(raw[re.search(r'\[\s*\{', raw).start():])  # ملف السديس فيه سطر زايد بأوله
    buf = [0] * (N * 2); skip = 0
    for x in q:
        i = ay(x['surah'], x['ayah']); c = AS[i + 1] - AS[i]; seg = x.get('segments')
        if not seg or max(g[1] for g in seg) != c: skip += 1; continue
        for a, b, t0, t1 in seg:
            for k in range(a, b):
                j = (AS[i] + k) * 2; u = (t1 - t0) / max(1, b - a)
                if not buf[j + 1]: buf[j], buf[j + 1] = min(65535, int((t0 + u * (k - a)) / 10)), min(65535, int((t0 + u * (k - a + 1)) / 10))
    open(os.path.join(out, f'timing-{name}.bin'), 'wb').write(struct.pack('<%dH' % len(buf), *buf))
    print(name, 'ayahs without word timing:', skip)

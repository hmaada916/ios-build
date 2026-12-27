"""نصوص تنبيهات الأذان: أحاديث عن الصلاة، وأدعية قبل الأذان، وكلمة عند الإقامة. الناتج adhan.json
الاستخدام: python3 -I build_adhan.py <مجلد المصادر> <mushaf.json> <مجلد Resources>
نفس قاعدة build_extra.py وأدواته: النص ينقص من نسخة الكتاب، ولا شي من الذاكرة. وينشال التشكيل عشان التنبيه ينقرا بنظرة.
"""
import json, os, re, sys
src, mushaf, res = sys.argv[1:4]
head = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build_extra.py')).read().split('def dua(')[0]
sys.argv = ['x', src, mushaf, '/dev/null']; exec(head)
def bare(t):
    t = re.sub('ى(?=[\u064b-\u0652])', 'ي', t); t = re.sub('[\u064b-\u065f\u0670\u0640]', '', t)
    t = re.sub(r'(إلى الله) قال ', r'\1؟ قال: ', t); t = re.sub(r'\. (قالوا|قال) ', r'؟ \1: ' if 'أرأيتم' in t or 'ألا أدلكم' in t else r'. \1 ', t)
    t = t.replace('يا رسول الله؟ قال:', 'يا رسول الله. قال:').replace('درنه شيئا؟ قال:', 'درنه شيئا. قال:').replace('حين يسمع النداء اللهم', 'حين يسمع النداء: اللهم').replace('يسمع المؤذن أشهد', 'يسمع المؤذن: أشهد')
    return re.sub(r'\s+', ' ', t).strip(' .،')
def one(s): return re.sub(r' \((?:صحيح|حسن)[^)]*\)', '', s).split('، و')[0].split(' و')[0]
def h(ref, a, z=None, p=()):
    d = {'t': bare(cut(ref, a, z)), 's': re.sub(r' [\d.]+$', '', one(srcs(ref)))}
    if p: d['p'] = list(p)
    return d
at = [
    h('bukhari 477', 'اذا توضا فاحسن', 'خطيئه'), h('bukhari 645', 'صلاه الجماعه', 'درجه'), h('muslim 233.02', 'الصلوات الخمس', 'بينهن'),
    h('muslim 671', 'احب البلاد', 'مساجدها'), h('bukhari 662', 'من غدا', 'راح'), h('bukhari 527', 'اي العمل', 'وقتها'),
    h('muslim 251.01', 'الا ادلكم', 'الرباط'), h('nasai 3939', 'وجعل قره', 'الصلاه'), h('bukhari 615', 'لو يعلم الناس', 'لاستهموا'),
    h('muslim 482', 'اقرب ما يكون', 'الدعاء'), h('muslim 666', 'من تطهر', 'درجه'), h('muslim 386', 'من قال حين يسمع', 'ذنبه'),
    h('muslim 728.01', 'من صلي اثنتي', 'الجنه'), h('bukhari 624', 'بين كل', 'شاء'), h('abudawud 521', 'لا يرد', 'والاقامه'),
    h('bukhari 528', 'ارايتم', 'الخطايا'), h('bukhari 614', 'من قال حين يسمع', 'القيامه'), h('bukhari 611', 'اذا سمعتم', 'الموذن'),
    h('muslim 223', 'الطهور شطر', 'الايمان'),
    h('bukhari 574', 'من صلي', 'الجنه', (0, 2)), h('muslim 725.01', 'ركعتا الفجر', 'فيها', (0,)), h('muslim 656.01', 'من صلي العشاء', 'الليل كله', (4, 0)),
    h('abudawud 561', 'بشر', 'القيامه', (0, 4)), h('bukhari 555', 'يتعاقبون', 'العصر', (0, 2)), h('muslim 657.02', 'من صلي صلاه', 'الله', (0,)),
]
iq = [h('bukhari 723', 'سووا', 'الصلاه'), h('bukhari 636', 'اذا سمعتم الاقامه', 'فاتموا'), h('abudawud 521', 'لا يرد', 'والاقامه'), h('muslim 482', 'اقرب ما يكون', 'الدعاء')]
# أدعية قبل الأذان: القصيرة من محتوى التطبيق نفسه (موثّقة من قبل)، وأدعية القرآن بالرسم الإملائي
E = json.load(open(os.path.join(res, 'extra.json'))); A = json.load(open(os.path.join(res, 'athkar.json'))); by = {c['id']: c for c in E['cats'] + A['cats']}
pre, seen = [], set()
def put(t, s):
    k = pl(t)[:24]
    if k not in seen: seen.add(k); pre.append({'t': bare(t), 's': s})
for c in ('x-prophet', 'x-hamd', 'x-istighfar'):
    for d in by[c]['i']:
        if d.get('t') and len(bare(d['t'])) < 120: put(d['t'], re.sub(r' [\d.]+$', '', one(d['s'])))
for c in ('h92', 'h34', 'h35', 'h43'):
    for d in by[c]['i']:
        if d.get('t') and len(bare(d['t'])) < 150: put(d['t'].split('(')[0], 'حصن المسلم')
P = M['p'].split('\n'); SN = [s['n'] for s in M['surahs']]
for d in by['x-quran']['i']:
    for r in d['q'][:1]:
        q = r.split(':')
        if len(q) < 2: continue
        su = int(q[0]); f = F[su - 1]
        if len(q) == 3: a0 = f + int(q[1]) - 1; w = q[2].split('-'); ws = P[AS[a0] + int(w[0]) - 1:AS[a0] + int(w[1])]; n = q[1]
        else:
            w = q[1].split('-')
            if w[0] != w[-1]: continue
            a0 = f + int(w[0]) - 1; ws = P[AS[a0]:AS[a0 + 1]]; n = w[0]
        t = ' '.join(ws)
        if len(t) < 95: pre.append({'t': f'﴿{t}﴾', 's': f'{SN[su - 1]} {n}'})
# نوزّع: دعاء من السنة ثم من القرآن، عشان ما تتكرر البداية نفسها
S = [x for x in pre if x['t'][0] != '﴿']; Q = [x for x in pre if x['t'][0] == '﴿']; mix = []
while S or Q:
    if S: mix.append(S.pop(0))
    if Q: mix.append(Q.pop(0))
o = dict(at=at, pre=mix, iq=iq); j = json.dumps(o, ensure_ascii=False, separators=(',', ':')); assert '\ufffd' not in j and not re.search('[\u064b-\u0652]', j)
open(os.path.join(res, 'adhan.json'), 'w').write(j)
for k, l in o.items():
    print('==', k, len(l))
    for x in l: print(' ', len(x['t']), x['t'], '|', x['s'], x.get('p', ''))

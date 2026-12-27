#!/usr/bin/env python3
"""آية وذكر اليوم (للواجهة والودجت). النص ينقص من ملفات التطبيق نفسها، ما ينكتب باليد.
python3 -I Tools/build_daily.py <mushaf.json> <athkar.json> <extra.json> <out>
المقطع: "2:186" آية كاملة، أو "2:286|من كلمة|إلى كلمة" جزء منها (بالإملاء العادي)."""
import json, re, sys
mus, ath, ext = (json.load(open(p)) for p in sys.argv[1:4])
W, P, A = mus['w'].split('\n'), mus['p'].split('\n'), mus['ayahs'] + [len(mus['w'].split('\n'))]
def norm(s):
    s = re.sub('[\u064b-\u065f\u0670\u0640\u06d6-\u06ed]', '', s)
    return re.sub('[أإآٱ]', 'ا', s).replace('ى', 'ي').replace('ة', 'ه').replace('ؤ', 'و').replace('ئ', 'ي').replace('ء', '')
REFS = """2:152
2:186
2:201|ربنا|النار
2:286|لا يكلف|وسعها
3:8
3:173|حسبنا|الوكيل
3:200
6:162
7:23
7:156|ورحمتي|شيء
9:51
9:129|حسبي|العظيم
11:88|وما توفيقي|انيب
12:64|فالله|الراحمين
12:86
13:28
14:7|لئن|لازيدنكم
14:40
14:41
16:128
17:24|رب|صغيرا
17:80
18:10|ربنا|رشدا
20:14
20:114|وقل|علما
21:83|اني|الراحمين
21:87|لا اله|الظالمين
23:118
25:74|ربنا|اماما
26:80
27:62|امن|السوء
28:24|رب|فقير
29:69
33:3
33:41
33:56
39:53
40:44|وافوض|بالعباد
40:60|وقال|لكم
42:19
50:16|ونحن|الوريد
51:56
55:60
57:4|وهو معكم|كنتم
59:22
60:4|ربنا|المصير
65:2|ومن يتق|مخرجا
65:3|ومن يتوكل|حسبه
73:8
87:1
93:5
94:5
94:6
110:3""".split('\n')
def cut(r):
    ref, *ph = r.split('|'); s, a = map(int, ref.split(':')); i = mus['surahs'][s - 1]['f'] + a - 1
    lo, hi = A[i], A[i + 1]
    if ph:
        n = [norm(x) for x in P[lo:hi]]; f, l = norm(ph[0]).split(), norm(ph[1]).split()
        st = next(k for k in range(len(n)) if n[k:k + len(f)] == f)
        en = next(k for k in range(st, len(n)) if n[k:k + len(l)] == l) + len(l)
        lo, hi = lo + st, lo + en
    return {"t": ' '.join(W[lo:hi]).replace('۞', '').strip(), "s": f"{mus['surahs'][s-1]['n']} {a}", "a": i}
ay = [cut(r) for r in REFS]
dh, seen = [], set()
for c in ext['cats'] + ath['cats']:
    if c['id'] in ('x-prophet', 'x-hamd', 'x-istighfar', 'h34', 'h35', 'h129', 'h130', 'h43'):
        for d in c['i']:
            t = d.get('t')
            if t and 18 < len(t) < 150 and norm(t) not in seen and not re.search(r'[:«]|قال', t): seen.add(norm(t)); dh.append({"t": t, "s": (d.get('s') or c['n']) if c['id'].startswith('x-') else 'حصن المسلم'})
json.dump({"ayat": ay, "athkar": dh}, open(sys.argv[4], 'w'), ensure_ascii=False, separators=(',', ':'))
for x in ay + dh: print(x['s'], '|', x['t'])
print(len(ay), len(dh))

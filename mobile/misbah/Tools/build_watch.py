#!/usr/bin/env python3
"""ورد الساعة: أربع أبواب من athkar.json بنصوصها الكاملة (الآيات من المصحف نفسه) ← Watch/watch.json"""
import json
d = json.load(open('Misbah/Resources/athkar.json', encoding='utf-8')); m = json.load(open('Tools/data/mushaf.json', encoding='utf-8')); W = m['w'].split('\n'); A = m['ayahs'] + [len(m['w'].split('\n'))]
ar = lambda n: ''.join('٠١٢٣٤٥٦٧٨٩'[int(c)] for c in str(n))
def verses(ref):
    p = ref.split(':'); s = m['surahs'][int(p[0]) - 1]
    if len(p) == 1: a, b = 1, s['c']
    else: assert len(p) == 2, ref; a, b = map(int, p[1].split('-'))
    return s, [' '.join(W[A[s['f'] + i - 1]:A[s['f'] + i]]) + ' ﴿' + ar(i) + '﴾' for i in range(a, b + 1)], len(p) == 1 and int(p[0]) not in (1, 9)
out = []
for k in ('morning', 'evening', 'h25', 'h28'):
    c = next(c for c in d['cats'] if c['id'] == k); items = []
    for i in c['i']:
        if i.get('t'): items.append({'c': i['c'], 't': i['t']})
        else:
            # كل سورة ذكر لحالها على الشاشة الصغيرة إذا كانت وحدها بالتكرار، ومع بعض إذا تتكرر سوا
            v = [verses(q) for q in i['q']]; items.append({'c': i['c'], 'q': '\n\n'.join('سورة ' + s['n'] + '\n' + ' '.join(x) for s, x, _ in v)})
        if i.get('note'): items[-1]['n'] = i['note']
    out.append({'id': k, 'n': c['n'], 'i': items})
json.dump(out, open('Watch/watch.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':')); print([(c['id'], len(c['i']), max(len(i.get('t') or i['q']) for i in c['i'])) for c in out])

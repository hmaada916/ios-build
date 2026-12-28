#!/usr/bin/env python3
"""الواجهة الإنجليزية: Tools/data/en.json (النص العربي ← ترجمته، و{} مكان المتغيّر) ← Strings/{ar,en}.lproj
ويوقف إذا فيه نص عربي بالكود ملفوف بـ tr( وما له ترجمة.
python3 -I Tools/strings.py
"""
import itertools, json, sys
from pathlib import Path
R = Path(__file__).resolve().parents[1]; sys.path.insert(0, str(R / 'Tools'))
from lits import lits, AR
T = json.load(open(R / 'Tools/data/en.json', encoding='utf-8')); ui, data, info = T['ui'], T['data'], T['info']
miss = []; used = set()
for d in ('Misbah', 'Shared', 'Widget', 'Watch', 'WatchWidget'):
    for f in sorted((R / d).rglob('*.swift')):
        s = f.read_text(encoding='utf-8')
        for a, b, p in lits(s):
            k = '{}'.join(p[::2])
            if s[:a].endswith('tr(') and AR.search(k):
                used.add(k)
                if k not in ui: miss.append((f.name, s.count('\n', 0, a) + 1, k))
if miss: sys.exit('بدون ترجمة:\n' + '\n'.join(f'{f}:{l} {k}' for f, l, k in miss))
esc = lambda x: x.replace('"', '\\"')
def ink(v):
    """الفاصلة العليا الصحيحة: ‘ للعين و’ للباقي"""
    for w in ("rak'ah", "Jumu'ah", "Sa'i", "sa'i", "I'tikaf", "Qawa'id", "Mash'ar", "Sa'id", "Ka'bah"): v = v.replace(w, w.replace("'", '‘'))
    return v.replace(" sa'", ' sa‘').replace("'", '’')
out = []
for k, v in ui.items():
    n = k.count('{}'); assert v.count('{}') == n, k
    if n == 0: out.append((k, ink(v))); continue
    # ما نعرف من هنا نوع كل متغيّر، فنكتب كل الاحتمالات: نص أو عدد
    for c in itertools.product(('%@', '%lld'), repeat=n):
        def fill(x):
            o = x.replace('%', '%%').split('{}'); return o[0] + ''.join(a + b for a, b in zip(c, o[1:]))
        out.append((fill(k), fill(ink(v))))
en = R / 'Strings/en.lproj'; ar = R / 'Strings/ar.lproj'
(en / 'Localizable.strings').write_text('/* يولّده Tools/strings.py */\n' + ''.join(f'"{esc(k)}" = "{esc(v)}";\n' for k, v in out), encoding='utf-8')
(en / 'Data.strings').write_text(''.join(f'"{esc(k)}" = "{esc(ink(v))}";\n' for k, v in data.items()), encoding='utf-8')
(ar / 'Localizable.strings').write_text('/* النص العربي بالكود هو نفسه المفتاح */\n"تمام" = "تمام";\n', encoding='utf-8')
(ar / 'Data.strings').write_text('"تمام" = "تمام";\n', encoding='utf-8')
for d, i in ((ar, 0), (en, 1)):
    (d / 'InfoPlist.strings').write_text(''.join(f'"{esc(k)}" = "{esc(v[i])}";\n' for k, v in info['InfoPlist'].items()), encoding='utf-8')
    (d / 'AppShortcuts.strings').write_text(''.join(f'"{k}" = "{v if i else k}";\n' for k, v in info['AppShortcuts'].items()), encoding='utf-8')
print('تمام', len(ui), 'نص،', len(data), 'بيانات،', len(out), 'سطر. ما انستخدم:', len([k for k in ui if k not in used]))

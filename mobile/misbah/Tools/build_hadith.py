#!/usr/bin/env python3
"""الأحاديث: الأربعون النووية والأربعون القدسية ورياض الصالحين كما هي في المصدر (AhmedBaset/hadith-json عن sunnah.com).
هنا تنظيف مسافات وعلامات بس، بدون أي تغيير بالكلام. python3 -I Tools/build_hadith.py <مجلد المصدر> Misbah/Resources"""
import json, re, sys
src, out = sys.argv[1:3]
SALLA = re.compile(r'(صَلَّى|صلى)\s*(اللَّهُ|اللهُ|الله|اللَّه)\s*(عَلَيْهِ|عليه)\s*(وَسَلَّمَ|وَ سَلَّمَ|و\s*سلم|وسلم)')
def clean(t):
    t = re.sub('[\u200b-\u200f\u202a-\u202e\u2066-\u2069\ufeff]', '', t).replace('\u0640', '').replace('\r', '')
    t = t.replace('رسول الله r ', 'رسول الله ﷺ '); t = SALLA.sub('ﷺ', t); t = re.sub(r'ﷺ(?:\s*ى?\s*(?:الله عليه وسلم|ﷺ))+', 'ﷺ', t); t = re.sub(r'،\s*ﷺ', ' ﷺ', t); t = re.sub(r'[”“"]', '"', t)
    t = re.sub(r'\(\s*\(+\s*', '(', t); t = re.sub(r'\s*\)\s*\)+', ')', t)          # ((رواه مسلم)) ← (رواه مسلم)
    t = re.sub(r'[ \t\u00a0]+', ' ', t); t = re.sub(r' *\n+ *', '\n', t); t = re.sub(r'\s+([.،؛:؟!)])', r'\1', t); t = re.sub(r'\(\s+', '(', t)
    t = re.sub(r'\)\s*[.\s]*\.', ').', t); t = re.sub(r'\.(\s*\.)+$', '.', t)
    # علامة التنصيص تلزق بكلامها: الفتح قبل الكلمة والقفل بعدها
    o, inside = [], False
    parts = t.split('"')
    if len(parts) % 2 == 1:
        s = parts[0]
        for i, p in enumerate(parts[1:]):
            if i % 2 == 0: s = s.rstrip(' \n') + ' «' + p.strip()
            else: s += '»' + (p if p[:1] in ' \n.،؛:؟!)' or not p else ' ' + p)
        t = s
    t = t.strip().strip('\n')
    t = re.sub(r'\.(\s*[،.])+$', '.', t); t = re.sub(r'(?<=\S)\s*،$', '.', t)              # «.،» آخر الحديث: فاصلة زايدة من المصدر
    return re.sub(r'([.،؛:])\s*،(?=\s|$)', r'\1', t) if '.،' in t else t
RIY = {0: 'المقدمات', 1: 'الأدب', 2: 'أدب الطعام', 3: 'اللباس', 4: 'آداب النوم', 5: 'السلام', 6: 'عيادة المريض والجنائز', 7: 'آداب السفر', 8: 'الفضائل', 9: 'الاعتكاف', 10: 'الحج', 11: 'الجهاد', 12: 'العلم', 13: 'حمد الله وشكره', 14: 'الصلاة على النبي ﷺ', 15: 'الأذكار', 16: 'الدعوات', 17: 'الأمور المنهي عنها', 18: 'المنثورات والملح', 19: 'الاستغفار'}
def load(n): return json.load(open(f'{src}/{n}.json', encoding='utf-8'))
books = []
for bid, name, f in (('nawawi', 'الأربعون النووية', 'nawawi40'), ('qudsi', 'الأربعون القدسية', 'qudsi40')):
    d = load(f); books.append(dict(id=bid, n=name, num=True, ch=[dict(n='', i=[clean(h['arabic']) for h in d['hadiths']])]))
d = load('riyad_assalihin'); by = {}
for h in d['hadiths']:
    t = clean(h['arabic'])
    if len(t) > 24: by.setdefault(h['chapterId'], []).append(t)
books.append(dict(id='riyad', n='رياض الصالحين', num=False, ch=[dict(n=RIY[c], i=by[c]) for c in sorted(by)]))
json.dump(books, open(f'{out}/hadith.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
n = [len(c['i']) for b in books for c in b['ch']]; print('تمام', len(books), sum(n), n)

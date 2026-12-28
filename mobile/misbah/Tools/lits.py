"""يطلع كل نص عربي بالكود: (ملف، سطر، اللي قبله، النص، تعابير الإدراج). يستخدمه strings.py"""
import re
from pathlib import Path
AR = re.compile('[\u0621-\u064a]')
def lits(src):
    """يمشي على الكود حرف حرف ويرجع (بداية، نهاية، قطع) لكل نص، ومن ضمنها اللي داخل \\( )"""
    out = []; n = len(src)
    def code(i, stop):                          # كود عادي لين يقفل القوس
        depth = 0
        while i < n:
            c = src[i]
            if src.startswith('//', i): i = src.find('\n', i); i = n if i < 0 else i; continue
            if src.startswith('/*', i): i = src.index('*/', i) + 2; continue
            if c == '"': i = string(i); continue
            if stop:
                if c == '(': depth += 1
                elif c == ')':
                    if depth == 0: return i
                    depth -= 1
            i += 1
        return i
    def string(i):
        a = i; tri = src.startswith('"""', i); i += 3 if tri else 1; parts = []; buf = ''
        while i < n:
            if tri and src.startswith('"""', i): i += 3; break
            if not tri and src[i] == '"': i += 1; break
            if src[i] == '\\':
                if src[i + 1] == '(':
                    e = code(i + 2, True); parts += [buf, src[i + 2:e]]; buf = ''; i = e + 1; continue
                buf += src[i:i + 2]; i += 2; continue
            buf += src[i]; i += 1
        parts.append(buf); out.append((a, i, parts)); return i
    code(0, False); return out
def scan(files):
    for f in files:
        s = Path(f).read_text(encoding='utf-8')
        for a, b, p in lits(s):
            if any(AR.search(x) for x in p[::2]): yield str(f), s.count('\n', 0, a) + 1, s[max(0, s.rfind('\n', 0, a) + 1):a], p, a, b, s

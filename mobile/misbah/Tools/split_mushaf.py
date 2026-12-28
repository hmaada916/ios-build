"""يقسم mushaf.json لملفين: فهرس صغير ينقرا أول ما ينفتح التطبيق، ونص ينقرا وقت الحاجة. ويتأكد إنه يرجع نفسه.
python3 -I Tools/split_mushaf.py
"""
import json
from pathlib import Path
R = Path(__file__).resolve().parents[1]; out = R / "Misbah/Resources/Quran"
d = json.load(open(R / "Tools/data/mushaf.json", encoding="utf-8"))
for k in ("w", "p"): assert "\0" not in d[k]
index = {k: d[k] for k in ("pages", "ayahs", "juz", "rub", "sajda", "surahs")}
names = json.load(open(R / "Tools/data/surah-en.json", encoding="utf-8")); index["surahs"] = [dict(s, e=n) for s, n in zip(d["surahs"], names, strict=True)]
json.dump(index, open(out / "mushaf-index.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
(out / "mushaf-text.txt").write_text("\0".join([d["w"], d["p"], "\n".join(d["kinds"]), "\n".join(map(str, d["lines"]))]), encoding="utf-8")
w, p, k, l = (out / "mushaf-text.txt").read_text(encoding="utf-8").split("\0")
assert (w, p, k.split("\n"), list(map(int, l.split("\n")))) == (d["w"], d["p"], d["kinds"], d["lines"]) and len(w.split("\n")) == len(p.split("\n")) == 77432 and len(k.split("\n")) == 604
print("تمام", (out / "mushaf-index.json").stat().st_size, (out / "mushaf-text.txt").stat().st_size)

"""صوتين للتسميع: slip وقفة عند غلط (خرزتين تنزل)، وright كمّل (خرزتين تطلع). زجاج مرسوم بالرياضيات"""
import pathlib, sys, wave
import numpy as np
R = 44100
def bead(f, n, decay, soft=1.0):
    t = np.arange(n) / R; o = np.zeros(n)
    for k, a, d in ((1, 1, 1), (2.32, .42 * soft, 1.9), (4.25, .2 * soft, 3.1), (6.63, .1 * soft, 4.6)):   # نسب اهتزاز كرة زجاج
        o += a * np.sin(2 * np.pi * f * k * t) * np.exp(-t * decay * d)
    click = np.random.default_rng(7).normal(size=n) * np.exp(-t * 900) * .16 * soft
    return (o + click) * np.minimum(1, t * R / 60)
def write(name, notes, length):
    n = int(length * R); o = np.zeros(n)
    for at, f, g, d, s in notes:
        i = int(at * R); o[i:] += g * bead(f, n - i, d, s)
    o *= np.minimum(1, (n - np.arange(n)) / (R * .05)); o = np.tanh(o / np.abs(o).max() * 1.1); o = o / np.abs(o).max() * .86
    p = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).parent.parent / "Misbah/Resources") / name
    with wave.open(str(p), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((o * 32767).astype("<i2").tobytes())
    print(p.name, n / R, "s")
write("slip.wav", ((0, 587, 1, 17, .8), (.13, 440, 1.1, 13, .8)), .46)
write("right.wav", ((0, 880, .8, 15, .6), (.085, 1318, 1, 11, .5)), .42)

#!/usr/bin/env python3
"""Процедурная музыка и звуки Bay Harbor Butcher (numpy -> WAV -> OGG через ffmpeg)."""
import os, subprocess, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets", "audio")
rng = np.random.default_rng(7)

def write(name, x, ogg=True):
    os.makedirs(OUT, exist_ok=True)
    x = np.clip(x, -1, 1)
    wav = os.path.join(OUT, name + ".wav")
    with wave.open(wav, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32000).astype(np.int16).tobytes())
    if ogg:
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")], check=True)
        os.remove(wav)

def t(sec): return np.arange(int(sec * SR)) / SR
def note(n): return 440.0 * 2 ** ((n - 69) / 12)
def env(n, a=0.01, d=0.2, s=0.6, r=0.2):
    e = np.ones(n) * s; A = int(a * SR); D = int(d * SR); Rr = int(r * SR)
    A = min(A, n); e[:A] = np.linspace(0, 1, A)
    D = min(D, n - A); e[A:A + D] = np.linspace(1, s, D)
    if Rr < n: e[-Rr:] *= np.linspace(1, 0, Rr)
    return e
def saw(f, tt): return 2 * ((tt * f) % 1) - 1
def sq(f, tt, duty=0.5): return np.where((tt * f) % 1 < duty, 1.0, -1.0)
def tri(f, tt): return 2 * np.abs(2 * ((tt * f) % 1) - 1) - 1
def lp(x, k):
    y = np.zeros_like(x); a = 0.0
    for i in range(len(x)): a += k * (x[i] - a); y[i] = a
    return y
def lp_fast(x, cutoff):
    # однополюсный ФНЧ через свёртку экспонентой (быстро)
    k = np.exp(-2 * np.pi * cutoff / SR)
    n = int(SR * 0.02); h = (1 - k) * k ** np.arange(n)
    return np.convolve(x, h)[:len(x)]
def pluck(f, dur, damp=0.996):
    n = int(dur * SR); N = max(2, int(SR / f))
    buf = rng.uniform(-1, 1, N); out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % N]
        buf[i % N] = damp * 0.5 * (buf[i % N] + buf[(i + 1) % N])
    return out
def reverb(x, mix=0.3):
    y = x.copy()
    for d, g in [(0.031, 0.5), (0.047, 0.4), (0.071, 0.33), (0.113, 0.25), (0.173, 0.18), (0.251, 0.12)]:
        k = int(d * SR); y[k:] += x[:-k] * g
    return x * (1 - mix) + y * mix

def place(buf, x, start):
    s = int(start * SR); e = min(len(buf), s + len(x)); buf[s:e] += x[:e - s]

# ---------------------------------------------------------------- музыка
def track_city():
    bpm = 96; beat = 60 / bpm; bars = 16; L = bars * 4 * beat
    buf = np.zeros(int(L * SR))
    prog = [(45, [57, 60, 64]), (41, [53, 57, 60]), (43, [55, 59, 62]), (40, [52, 55, 59])]  # Am F G Em
    for bar in range(bars):
        root, ch = prog[(bar // 2) % 4]
        t0 = bar * 4 * beat
        # пэд
        tt = t(4 * beat)
        pad = sum(saw(note(n), tt) + saw(note(n) * 1.004, tt) for n in ch) / 6
        pad = lp_fast(pad, 900) * env(len(tt), 0.4, 0.5, 0.8, 0.6) * 0.16
        place(buf, pad, t0)
        # бас восьмыми
        for i in range(8):
            tt = t(beat / 2)
            b = (sq(note(root - 12), tt, 0.3) * 0.5 + tri(note(root - 12), tt)) * env(len(tt), 0.005, 0.15, 0.4, 0.05) * 0.22
            place(buf, lp_fast(b, 500), t0 + i * beat / 2)
        # арпеджио (латинская гитара-пиццикато)
        if bar >= 4:
            pat = [0, 1, 2, 1, 2, 0, 2, 1]
            for i, k in enumerate(pat):
                if (bar + i) % 3 == 2 and i % 2: continue
                p = pluck(note(ch[k] + 12), beat * 0.6, 0.994) * 0.16
                place(buf, p, t0 + i * beat / 2 + 0.01)
        # барабаны
        for i in range(4):
            kt = t(0.25); kick = np.sin(2 * np.pi * (50 + 90 * np.exp(-kt * 30)) * kt) * np.exp(-kt * 12) * 0.5
            if i in (0, 2): place(buf, kick, t0 + i * beat)
            if i in (1, 3):
                st = t(0.2); sn = rng.uniform(-1, 1, len(st)) * np.exp(-st * 22) * 0.18
                place(buf, lp_fast(sn, 3500), t0 + i * beat)
            for h in range(2):
                ht = t(0.05); hh = rng.uniform(-1, 1, len(ht)) * np.exp(-ht * 90) * 0.05
                place(buf, hh - lp_fast(hh, 6000), t0 + i * beat + h * beat / 2)
    return reverb(buf, 0.35) * 0.9

def track_tension():
    L = 24.0; tt = t(L)
    drone = (saw(note(33), tt) + saw(note(33) * 1.006, tt) + 0.5 * saw(note(40), tt)) / 3
    drone = lp_fast(drone, 300) * 0.3 * (0.8 + 0.2 * np.sin(tt * 0.5))
    buf = drone.copy()
    beat = 60 / 62
    for i in range(int(L / beat)):
        ht = t(0.35)
        hb = np.sin(2 * np.pi * 52 * ht) * np.exp(-ht * 18) * 0.5
        place(buf, hb, i * beat); place(buf, hb * 0.6, i * beat + 0.24)
    for i in range(6):
        ft = t(3.0); f = note(76 + [0, 1, -2, 3, 1, 6][i])
        high = np.sin(2 * np.pi * f * ft) * env(len(ft), 1.0, 0.5, 0.7, 1.2) * 0.04
        place(buf, high, i * 4.0 + 0.5)
    return reverb(buf, 0.4)

def track_ritual():
    L = 32.0; tt = t(L)
    a = (np.sin(2 * np.pi * note(38) * tt) + np.sin(2 * np.pi * note(38) * 1.5 * tt) * 0.4) * 0.22
    b = lp_fast(saw(note(50), tt) + saw(note(50) * 1.012, tt), 400) * 0.08 * (0.6 + 0.4 * np.sin(tt * 0.7))
    buf = a + b
    for i in range(16):
        bt = t(2.0); f = note([62, 63, 65, 63, 61, 62, 58, 57][i % 8] + 12)
        bell = (np.sin(2 * np.pi * f * bt) + 0.3 * np.sin(2 * np.pi * f * 2.76 * bt)) * np.exp(-bt * 2.5) * 0.08
        place(buf, bell, i * 2.0)
    return reverb(buf, 0.5)

def track_title():
    bpm = 80; beat = 60 / bpm; L = 16 * 4 * beat / 2
    buf = np.zeros(int(L * SR))
    mel = [69, 72, 76, 74, 72, 69, 71, 68, 69, 72, 76, 79, 77, 76, 74, 76]
    for i, n in enumerate(mel):
        p = pluck(note(n), beat * 1.4, 0.995) * 0.26
        place(buf, p, i * beat / 2 * 2 * 0.5 + i * beat * 0.5)
    tt = t(L)
    pad = lp_fast(saw(note(45), tt) + saw(note(52), tt) + saw(note(45) * 1.005, tt), 500) * 0.06
    buf[:len(pad)] += pad
    for i in range(int(L / beat)):
        kt = t(0.3); kick = np.sin(2 * np.pi * (45 + 60 * np.exp(-kt * 25)) * kt) * np.exp(-kt * 10) * 0.25
        if i % 2 == 0: place(buf, kick, i * beat)
    return reverb(buf, 0.45)

# ---------------------------------------------------------------- звуки
def sfx():
    out = {}
    tt = t(0.07); out["step"] = lp_fast(rng.uniform(-1, 1, len(tt)), 900) * np.exp(-tt * 60) * 0.5
    tt = t(0.4); out["door"] = (lp_fast(rng.uniform(-1, 1, len(tt)), 400) * np.exp(-tt * 9) + np.sin(2 * np.pi * 90 * tt) * np.exp(-tt * 14) * 0.6) * 0.6
    tt = t(0.05); out["click"] = np.sin(2 * np.pi * 1400 * tt) * np.exp(-tt * 120) * 0.4
    tt = t(0.03); out["blip"] = sq(880, tt, 0.5) * np.exp(-tt * 80) * 0.12
    tt = t(0.6); out["inject"] = (rng.uniform(-1, 1, len(tt)) * np.exp(-tt * 6) * 0.15 + np.sin(2 * np.pi * (900 - 600 * tt) * tt) * 0.08 * np.exp(-tt * 3))
    tt = t(0.5)
    out["stab"] = lp_fast(rng.uniform(-1, 1, len(tt)), 700) * np.exp(-tt * 10) * 0.9 + np.sin(2 * np.pi * 70 * tt) * np.exp(-tt * 12) * 0.6
    tt = t(0.6)
    cut = lp_fast(rng.uniform(-1, 1, len(tt)), 1800) * (0.5 + 0.5 * np.sin(2 * np.pi * 14 * tt)) * np.exp(-tt * 3) * 0.6
    out["cut"] = cut
    tt = t(0.9); out["splash"] = lp_fast(rng.uniform(-1, 1, len(tt)), 1500) * np.exp(-tt * 4) * 0.7 + np.sin(2 * np.pi * (200 - 120 * tt) * tt) * np.exp(-tt * 6) * 0.4
    tt = t(0.45)
    hb = np.sin(2 * np.pi * 50 * tt) * np.exp(-tt * 16); hb2 = np.zeros_like(hb); k = int(0.2 * SR); hb2[k:] = hb[:-k] * 0.7
    out["heartbeat"] = (hb + hb2) * 0.8
    tt = t(0.04); out["tick"] = rng.uniform(-1, 1, len(tt)) * np.exp(-tt * 150) * 0.4 + np.sin(2 * np.pi * 2500 * tt) * np.exp(-tt * 200) * 0.2
    tt = t(0.3); out["unlock"] = np.concatenate([out["tick"], np.zeros(800), out["tick"] * 1.3, (np.sin(2 * np.pi * 300 * tt) * np.exp(-tt * 20) * 0.5)])
    ring = np.zeros(int(SR * 1.4))
    for i in range(2):
        rt = t(0.45); r = (sq(1300, rt, 0.5) * 0.5 + sq(1600, rt, 0.5) * 0.5) * (0.5 + 0.5 * sq(25, rt)) * 0.12
        place(ring, r, i * 0.6)
    out["phone"] = ring
    tt = t(0.25); out["camera"] = np.concatenate([rng.uniform(-1, 1, 500) * 0.4, np.zeros(1500), rng.uniform(-1, 1, len(tt)) * np.exp(-tt * 30) * 0.3])
    tt = t(1.2); out["sting"] = (saw(note(40), tt) + saw(note(41), tt) + saw(note(46), tt)) / 3 * env(len(tt), 0.005, 0.3, 0.5, 0.6) * 0.4
    tt = t(0.8); out["alert"] = (sq(note(76), tt[: len(tt) // 2], 0.5).tolist() + sq(note(72), tt[: len(tt) // 2], 0.5).tolist())
    out["alert"] = np.array(out["alert"]) * 0.12 * env(len(out["alert"]), 0.005, 0.1, 0.8, 0.1)
    tt = t(1.5); out["engine"] = lp_fast(saw(45 + 5 * np.sin(tt * 3), tt) + rng.uniform(-0.3, 0.3, len(tt)), 300) * 0.35 * env(len(tt), 0.2, 0.2, 0.9, 0.3)
    tt = t(0.6); out["plastic"] = lp_fast(rng.uniform(-1, 1, len(tt)), 5000) * (0.3 + 0.7 * np.abs(np.sin(2 * np.pi * 9 * tt))) * np.exp(-tt * 2) * 0.35
    tt = t(0.12); out["punch"] = lp_fast(rng.uniform(-1, 1, len(tt)), 900) * np.exp(-tt * 30) * 0.9
    tt = t(2.0); out["whisper"] = lp_fast(rng.uniform(-1, 1, len(tt)), 2500) * env(len(tt), 0.6, 0.3, 0.6, 0.8) * 0.12 * (0.6 + 0.4 * np.sin(2 * np.pi * 3 * tt))
    return out

def bandnoise(n, lo, hi):
    x = rng.uniform(-1, 1, n)
    return lp_fast(x, hi) - lp_fast(x, lo)

def loopify(x, fade=0.5):
    f = int(fade * SR); y = x[:-f].copy(); y[:f] = y[:f] * np.linspace(0, 1, f) + x[-f:] * np.linspace(1, 0, f)
    return y

def ambience():
    out = {}
    L = 32.0; n = int(L * SR); tt = t(L)
    # день: поток машин, проезды, гудки, птицы
    base = lp_fast(np.cumsum(rng.uniform(-1, 1, n)) * 0.002, 400) * 2.0
    base = base - np.mean(base)
    day = base * 0.25 + bandnoise(n, 100, 700) * 0.06
    for i in range(14):
        st = rng.uniform(0, L - 4); d = rng.uniform(2.0, 3.5); pt = t(d)
        car = bandnoise(len(pt), 80, rng.uniform(500, 1200)) * np.sin(np.pi * pt / d) ** 2 * rng.uniform(0.15, 0.35)
        place(day, car, st)
    for i in range(3):
        ht = t(0.35); horn = (sq(rng.uniform(380, 460), ht, 0.5) * 0.5 + sq(rng.uniform(480, 520), ht, 0.5) * 0.5) * env(len(ht), 0.01, 0.05, 0.8, 0.05) * 0.035
        place(day, lp_fast(horn, 2000), rng.uniform(1, L - 2))
    for i in range(10):
        bt = t(0.12); f0 = rng.uniform(2500, 4200)
        bird = np.sin(2 * np.pi * (f0 + 900 * np.sin(bt * 60)) * bt) * np.exp(-bt * 25) * 0.02
        place(day, bird, rng.uniform(0, L - 1))
    out["amb_day"] = loopify(day)
    # ночь: цикады, далёкий гул, сирена
    night = lp_fast(np.cumsum(rng.uniform(-1, 1, n)) * 0.002, 250) * 0.8
    night = (night - np.mean(night)) * 0.5
    chirp = np.sin(2 * np.pi * 4300 * tt) * (0.5 + 0.5 * sq(32, tt, 0.4)) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.7 * tt)) * 0.012
    chirp2 = np.sin(2 * np.pi * 5100 * tt) * (0.5 + 0.5 * sq(27, tt, 0.35)) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.43 * tt + 1)) * 0.009
    night += chirp + chirp2
    st = t(6.0); siren = np.sin(2 * np.pi * (650 + 250 * np.sin(2 * np.pi * 0.5 * st)) * st) * np.sin(np.pi * st / 6.0) ** 2 * 0.02
    place(night, lp_fast(siren, 1500), 14.0)
    out["amb_night"] = loopify(night)
    # волны
    L2 = 24.0; n2 = int(L2 * SR); tt2 = t(L2)
    waves = bandnoise(n2, 150, 2500) * (0.35 + 0.65 * (0.5 + 0.5 * np.sin(2 * np.pi * tt2 / 6.0)) ** 3) * 0.3
    out["amb_waves"] = loopify(waves)
    # комната: гул кондиционера
    L3 = 12.0; tt3 = t(L3)
    room = bandnoise(len(tt3), 60, 400) * 0.08 + np.sin(2 * np.pi * 60 * tt3) * 0.012
    out["amb_room"] = loopify(room)
    # бар: гомон, звон стаканов
    L4 = 24.0; n4 = int(L4 * SR); tt4 = t(L4)
    bar = np.zeros(n4)
    for i in range(7):
        v = bandnoise(n4, 250, 1600) * (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(0.6, 2.3) * tt4 + rng.uniform(0, 6))) ** 2
        bar += v * 0.05
    for i in range(9):
        ct = t(0.4); f0 = rng.uniform(2500, 4000)
        clink = (np.sin(2 * np.pi * f0 * ct) + 0.5 * np.sin(2 * np.pi * f0 * 2.7 * ct)) * np.exp(-ct * 14) * 0.03
        place(bar, clink, rng.uniform(0, L4 - 1))
    out["amb_bar"] = loopify(bar)
    return out

def main():
    for k, v in sfx().items(): write("sfx_" + k, np.asarray(v, dtype=float), ogg=False)
    tt = t(0.5); write("sfx_horn", (sq(410, tt, 0.5) * 0.5 + sq(495, tt, 0.5) * 0.5) * env(len(tt), 0.01, 0.05, 0.8, 0.08) * 0.25, ogg=False)
    for k, v in ambience().items(): write(k, v)
    main_extra()
    print("ok")


# ---------------------------------------------------------------- звуки v1.31: поверхности шагов и инструменты
def sfx_extra():
    r = np.random.default_rng(31)
    def bn(n, lo, hi):
        x = r.uniform(-1, 1, n); return lp_fast(x, hi) - lp_fast(x, lo)
    out = {}
    tt = t(0.09); out["step_wood"] = (lp_fast(r.uniform(-1, 1, len(tt)), 600) * 0.5 + np.sin(2 * np.pi * 140 * tt) * 0.35) * np.exp(-tt * 45)
    tt = t(0.11); out["step_grass"] = bn(len(tt), 1500, 6000) * np.exp(-tt * 30) * 0.9
    tt = t(0.12); out["step_plastic"] = bn(len(tt), 2000, 9000) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 70 * tt))) * np.exp(-tt * 22) * 1.1
    tt = t(0.12); out["step_metal"] = (lp_fast(r.uniform(-1, 1, len(tt)), 1200) * 0.4 + np.sin(2 * np.pi * 820 * tt) * 0.12 + np.sin(2 * np.pi * 1310 * tt) * 0.06) * np.exp(-tt * 35)
    tt = t(0.32); out["saw"] = bn(len(tt), 700, 4200) * (0.35 + 0.65 * ((tt * 12) % 1)) * np.sin(np.pi * tt / 0.32) * 0.9
    tt = t(0.5); out["chop"] = np.concatenate([bn(int(0.02 * SR), 2000, 8000) * 0.6, (lp_fast(r.uniform(-1, 1, len(tt)), 500) * 0.9 + np.sin(2 * np.pi * (90 - 40 * tt) * tt) * 0.7) * np.exp(-tt * 11)])
    tt = t(0.25); out["scrub"] = lp_fast(r.uniform(-1, 1, len(tt)), 1600) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * tt)) * np.sin(np.pi * tt / 0.25) * 0.5
    tt = t(0.6); g = np.zeros(len(tt))
    for i in range(40):
        k = int(r.uniform(0, len(tt) - 200)); g[k:k + 60] += r.uniform(-1, 1, 60) * np.exp(-np.arange(60) / 12) * r.uniform(0.2, 0.6)
    out["pour"] = lp_fast(g, 6000) * 0.5
    d = np.zeros(int(SR * 1.2))
    for i in range(6):
        ct = t(0.02); place(d, r.uniform(-1, 1, len(ct)) * np.exp(-ct * 200) * 0.5 + np.sin(2 * np.pi * 1800 * ct) * np.exp(-ct * 250) * 0.3, 0.1 + i * 0.09)
    rt = t(0.4); place(d, np.sin(2 * np.pi * 420 * rt) * env(len(rt), 0.01, 0.05, 0.6, 0.1) * 0.1, 0.8)
    out["dial"] = d
    tt = t(0.22); out["paper"] = bn(len(tt), 1200, 7000) * np.sin(np.pi * tt / 0.22) ** 2 * 0.45
    return out

def amb_extra():
    """v1.36: фоны для локаций, у которых их не было."""
    r = np.random.default_rng(36)
    L = 24.0; n = int(L * SR); tt = t(L)
    def bn(m, lo, hi):
        x = r.uniform(-1, 1, m); return lp_fast(x, hi) - lp_fast(x, lo)
    out = {}
    # лаборатория: гул ламп 120 Гц, вентиляторы компьютеров, клавиатура, далёкий телефон, писк приборов
    lab = np.sin(2 * np.pi * 120 * tt) * 0.012 + np.sin(2 * np.pi * 240 * tt) * 0.006 + bn(n, 200, 900) * 0.05
    for i in range(10):
        st = r.uniform(0, L - 3); kt = t(r.uniform(0.6, 1.6)); typing = np.zeros(len(kt))
        for j in range(int(len(kt) / SR * 9)):
            k = int(r.uniform(0, len(kt) - 300)); typing[k:k + 200] += r.uniform(-1, 1, 200) * np.exp(-np.arange(200) / 30) * 0.08
        place(lab, lp_fast(typing, 4000), st)
    for i in range(4):
        bt = t(0.12); place(lab, np.sin(2 * np.pi * 1760 * bt) * np.exp(-bt * 10) * 0.025, r.uniform(0, L - 1))
    ring = np.zeros(int(SR * 2.2))
    for i in range(2):
        rt = t(0.4); place(ring, (sq(1300, rt, 0.5) * 0.5 + sq(1600, rt, 0.5) * 0.5) * (0.5 + 0.5 * sq(25, rt)) * 0.012, i * 0.9)
    place(lab, lp_fast(ring, 1500), 11.0)
    out["amb_lab"] = loopify(lab)
    # мойка: шипение воды под давлением волнами, компрессор, капли, далёкое радио с латиной
    wash = bn(n, 800, 6000) * (0.15 + 0.12 * (np.sin(2 * np.pi * 0.08 * tt) > 0)) + lp_fast(saw(48, tt), 300) * 0.05
    for i in range(40):
        dt = t(0.05); place(wash, np.sin(2 * np.pi * r.uniform(900, 1800) * dt) * np.exp(-dt * 90) * 0.05, r.uniform(0, L - 0.1))
    radio = np.zeros(n); beat = 60 / 110
    for i in range(int(L / beat)):
        place(radio, pluck(note([57, 60, 64, 62][i % 4]), beat * 0.9, 0.99) * 0.05, i * beat)
    wash += lp_fast(radio, 1800) - lp_fast(radio, 300)
    out["amb_carwash"] = loopify(wash)
    # дом: холодильник, часы, кондиционер
    house = np.sin(2 * np.pi * 55 * tt) * 0.02 * (0.7 + 0.3 * np.sin(2 * np.pi * 0.05 * tt)) + bn(n, 150, 700) * 0.03
    for i in range(int(L)):
        ct = t(0.03); place(house, r.uniform(-1, 1, len(ct)) * np.exp(-ct * 200) * 0.06 + np.sin(2 * np.pi * 3000 * ct) * np.exp(-ct * 300) * 0.03, i + 0.5)
    out["amb_house"] = loopify(house)
    # заброшка: ветер в щелях, скрипы, капли, крысы
    wind = bn(n, 200, 1400) * (0.12 + 0.1 * np.sin(2 * np.pi * 0.11 * tt) ** 2)
    whistle = np.sin(2 * np.pi * (620 + 40 * np.sin(2 * np.pi * 0.3 * tt)) * tt) * 0.008 * (np.sin(2 * np.pi * 0.07 * tt) > 0.3)
    ab = wind + whistle
    for i in range(6):
        ct = t(0.5); place(ab, np.sin(2 * np.pi * (180 + 80 * ct) * ct) * (0.5 + 0.5 * sq(30, ct)) * np.sin(np.pi * ct / 0.5) * 0.03, r.uniform(0, L - 1))
    for i in range(22):
        dt = t(0.06); place(ab, np.sin(2 * np.pi * r.uniform(700, 1100) * dt) * np.exp(-dt * 70) * 0.04, r.uniform(0, L - 0.1))
    for i in range(3):
        st_ = r.uniform(0, L - 1)
        for j in range(3):
            qt = t(0.07); place(ab, np.sin(2 * np.pi * (3800 + 600 * np.sin(qt * 90)) * qt) * np.exp(-qt * 30) * 0.015, st_ + j * 0.12)
    out["amb_abandoned"] = loopify(ab)
    return out


def sfx_ui():
    r = np.random.default_rng(41)
    def bn(n, lo, hi):
        x = r.uniform(-1, 1, n); return lp_fast(x, hi) - lp_fast(x, lo)
    out = {}
    tt = t(0.035); out["ui_move"] = (np.sin(2 * np.pi * 1450 * tt) * 0.25 + bn(len(tt), 3000, 8000) * 0.15) * np.exp(-tt * 120)
    tt = t(0.2); out["ui_open"] = bn(len(tt), 500, 4500) * np.sin(np.pi * tt / 0.2) ** 1.5 * 0.35 + np.sin(2 * np.pi * (300 + 500 * tt) * tt) * np.exp(-tt * 18) * 0.12
    tt = t(0.16); out["ui_close"] = bn(len(tt), 300, 2500) * np.sin(np.pi * tt / 0.16) ** 1.5 * 0.3 + np.sin(2 * np.pi * (520 - 600 * tt) * tt) * np.exp(-tt * 22) * 0.1
    # стинг опасности: низкий удар + диссонанс (малая секунда) + шипение
    tt = t(1.6)
    hit = lp_fast(r.uniform(-1, 1, len(tt)), 220) * np.exp(-tt * 6) * 1.2 + np.sin(2 * np.pi * 55 * tt) * np.exp(-tt * 3) * 0.6
    cl = sum(saw(f, tt) * 0.12 for f in (note(58), note(59), note(65))) * env(len(tt), 0.02, 0.4, 0.5, 0.8)
    out["danger"] = reverb(hit + lp_fast(cl, 1800), 0.35) * 0.8
    # рация патруля: шипение со всплесками + щелчки
    tt = t(0.9)
    sq_ = bn(len(tt), 1200, 3500) * (0.3 + 0.7 * (np.sin(2 * np.pi * 7 * tt) > 0.2)) * 0.35
    sq_[:300] += r.uniform(-1, 1, 300) * 0.5; sq_[-300:] += r.uniform(-1, 1, 300) * 0.5
    out["radio"] = sq_ * np.sin(np.pi * tt / 0.9) ** 0.3
    # кряк сирены
    tt = t(0.45); f = 600 + 900 * np.minimum(tt / 0.25, 1)
    ph = np.cumsum(f) / SR
    out["siren"] = (sq(1, ph, 0.5) * 0.18 + np.sin(2 * np.pi * ph) * 0.2) * env(len(tt), 0.01, 0.1, 0.8, 0.15)
    return out

def sfx_v146():
    r = np.random.default_rng(53)
    out = {}
    # исход: хорошо — мягкий восходящий аккорд; плохо — нисходящий диссонанс
    tt = t(0.9)
    good = sum(np.sin(2 * np.pi * note(n) * tt) * env(len(tt), 0.01 + k * 0.08, 0.3, 0.4, 0.4) * 0.16 for k, n in enumerate((62, 66, 69, 74)))
    out["good"] = reverb(good, 0.3)
    tt = t(1.1)
    bad = sum(saw(note(n) * (1 - 0.06 * tt), tt) * 0.09 for n in (50, 51, 57)) * env(len(tt), 0.01, 0.4, 0.5, 0.5)
    out["bad"] = reverb(lp_fast(bad, 1400) + lp_fast(r.uniform(-1, 1, len(tt)), 200) * np.exp(-tt * 8) * 0.5, 0.3)
    # телефонный звонок: два «дрр-дрр»
    ring = np.zeros(int(SR * 2.6))
    for k in range(2):
        rt = t(0.9)
        b = (np.sin(2 * np.pi * 440 * rt) + np.sin(2 * np.pi * 480 * rt)) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 20 * rt))) * 0.16
        b *= np.minimum(1, np.minimum(rt / 0.02, (0.9 - rt) / 0.05))
        place(ring, b, k * 1.5)
    out["ring"] = ring
    # мотор машины (короткая петля для гула рядом)
    tt = t(2.0)
    f = 38 + 3 * np.sin(2 * np.pi * 0.5 * tt)
    ph = np.cumsum(f) / SR
    eng = sq(1, ph, 0.3) * 0.25 + np.sin(2 * np.pi * ph * 2) * 0.2 + lp_fast(r.uniform(-1, 1, len(tt)), 300) * 0.25
    out["engine_loop"] = loopify(lp_fast(eng, 500), 0.3) * 0.8
    return out

def sfx_v151():
    r = np.random.default_rng(61)
    out = {}
    # «вжух» диафрагмы: закрытие — нисходящий шорох, раскрытие — восходящий
    tt = t(0.34)
    nz = r.uniform(-1, 1, len(tt))
    lo = lp_fast(nz, 2400) - lp_fast(nz, 300)
    out["iris_close"] = lo * np.sin(np.pi * tt / 0.34) ** 1.5 * (1.0 - tt / 0.34 * 0.6) * 0.35 + np.sin(2 * np.pi * (500 - 700 * tt) * tt) * np.exp(-tt * 6) * 0.05
    tt = t(0.42)
    nz = r.uniform(-1, 1, len(tt))
    lo = lp_fast(nz, 3200) - lp_fast(nz, 400)
    out["iris_open"] = lo * np.sin(np.pi * tt / 0.42) ** 2 * (0.4 + tt / 0.42 * 0.6) * 0.28
    return out

def gull(r):
    out = np.zeros(int(SR * 1.4))
    for k in range(r.integers(2, 4)):
        d = r.uniform(0.22, 0.32); tt = t(d)
        f = (2300 - 1100 * (tt / d)) * (1 + 0.03 * np.sin(2 * np.pi * 28 * tt))
        ph = np.cumsum(f) / SR
        cry = (np.sin(2 * np.pi * ph) + 0.45 * np.sin(4 * np.pi * ph) + 0.2 * np.sin(6 * np.pi * ph)) * env(len(tt), 0.02, 0.08, 0.6, 0.08) * 0.05
        place(out, cry, k * r.uniform(0.3, 0.38))
    return out

def amb_beach():
    r = np.random.default_rng(67)
    L2 = 28.0; n2 = int(L2 * SR); tt2 = t(L2)
    x = r.uniform(-1, 1, n2); band = lp_fast(x, 2500) - lp_fast(x, 150)
    waves = band * (0.3 + 0.7 * (0.5 + 0.5 * np.sin(2 * np.pi * tt2 / 7.0)) ** 3) * 0.3
    for i in range(7): place(waves, gull(r), r.uniform(0.5, L2 - 2))
    for i in range(3):   # детский смех/голоса вдалеке — просто мягкие всплески
        vt = t(1.2); v = (lp_fast(r.uniform(-1, 1, len(vt)), 1400) - lp_fast(r.uniform(-1, 1, len(vt)), 500)) * np.sin(np.pi * vt / 1.2) ** 2 * 0.04
        place(waves, v, r.uniform(1, L2 - 2))
    return {"amb_beach": loopify(waves)}

def main_extra():
    for k, v in sfx_extra().items(): write("sfx_" + k, np.asarray(v, dtype=float), ogg=False)
    for k, v in amb_extra().items(): write(k, v)
    for k, v in sfx_ui().items(): write("sfx_" + k, np.asarray(v, dtype=float), ogg=False)
    for k, v in sfx_v146().items(): write("sfx_" + k, np.asarray(v, dtype=float), ogg=False)
    for k, v in sfx_v151().items(): write("sfx_" + k, np.asarray(v, dtype=float), ogg=False)
    for k, v in amb_beach().items(): write(k, v)

if __name__ == "__main__":
    main()

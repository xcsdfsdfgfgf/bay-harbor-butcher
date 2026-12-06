#!/usr/bin/env python3
"""Озвучка всех реплик через Piper TTS (русские голоса). Имя файла = md5(who|text), как в игре.
Модели: tools/voices/ru_RU-*-medium.onnx (скачиваются с huggingface rhasspy/piper-voices)."""
import hashlib, os, re, subprocess, sys, wave, tempfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DATA = os.path.join(ROOT, "game", "scripts", "data.gd")
OUT = os.path.join(ROOT, "game", "assets", "voice")
VOICES = os.environ.get("VOICES", "/home/claude/tools/voices")

# голос, высота, темп, эффект
CAST = {
    "dexter":   ("denis", 0.97, 1.0, ""),
    "harry":    ("dmitri", 0.90, 0.95, "aecho=0.8:0.7:60|120:0.35|0.2,lowpass=f=3200"),
    "doakes":   ("ruslan", 0.86, 1.06, ""),
    "ray":      ("ruslan", 0.95, 1.02, ""),
    "masuka":   ("dmitri", 1.10, 1.12, ""),
    "bartender":("dmitri", 0.94, 1.0, ""),
    "homeless": ("ruslan", 0.84, 0.92, "highpass=f=200"),
    "deb":      ("irina", 1.0, 1.1, ""),
    "rita":     ("irina", 1.05, 0.93, ""),
    "laguerta": ("irina", 0.92, 1.0, ""),
}

def unescape(s):
    return s.replace('\\n', '\n').replace('\\"', '"')

def collect():
    src = open(DATA, encoding="utf-8").read()
    lines = []
    def block(name):
        m = re.search(r"const %s := [\[{](.*?)\n[\]}]\n" % name, src, re.S)
        return m.group(1) if m else ""
    STR = r'"((?:[^"\\]|\\.)*)"'
    for m in re.finditer(STR, block("INTRO")):
        lines.append(("dexter", unescape(m.group(1))))
    for m in re.finditer(r'\n\t"\w+": ' + STR, block("MONO")):
        lines.append(("dexter", unescape(m.group(1))))
    for m in re.finditer(r'\n\t"\w+": ' + STR, block("HARRY")):
        lines.append(("harry", unescape(m.group(1))))
    for m in re.finditer(r'"who": "(\w*)", "text": ' + STR, block("DIALOGS")):
        if m.group(2).strip():
            lines.append((m.group(1), unescape(m.group(2))))
    rit = block("RITUAL")
    for k in ["wake", "proved", "not_proved", "slide", "kill", "after"]:
        m = re.search(r'"%s": %s' % (k, STR), rit)
        if m: lines.append(("dexter", unescape(m.group(1))))
    m = re.search(r'"ray_wake": \[(.*?)\]', rit)
    for s in re.findall(STR, m.group(1)): lines.append(("ray", unescape(s)))
    for a, b in re.findall(r'\[' + STR + r', ' + STR + r'\]', rit):
        lines.append(("dexter", unescape(a))); lines.append(("ray", unescape(b)))
    for m in re.finditer(r'"text": ' + STR + r', "harry": ' + STR, block("ENDINGS")):
        lines.append(("dexter", unescape(m.group(1))))
        if m.group(2) != "...": lines.append(("harry", unescape(m.group(2))))
    m = re.search(r'const HOTDOG := \[(.*?)\]', src)
    if m:
        for s_ in re.findall(STR, m.group(1)): lines.append(("dexter", unescape(s_)))
    # реплики, вшитые в код
    for extra in EXTRA:
        lines.append(extra)
    seen = set(); out = []
    for l in lines:
        if l not in seen:
            seen.add(l); out.append(l)
    return out

EXTRA = [
    ("harry", "Одно доказательство — это начало. Нужно ещё."),
    ("harry", "Два доказательства. Теперь ты уверен."),
    ("ray", "Это... это Элена?! Ты больной ублюдок!"),
]

def speakable(t):
    t = re.sub(r"^\((звонок|пьяно)\)\s*", "", t)
    t = t.replace("(", "").replace(")", "").replace("«", "").replace("»", "").replace("—", ",")
    t = re.sub(r"\[/?\w+\]", "", t)
    t = t.replace("\n", " ").replace("...", "…")
    t = re.sub(r"№\s?", "номер ", t)
    t = t.replace("$500 000", "пятьсот тысяч долларов").replace("$20", "двадцать долларов")
    return t.strip()

def key(who, text):
    return hashlib.md5((who + "|" + text).encode("utf-8")).hexdigest()

def main():
    os.makedirs(OUT, exist_ok=True)
    lines = collect()
    print(len(lines), "реплик")
    done = 0
    for who, text in lines:
        if who not in CAST: continue
        k = key(who, text)
        dst = os.path.join(OUT, k + ".ogg")
        if os.path.exists(dst): continue
        voice, pitch, tempo, fx = CAST[who]
        with tempfile.TemporaryDirectory() as td:
            raw = os.path.join(td, "r.wav")
            p = subprocess.run([sys.executable, "-m", "piper", "-m", os.path.join(VOICES, "ru_RU-%s-medium.onnx" % voice), "-f", raw],
                               input=speakable(text).encode("utf-8"), capture_output=True)
            if p.returncode != 0 or not os.path.exists(raw):
                print("FAIL", who, text[:40], p.stderr[-200:]); continue
            af = "asetrate=22050*%s,aresample=22050,atempo=%s" % (pitch, round(tempo / pitch, 4))
            if fx: af += "," + fx
            af += ",loudnorm=I=-17:TP=-2"
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", af, "-ac", "1", "-c:a", "libvorbis", "-q:a", "2", dst], check=True)
        done += 1
    print("сгенерировано", done)

if __name__ == "__main__":
    main()

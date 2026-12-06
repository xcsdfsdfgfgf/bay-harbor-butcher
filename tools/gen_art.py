#!/usr/bin/env python3
"""Генератор графики Bay Harbor Butcher.

Рисует карту района Майами, интерьеры, спрайты персонажей, портреты и фоны
мини-игр в палитре Gallet City (public domain, +несколько цветов Майами).
Запуск: python3 tools/gen_art.py  (пишет в game/assets/...)
"""
import json, math, os, random
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets")
R = random.Random(1306)

def hx(s):
    s = s.lstrip("#"); return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), 255)

# Палитра Gallet City (17 цветов) + цвета Майами
P = {
    "ink": hx("21263f"), "dark": hx("3e3d4c"), "grey": hx("5a5a63"), "stone": hx("847f7f"),
    "sand": hx("bcb19f"), "cream": hx("efe7ce"), "tan": hx("cead73"), "brown": hx("a5845a"),
    "dbrown": hx("6c4f40"), "olive": hx("6b7b39"), "green": hx("84ad42"), "dgreen": hx("3a5339"),
    "navy": hx("394071"), "blue": hx("4063b2"), "wine": hx("673347"), "rust": hx("c0461f"),
    # Майами / персонажи / кровь
    "pink": hx("c85a7c"), "teal": hx("4f9a94"), "skin": hx("e0ab84"), "skin2": hx("b07850"),
    "skin3": hx("6e4630"), "blood": hx("8f1d22"), "blood2": hx("5a0f14"), "white": hx("f7f3e6"),
    "black": hx("15172a"), "yellow": hx("e0c25a"),
}
CLEAR = (0, 0, 0, 0)

def shade(c, k):
    return (max(0, min(255, int(c[0] * k))), max(0, min(255, int(c[1] * k))), max(0, min(255, int(c[2] * k))), c[3])

def save(img, *path):
    p = os.path.join(ROOT, *path); os.makedirs(os.path.dirname(p), exist_ok=True); img.save(p)

def save_json(obj, *path):
    p = os.path.join(ROOT, *path); os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f: json.dump(obj, f, ensure_ascii=False, indent=1)

# ---------------------------------------------------------------- рисовалки
class Canvas:
    def __init__(self, w, h, bg=CLEAR):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), bg)
        self.d = ImageDraw.Draw(self.im)
    def rect(self, x, y, w, h, c):
        if w <= 0 or h <= 0: return
        self.d.rectangle([x, y, x + w - 1, y + h - 1], fill=c)
    def px(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h: self.im.putpixel((int(x), int(y)), c)
    def hline(self, x, y, w, c): self.rect(x, y, w, 1, c)
    def vline(self, x, y, h, c): self.rect(x, y, 1, h, c)
    def frame(self, x, y, w, h, c):
        self.hline(x, y, w, c); self.hline(x, y + h - 1, w, c); self.vline(x, y, h, c); self.vline(x + w - 1, y, h, c)
    def speckle(self, x, y, w, h, colors, density):
        n = int(w * h * density)
        for _ in range(n):
            self.px(x + R.randrange(max(1, w)), y + R.randrange(max(1, h)), R.choice(colors))
    def ellipse(self, x, y, w, h, c): self.d.ellipse([x, y, x + w - 1, y + h - 1], fill=c)
    def poly(self, pts, c): self.d.polygon(pts, fill=c)
    def darken_rect(self, x, y, w, h, k):
        for yy in range(max(0, y), min(self.h, y + h)):
            for xx in range(max(0, x), min(self.w, x + w)):
                c = self.im.getpixel((xx, yy))
                if c[3]: self.im.putpixel((xx, yy), shade(c, k))
    def darken_poly(self, pts, k):
        mask = Image.new("L", (self.w, self.h), 0); ImageDraw.Draw(mask).polygon(pts, fill=255)
        bb = mask.getbbox()
        if not bb: return
        for yy in range(bb[1], bb[3]):
            for xx in range(bb[0], bb[2]):
                if mask.getpixel((xx, yy)):
                    c = self.im.getpixel((xx, yy))
                    if c[3]: self.im.putpixel((xx, yy), shade(c, k))

class MapData:
    def __init__(self, name, w, h):
        self.d = {"name": name, "size": [w, h], "solids": [], "doors": [], "interacts": [], "zones": [],
                  "spawns": {}, "paths": {}, "lamps": [], "points": {}}
    def solid(self, x, y, w, h): self.d["solids"].append([int(x), int(y), int(w), int(h)])
    def door(self, id, x, y, w, h, to, spawn, label):
        self.d["doors"].append({"id": id, "rect": [x, y, w, h], "to": to, "spawn": spawn, "label": label})
    def interact(self, id, x, y, w, h, label):
        self.d["interacts"].append({"id": id, "rect": [x, y, w, h], "label": label})
    def zone(self, id, x, y, w, h): self.d["zones"].append({"id": id, "rect": [x, y, w, h]})
    def spawn(self, n, x, y): self.d["spawns"][n] = [x, y]
    def point(self, n, x, y): self.d["points"][n] = [x, y]
    def path(self, n, pts): self.d["paths"][n] = [[int(a), int(b)] for a, b in pts]

# ---------------------------------------------------------------- городские объекты
def building(cv, lights, md, x, y, w, rh, fh, roof="stone", fac="wine", win="navy", door_x=None,
             awning=None, floors=None, deco="ac", lit=0.3, ground_band=None, solid=True, broken=False):
    """Здание в виде 3/4: крыша (rh) сверху, южный фасад (fh) снизу."""
    # тень на землю слева
    cv.darken_poly([(x, y + 4), (x - fh // 2, y + 4 + fh // 2), (x - fh // 2, y + rh + fh), (x, y + rh + fh)], 0.8)
    rc = P[roof]; fc = P[fac]
    # крыша
    cv.rect(x, y, w, rh, rc)
    cv.frame(x, y, w, rh, P["dark"])
    cv.hline(x + 1, y + 1, w - 2, shade(rc, 1.18)); cv.vline(x + 1, y + 1, rh - 2, shade(rc, 1.1))
    cv.hline(x + 2, y + rh - 3, w - 4, shade(rc, 0.85))
    cv.speckle(x + 2, y + 2, w - 4, rh - 5, [shade(rc, 0.92), shade(rc, 1.06)], 0.06)
    if broken:
        for _ in range(4):
            hx_, hy_ = x + R.randrange(6, w - 14), y + R.randrange(4, rh - 12)
            cv.rect(hx_, hy_, R.randrange(5, 12), R.randrange(4, 8), P["ink"])
            cv.hline(hx_, hy_, 6, P["dbrown"])
    elif deco == "ac":
        for _ in range(max(1, min(5, w * rh // 2600))):
            ax, ay = x + R.randrange(5, max(6, w - 16)), y + R.randrange(5, max(6, rh - 16))
            cv.rect(ax - 2, ay + 2, 12, 9, shade(rc, 0.8))
            cv.rect(ax, ay, 12, 8, P["cream"]); cv.rect(ax, ay + 7, 12, 2, P["grey"]); cv.ellipse(ax + 2, ay + 1, 6, 6, P["stone"]); cv.px(ax + 4, ay + 3, P["dark"])
        if w > 60:
            vx, vy = x + R.randrange(6, w - 20), y + R.randrange(4, max(5, rh - 14))
            cv.ellipse(vx, vy, 10, 10, P["grey"]); cv.ellipse(vx + 2, vy + 2, 6, 6, P["dark"])
    elif deco == "tile":
        for yy in range(y + 3, y + rh - 3, 3):
            cv.hline(x + 2, yy, w - 4, shade(rc, 0.88))
    # фасад
    fy = y + rh
    cv.rect(x, fy, w, fh, fc)
    cv.hline(x, fy, w, shade(fc, 0.6))
    cv.vline(x, fy, fh, shade(fc, 0.75)); cv.vline(x + w - 1, fy, fh, shade(fc, 0.75))
    nfl = floors or max(1, (fh - 10) // 10)
    fl_h = (fh - 12) / max(1, nfl)
    for f in range(nfl):
        wy = int(fy + 3 + f * fl_h)
        cv.hline(x + 1, wy + int(fl_h) - 1, w - 2, shade(fc, 0.82))
        wx = x + 4
        while wx + 4 < x + w - 3:
            if broken:
                cv.rect(wx, wy + 1, 4, 5, P["dbrown"]); cv.hline(wx, wy + 2, 4, P["brown"]); cv.hline(wx, wy + 4, 4, P["brown"])
            else:
                cv.rect(wx, wy + 1, 4, 5, P[win]); cv.hline(wx, wy + 1, 4, shade(P[win], 0.7))
                cv.px(wx + 3, wy + 2, shade(P[win], 1.4))
                if lights is not None and R.random() < lit:
                    lights.rect(wx, wy + 1, 4, 5, (255, 214, 140, 150))
            wx += 7
    # первый этаж
    gy = y + rh + fh - 10
    if awning:
        a1, a2 = P[awning[0]], P[awning[1]]
        for i in range(w - 4):
            cv.rect(x + 2 + i, gy - 3, 1, 4, a1 if (i // 3) % 2 == 0 else a2)
        cv.hline(x + 2, gy + 1, w - 4, shade(a1, 0.6))
    if door_x is not None:
        cv.rect(door_x - 4, gy, 9, 10, P["ink"]); cv.frame(door_x - 5, gy - 1, 11, 11, P["cream"])
        cv.rect(door_x - 3, gy + 1, 3, 9, P["navy"]); cv.rect(door_x + 1, gy + 1, 3, 9, P["navy"])
        if lights is not None: lights.rect(door_x - 6, gy + 10, 13, 4, (255, 200, 120, 70))
    if solid:
        md.solid(x, y, w, rh + fh)

def palm(cv, over, x, y, h=26):
    """Пальма: ствол на базе, крона на оверлее (над персонажами)."""
    cv.darken_poly([(x, y), (x - 10, y + 3), (x - 6, y + 6), (x + 3, y + 3)], 0.8)
    for i in range(h):
        tx = x + int(math.sin(i / h * 1.6) * 3)
        c = P["brown"] if i % 3 else P["dbrown"]
        tgt = cv if i < 8 else over
        tgt.rect(tx, y - i, 2, 1, c)
    cx, cy = x + int(math.sin(1.6) * 3), y - h
    for a in range(0, 360, 40):
        ang = math.radians(a + R.randrange(-8, 8))
        for r in range(1, 14):
            px_ = cx + math.cos(ang) * r; py_ = cy + math.sin(ang) * r * 0.7 + (r * r) / 22
            over.rect(int(px_), int(py_), 2, 2 if r < 9 else 1, P["olive"] if r > 7 else P["green"])
            if r % 3 == 0: over.px(int(px_), int(py_) + 1, P["dgreen"])
    over.rect(cx - 1, cy - 1, 3, 3, P["dbrown"])

def tree(cv, over, md, x, y, r=9, solid=True):
    cv.ellipse(x - r + 2, y - 2, r * 2, r, shade(P["sand"], 0.75))
    cv.rect(x - 1, y - 6, 3, 7, P["dbrown"])
    over.ellipse(x - r, y - r * 2, r * 2, int(r * 1.8), P["dgreen"])
    over.ellipse(x - r + 1, y - r * 2, r * 2 - 3, int(r * 1.5), P["olive"])
    for _ in range(r * 3):
        a = R.random() * 6.28; d = R.random() * r * 0.8
        over.px(x + math.cos(a) * d - 2, y - r * 1.2 + math.sin(a) * d * 0.7 - 3, P["green"])
    if solid: md.solid(x - 3, y - 4, 7, 5)

def lamp(cv, over, lights, md, x, y, dark=False):
    cv.rect(x, y - 2, 2, 3, P["ink"])
    for i in range(3, 16): over.rect(x, y - i, 1, 1, P["dark"])
    over.rect(x - 2, y - 17, 5, 2, P["grey"]); over.px(x, y - 15, P["cream"])
    md.solid(x, y - 1, 2, 2)
    if not dark:
        md.d["lamps"].append([x + 1, y - 6])

def car_sprite(color, horiz=False):
    """Машина сверху 10x18 (или 18x10)."""
    c = Canvas(10, 18)
    body = P[color]
    c.rect(1, 1, 8, 16, body); c.frame(1, 1, 8, 16, shade(body, 0.6))
    c.rect(2, 4, 6, 3, P["ink"]); c.rect(2, 12, 6, 2, P["ink"])  # стёкла
    c.rect(2, 7, 6, 5, shade(body, 1.12))
    c.px(2, 1, P["cream"]); c.px(7, 1, P["cream"]); c.px(2, 16, P["rust"]); c.px(7, 16, P["rust"])
    c.rect(0, 3, 1, 3, P["black"]); c.rect(9, 3, 1, 3, P["black"]); c.rect(0, 12, 1, 3, P["black"]); c.rect(9, 12, 1, 3, P["black"])
    im = c.im
    if horiz: im = im.rotate(90, expand=True)
    return im

def paste(cv, im, x, y):
    cv.im.alpha_composite(im, (int(x), int(y)))

def fence_h(cv, md, x, y, w, col="cream", solid=True):
    for i in range(0, w, 3):
        cv.rect(x + i, y - 4, 1, 5, P[col])
    cv.hline(x, y - 3, w, P[col]); cv.hline(x, y - 1, w, shade(P[col], 0.8))
    if solid: md.solid(x, y - 2, w, 3)

def grass(cv, x, y, w, h, tone="olive"):
    cv.rect(x, y, w, h, P[tone])
    cv.speckle(x, y, w, h, [P["green"], P["dgreen"], shade(P[tone], 1.1)], 0.18)

def parking(cv, x, y, w, h, md=None, cars=0):
    cv.rect(x, y, w, h, P["grey"]); cv.frame(x, y, w, h, P["dark"])
    cv.speckle(x, y, w, h, [P["stone"], P["dark"]], 0.04)
    for i in range(x + 4, x + w - 4, 14):
        cv.vline(i, y + 3, 16, P["cream"]); cv.vline(i, y + h - 19, 16, P["cream"])
    spots = []
    for i in range(x + 6, x + w - 14, 14):
        spots.append((i, y + 3)); spots.append((i, y + h - 21))
    R.shuffle(spots)
    for (sx, sy) in spots[:cars]:
        im = car_sprite(R.choice(["cream", "navy", "wine", "stone", "teal", "tan", "ink"]))
        paste(cv, im, sx, sy)
        if md: md.solid(sx + 1, sy + 2, 8, 15)


# ---------------------------------------------------------------- уличные мелочи
def planter_palm(cv, over, md, x, y):
    cv.rect(x - 3, y - 2, 7, 5, P["dbrown"]); cv.rect(x - 2, y - 1, 5, 3, P["dgreen"]); cv.hline(x - 3, y - 2, 7, P["brown"])
    md.solid(x - 3, y - 2, 7, 5)
    palm(cv, over, x, y, 26)

def hydrant(cv, md, x, y):
    cv.rect(x, y - 4, 3, 5, P["rust"]); cv.rect(x - 1, y - 2, 5, 1, P["rust"]); cv.px(x + 1, y - 5, P["cream"]); md.solid(x, y - 2, 3, 3)

def trash(cv, md, x, y):
    cv.rect(x, y - 5, 5, 6, P["dgreen"]); cv.hline(x, y - 5, 5, P["olive"]); cv.px(x + 2, y - 6, P["cream"]); md.solid(x, y - 3, 5, 4)

def bench(cv, md, x, y, horiz=True):
    if horiz:
        cv.rect(x, y - 3, 14, 3, P["dbrown"]); cv.hline(x, y - 4, 14, P["brown"]); md.solid(x, y - 3, 14, 3)
    else:
        cv.rect(x, y - 10, 3, 14, P["dbrown"]); cv.vline(x - 1, y - 10, 14, P["brown"]); md.solid(x, y - 10, 3, 14)

def newsbox(cv, md, x, y):
    cv.rect(x, y - 7, 6, 8, P["blue"]); cv.rect(x + 1, y - 6, 4, 3, P["cream"]); cv.hline(x, y, 6, P["navy"]); md.solid(x, y - 3, 6, 4)

def payphone(cv, over, md, x, y):
    cv.rect(x, y - 3, 6, 4, P["grey"])
    for i in range(4, 14): over.rect(x, y - i, 6, 1, P["stone"] if i < 12 else P["teal"])
    over.rect(x + 1, y - 10, 4, 4, P["dark"]); md.solid(x, y - 3, 6, 4)

def busstop(cv, over, md, x, y):
    cv.rect(x, y - 3, 26, 4, P["grey"]); bench(cv, md, x + 6, y, True)
    for i in range(4, 14): over.px(x, y - i, P["dark"]); over.px(x + 25, y - i, P["dark"])
    over.rect(x - 1, y - 16, 28, 3, P["teal"]); over.rect(x, y - 13, 26, 1, (120, 160, 170, 160))
    over.rect(x + 28, y - 16, 4, 4, P["yellow"]); over.px(x + 29, y - 15, P["ink"]); over.px(x + 30, y - 15, P["ink"])

def hotdog(cv, over, md, x, y):
    cv.rect(x, y - 6, 14, 7, P["cream"]); cv.rect(x, y - 6, 14, 2, P["rust"]); cv.px(x + 2, y + 1, P["dark"]); cv.px(x + 11, y + 1, P["dark"])
    over.ellipse(x - 2, y - 18, 18, 8, P["yellow"]); over.ellipse(x + 2, y - 17, 10, 5, P["rust"]); over.vline(x + 7, y - 11, 5, P["dark"])
    md.solid(x, y - 5, 14, 6)

def bikerack(cv, md, x, y):
    for i in range(3):
        cv.ellipse(x + i * 6, y - 4, 5, 5, P["dark"]); cv.px(x + i * 6 + 2, y - 2, P["rust"])
    md.solid(x, y - 4, 17, 4)

def mailbox(cv, md, x, y):
    cv.rect(x, y - 6, 5, 7, P["navy"]); cv.hline(x, y - 6, 5, P["blue"]); md.solid(x, y - 3, 5, 4)

def street_props(cv, over, lights, md):
    # пальмы в кадках вдоль тротуаров (у бордюра)
    for (y, xs) in [(310, range(70, 1560, 110)), (346, range(110, 1560, 110)), (630, range(60, 1560, 120)), (666, range(120, 1560, 130))]:
        for x in xs:
            if any(abs(x - c) < 26 for c in (408, 824, 1224)): continue
            if R.random() < 0.75: planter_palm(cv, over, md, x, y + 1)
    # гидранты, урны, газеты, почта, велосипеды — у кромки домов
    spots = [(150, 300), (520, 300), (900, 300), (1300, 300), (240, 616), (480, 616), (760, 616), (1100, 616), (1500, 616), (90, 350), (980, 350), (1400, 350)]
    for i, (x, y) in enumerate(spots):
        [hydrant, trash, mailbox, trash, hydrant, trash][i % 6](cv, md, x, y)
    newsbox(cv, md, 600, 300); md.interact("news", 596, 290, 14, 14, "Газетный автомат")
    newsbox(cv, md, 286, 616)
    payphone(cv, over, md, 790, 300); md.interact("payphone", 786, 290, 14, 14, "Телефон-автомат")
    busstop(cv, over, md, 460, 350); md.interact("bus", 458, 340, 32, 14, "Остановка автобуса")
    busstop(cv, over, md, 1040, 670); md.interact("bus2", 1038, 660, 32, 14, "Остановка автобуса")
    hotdog(cv, over, md, 870, 496); md.interact("hotdog", 866, 486, 22, 16, "Тележка с хот-догами")
    bikerack(cv, md, 340, 612); bikerack(cv, md, 740, 296)
    # баскетбольная площадка (B2)
    cv.rect(566, 380, 116, 84, P["rust"]); cv.frame(566, 380, 116, 84, P["cream"]); cv.vline(624, 380, 84, P["cream"])
    cv.ellipse(612, 410, 24, 24, P["rust"]); cv.d.ellipse([612, 410, 635, 433], outline=P["cream"])
    for (hx_, hy_) in [(568, 418), (676, 418)]:
        cv.rect(hx_, hy_, 4, 8, P["cream"]); cv.px(hx_ + 1, hy_ + 3, P["rust"])
    md.solid(568, 418, 4, 8); md.solid(676, 418, 4, 8)
    # детская площадка в парке
    cv.rect(1090, 380, 80, 60, P["tan"]); cv.speckle(1090, 380, 80, 60, [P["brown"]], 0.1)
    cv.rect(1100, 390, 6, 22, P["teal"]); cv.rect(1100, 390, 6, 4, P["yellow"]); cv.rect(1100, 412, 16, 4, P["rust"])
    for i in range(3): cv.vline(1130 + i * 10, 392, 14, P["dark"])
    cv.hline(1128, 392, 24, P["dark"]); cv.rect(1129, 404, 4, 2, P["pink"]); cv.rect(1149, 404, 4, 2, P["teal"])
    cv.ellipse(1150, 420, 14, 14, P["pink"]); md.solid(1100, 390, 16, 26); md.solid(1150, 420, 14, 14)
    # свалка на пустыре (A4)
    for (x, y) in [(1470, 250), (1500, 260), (1530, 240)]:
        cv.ellipse(x, y, 10, 6, P["black"]); cv.ellipse(x + 3, y + 1, 4, 3, P["dark"]); md.solid(x, y, 10, 6)
    cv.rect(1520, 120, 24, 14, P["tan"]); cv.speckle(1520, 120, 24, 14, [P["brown"], P["dbrown"]], 0.3)
    cv.rect(1452, 100, 3, 80, P["grey"])
    for i in range(1452, 1552, 6): cv.rect(i, 98, 2, 6, P["stone"])
    for (gx, gy, gc) in [(1460, 104, "pink"), (1490, 106, "teal"), (1520, 102, "yellow")]:
        cv.rect(gx, gy, 18, 3, P[gc]); cv.rect(gx + 4, gy + 3, 8, 2, P[gc])
    # граффити в переулке бара
    for (gx, gy, gc) in [(699, 400, "pink"), (699, 440, "teal"), (699, 580, "yellow")]:
        cv.rect(gx, gy, 3, 14, P[gc]); cv.rect(gx + 3, gy + 4, 2, 6, P[gc])
    # пляж: полотенца и загорающие, волейбол
    for (x, y, c) in [(150, 760, "pink"), (330, 745, "teal"), (520, 770, "yellow"), (700, 752, "rust"), (930, 765, "blue"), (1150, 748, "pink")]:
        cv.rect(x, y, 10, 16, P[c]); cv.hline(x, y + 3, 10, P["cream"])
        cv.ellipse(x + 2, y + 1, 6, 5, P["skin"]); cv.rect(x + 3, y + 5, 4, 8, P["skin"]); cv.rect(x + 3, y + 8, 4, 2, P[R.choice(["navy", "rust", "teal"])])
        md.solid(x, y + 2, 10, 12)
    for i in range(30): cv.px(820 + i, 724, P["cream"])
    cv.vline(820, 716, 14, P["dark"]); cv.vline(850, 716, 14, P["dark"]); md.solid(820, 726, 2, 4); md.solid(850, 726, 2, 4)
    # марина: ящики, бочки, лавка с наживкой
    for (x, y) in [(1262, 708), (1272, 708), (1262, 716), (1580, 712)]:
        cv.rect(x, y, 8, 7, P["brown"]); cv.frame(x, y, 8, 7, P["dbrown"]); md.solid(x, y, 8, 7)
    for (x, y) in [(1560, 708), (1568, 714)]:
        cv.ellipse(x, y, 7, 8, P["navy"]); cv.hline(x, y + 3, 7, P["blue"]); md.solid(x, y, 7, 8)
    building(cv, lights, md, 1300, 676, 60, 14, 14, roof="cream", fac="teal", win="ink", floors=1, deco="tile", lit=0.6, solid=True)

# ================================================================ ГОРОД
def gen_city():
    W, H = 1600, 1024
    cv = Canvas(W, H, P["sand"]); over = Canvas(W, H); lights = Canvas(W, H)
    md = MapData("city", W, H)
    cv.speckle(0, 0, W, H, [shade(P["sand"], 0.95), shade(P["sand"], 1.04)], 0.05)

    VR = [(0, 40), (384, 432), (800, 848), (1200, 1248), (1560, 1600)]
    HR = [(0, 40), (304, 352), (624, 672)]
    road = shade(P["sand"], 0.84)
    for (a, b) in HR: cv.rect(0, a, W, b - a, road); cv.speckle(0, a, W, b - a, [shade(road, 0.94), shade(road, 1.05)], 0.05)
    for (a, b) in VR: cv.rect(a, 0, b - a, 672, road); cv.speckle(a, 0, b - a, 672, [shade(road, 0.94), shade(road, 1.05)], 0.05)
    walk = shade(P["sand"], 1.06)
    def sidewalk_h(y0, y1):
        cv.rect(0, y0, W, y1 - y0, walk)
        for x in range(0, W, 8): cv.vline(x, y0, y1 - y0, shade(walk, 0.95))
    def sidewalk_v(x0, x1, y0=0, y1=672):
        cv.rect(x0, y0, x1 - x0, y1 - y0, walk)
        for y in range(y0, y1, 8): cv.hline(x0, y, x1 - x0, shade(walk, 0.95))
    for (a, b) in HR:
        if a > 0: sidewalk_h(a, a + 8)
        sidewalk_h(b - 8, b)
    for (a, b) in VR:
        if a > 0: sidewalk_v(a, a + 8)
        if b < W: sidewalk_v(b - 8, b)
    # бордюры
    for (a, b) in HR:
        if a > 0: cv.hline(0, a + 8, W, P["dark"]); cv.hline(0, a + 9, W, shade(road, 0.85))
        cv.hline(0, b - 9, W, shade(walk, 0.8)); cv.hline(0, b - 8, W, P["dark"])
    for (a, b) in VR:
        if a > 0: cv.vline(a + 8, 0, 672, P["dark"])
        if b < W: cv.vline(b - 9, 0, 672, P["dark"])
    # люки
    for _ in range(26):
        if R.random() < 0.5:
            a, b = R.choice(HR[1:]); mx, my = R.randrange(20, W - 20), (a + b) // 2 + R.choice([-8, 8])
        else:
            a, b = R.choice(VR[1:4]); mx, my = (a + b) // 2 + R.choice([-8, 8]), R.randrange(50, 600)
        cv.ellipse(mx - 3, my - 2, 6, 5, shade(road, 0.7)); cv.hline(mx - 2, my, 4, shade(road, 0.6))
    # разметка дорог
    for (a, b) in HR:
        mid = (a + b) // 2
        for x in range(0, W, 16): cv.rect(x, mid, 8, 1, P["cream"] if a == 0 else P["yellow"])
        cv.hline(0, a + 6, W, shade(P["sand"], 0.9)); cv.hline(0, b - 7, W, shade(P["sand"], 0.9))
    for (a, b) in VR:
        mid = (a + b) // 2
        for y in range(0, 680, 16): cv.rect(mid, y, 1, 8, P["cream"])
    # зебры на перекрёстках
    for (a, b) in VR[1:4]:
        for (c, d) in HR[1:]:
            for i in range(a + 6, b - 6, 4):
                cv.rect(i, c - 9, 2, 7, P["cream"]); cv.rect(i, d + 2, 2, 7, P["cream"])
            for j in range(c + 6, d - 6, 4):
                cv.rect(a - 9, j, 7, 2, P["cream"]); cv.rect(b + 2, j, 7, 2, P["cream"])

    def block(x0, y0, x1, y1):
        cv.rect(x0, y0, x1 - x0, y1 - y0, shade(P["sand"], 1.03))
        cv.frame(x0, y0, x1 - x0, y1 - y0, P["brown"])
        cv.hline(x0 + 1, y1 - 2, x1 - x0 - 2, P["dark"]); cv.vline(x1 - 2, y0 + 1, y1 - y0 - 2, shade(P["sand"], 0.8))

    blocks = {"A1": (44, 44, 380, 300), "A2": (436, 44, 796, 300), "A3": (852, 44, 1196, 300), "A4": (1252, 44, 1556, 300),
              "B1": (44, 356, 380, 620), "B2": (436, 356, 796, 620), "B3": (852, 356, 1196, 620), "B4": (1252, 356, 1556, 620)}
    for b in blocks.values(): block(*b)

    # --- A1: дом Риты и соседи
    grass(cv, 200, 48, 176, 120)
    cv.rect(220, 70, 70, 40, P["blue"]); cv.frame(220, 70, 70, 40, P["cream"]); cv.speckle(222, 72, 66, 36, [P["navy"], P["teal"]], 0.15)
    md.solid(220, 70, 70, 40)
    building(cv, lights, md, 70, 200, 120, 48, 34, roof="tan", fac="cream", win="navy", door_x=122, deco="tile", lit=0.5)
    grass(cv, 66, 284, 128, 10, "olive"); fence_h(cv, md, 66, 296, 46); fence_h(cv, md, 140, 296, 54)
    building(cv, lights, md, 230, 180, 128, 64, 36, roof="stone", fac="tan", win="navy", door_x=300, deco="tile")
    for (tx, ty) in [(60, 170), (180, 160), (300, 150), (360, 140), (200, 120)]: tree(cv, over, md, tx, ty, 10)
    md.door("rita", 116, 280, 14, 10, "rita", "", "Дом Риты")
    palm(cv, over, 56, 292); palm(cv, over, 214, 292)

    # --- A2: Майами Метро
    parking(cv, 444, 120, 120, 172, md, cars=0)
    for i, sx in enumerate(range(450, 550, 14)):
        if i % 2 == 0:
            im = car_sprite("ink"); c2 = Canvas(10, 18); c2.im = im
            c2.rect(1, 8, 8, 3, P["white"]); c2.px(3, 7, P["blue"]); c2.px(6, 7, P["rust"])
            paste(cv, c2.im, sx, 124); md.solid(sx + 1, 126, 8, 15)
    building(cv, lights, md, 572, 52, 220, 160, 76, roof="stone", fac="grey", win="navy", door_x=676, floors=5, lit=0.45)
    cv.rect(640, 286, 74, 6, P["stone"])  # ступени
    for i in range(3): cv.hline(640, 287 + i * 2, 74, P["cream"])
    cv.rect(600, 232, 6, 40, P["navy"]); cv.rect(760, 232, 6, 40, P["navy"])
    md.door("metro", 668, 278, 18, 14, "lab", "door", "Майами Метро — отдел убийств")
    for (tx, ty) in [(450, 70), (500, 80), (540, 60)]: tree(cv, over, md, tx, ty, 9)
    lamp(cv, over, lights, md, 620, 300); lamp(cv, over, lights, md, 740, 300)
    # флагшток
    for i in range(30): over.px(566, 270 - i, P["cream"])
    over.rect(567, 241, 8, 5, P["blue"]); over.rect(567, 244, 8, 2, P["rust"])

    # --- A3: автомойка Кастильо
    cv.rect(856, 48, 336, 248, P["grey"]); cv.speckle(856, 48, 336, 248, [P["stone"], P["dark"], P["navy"]], 0.05)
    for i in range(870, 1180, 40): cv.rect(i, 70, 22, 2, P["cream"])
    for (sx, sy) in [(880, 90), (940, 88), (1010, 92)]:
        paste(cv, car_sprite(R.choice(["wine", "teal", "cream"]), True), sx, sy); md.solid(sx + 2, sy + 1, 15, 8)
    # мойка-навес
    cv.rect(880, 150, 170, 12, P["teal"]); cv.frame(880, 150, 170, 12, P["dark"])
    for i in range(886, 1046, 8): cv.rect(i, 152, 4, 8, P["cream"])
    cv.rect(880, 162, 170, 120, P["ink"])
    for i in range(900, 1040, 34):
        cv.rect(i, 175, 10, 90, P["blue"]); cv.speckle(i, 175, 10, 90, [P["navy"], P["cream"]], 0.3)
    cv.rect(884, 266, 162, 22, P["navy"]); cv.speckle(884, 266, 162, 22, [P["blue"], P["cream"]], 0.12)
    md.solid(880, 150, 170, 110)
    building(cv, lights, md, 1076, 168, 112, 52, 64, roof="cream", fac="teal", win="ink", door_x=1132, awning=("pink", "cream"), floors=2)
    # вывеска
    cv.rect(1086, 150, 90, 14, P["pink"]); cv.frame(1086, 150, 90, 14, P["cream"])
    for i in range(1090, 1172, 5): cv.rect(i, 154, 3, 6, P["cream"])
    lights.rect(1084, 148, 94, 18, (255, 110, 160, 90))
    md.door("carwash", 1124, 278, 18, 14, "carwash", "door", "«Кастильо Авто-Спа»")
    lamp(cv, over, lights, md, 1060, 298); palm(cv, over, 1190, 296)

    # --- A4: заброшенный дом + пустырь
    grass(cv, 1256, 48, 296, 248, "dgreen")
    cv.speckle(1256, 48, 296, 248, [P["olive"], P["dbrown"], P["brown"]], 0.12)
    building(cv, lights, md, 1300, 176, 140, 56, 48, roof="brown", fac="dbrown", door_x=1372, deco="none", broken=True, lit=0)
    for (dx, dy) in [(1290, 260), (1450, 240), (1460, 290), (1320, 150)]:
        cv.rect(dx, dy, R.randrange(6, 14), R.randrange(3, 6), R.choice([P["brown"], P["grey"], P["dbrown"]]))
    # сгоревшая машина
    im = car_sprite("dark", True); paste(cv, im, 1480, 200); md.solid(1482, 201, 15, 8)
    cv.speckle(1476, 196, 26, 18, [P["black"], P["rust"]], 0.2)
    for i in range(1258, 1290, 3): cv.rect(i, 293, 1, 4, P["dbrown"])
    for i in range(1460, 1552, 3):
        if R.random() < 0.7: cv.rect(i, 293, 1, 4, P["dbrown"])
    md.door("abandoned", 1364, 270, 18, 14, "abandoned", "door", "Заброшенный дом")
    for (tx, ty) in [(1270, 100), (1530, 80), (1400, 90), (1290, 170)]: tree(cv, over, md, tx, ty, 11)

    # --- B1: квартира Декстера
    cv.rect(110, 372, 200, 70, P["cream"]); cv.rect(118, 380, 184, 54, P["blue"])
    cv.speckle(118, 380, 184, 54, [P["teal"], P["cream"], P["navy"]], 0.12); md.solid(110, 372, 200, 70)
    building(cv, lights, md, 80, 470, 250, 72, 72, roof="cream", fac="pink", win="navy", door_x=200, floors=2, deco="tile", lit=0.4)
    for wx in [100, 160, 240, 300]:
        cv.rect(wx, 556, 16, 2, P["cream"])  # балкончики
    md.door("apt", 192, 600, 16, 14, "apt", "door", "Квартира Декстера")
    for px_ in [70, 130, 270, 340]: palm(cv, over, px_, 614, 30)
    lamp(cv, over, lights, md, 360, 616)
    grass(cv, 48, 448, 26, 160); grass(cv, 338, 448, 38, 160)

    # --- B2: бар «Тики» и лавки
    building(cv, lights, md, 444, 500, 96, 52, 60, roof="stone", fac="tan", win="navy", door_x=492, awning=("rust", "cream"), floors=2)
    building(cv, lights, md, 556, 488, 140, 64, 64, roof="dbrown", fac="dbrown", win="ink", door_x=630, awning=("teal", "pink"), floors=2, deco="tile", lit=0.6)
    # неон
    cv.rect(588, 520, 84, 14, P["ink"]); cv.frame(588, 520, 84, 14, P["pink"])
    for i in range(594, 666, 6): cv.rect(i, 524, 4, 6, P["teal"] if i % 12 else P["pink"])
    lights.rect(580, 514, 100, 28, (255, 90, 170, 110)); lights.rect(600, 610, 60, 10, (90, 230, 220, 60))
    building(cv, lights, md, 720, 504, 72, 48, 60, roof="stone", fac="cream", win="navy", door_x=756, awning=("blue", "cream"), floors=2)
    # переулок к задней двери бара
    cv.rect(698, 360, 20, 256, shade(P["sand"], 0.85)); cv.speckle(698, 360, 20, 256, [P["grey"], P["dbrown"]], 0.06)
    cv.rect(701, 470, 8, 10, P["grey"]); cv.frame(701, 470, 8, 10, P["dark"]); md.solid(701, 472, 8, 8)  # мусорка
    md.door("bar", 622, 600, 18, 14, "bar", "door", "Бар «Тики»")
    md.door("bar_back", 698, 528, 20, 14, "bar", "back", "Задняя дверь «Тики»")
    md.zone("alley", 698, 360, 20, 256)
    lamp(cv, over, lights, md, 560, 616); lamp(cv, over, lights, md, 790, 616)
    grass(cv, 560, 372, 130, 100, "olive")

    # --- B3: парк (тёмный)
    grass(cv, 856, 360, 336, 256, "olive")
    for (a, b, c, d) in [(856, 480, 336, 10), (1018, 360, 10, 256)]:
        cv.rect(a, b, c, d, P["sand"]); cv.speckle(a, b, c, d, [P["brown"]], 0.1)
    cv.ellipse(880, 380, 90, 60, P["navy"]); cv.ellipse(884, 384, 82, 52, P["blue"]); cv.speckle(890, 390, 70, 40, [P["navy"], P["cream"]], 0.04)
    md.solid(886, 386, 80, 48)
    for _ in range(26):
        tx, ty = R.randrange(870, 1180), R.randrange(380, 606)
        if abs(ty - 485) < 14 or abs(tx - 1023) < 14 or (tx < 980 and ty < 450): continue
        tree(cv, over, md, tx, ty, R.randrange(8, 13))
    for (bx, by) in [(940, 474), (1080, 474), (1030, 540)]:
        cv.rect(bx, by, 14, 4, P["dbrown"]); cv.hline(bx, by, 14, P["brown"]); md.solid(bx, by, 14, 4)
    lamp(cv, over, lights, md, 1024, 478)  # одна лампа в центре, края тёмные
    md.zone("park", 852, 356, 344, 264)
    md.zone("park_edge", 852, 616, 344, 40)

    # --- B4: дом Рэя Кастильо и сосед
    grass(cv, 1256, 360, 296, 256, "olive")
    building(cv, lights, md, 1296, 492, 124, 60, 58, roof="tan", fac="cream", win="navy", door_x=1350, deco="tile", floors=2, lit=0.5)
    building(cv, lights, md, 1420, 516, 54, 36, 34, roof="tan", fac="stone", win="ink", deco="tile", floors=1, lit=0)
    cv.rect(1426, 570, 42, 18, P["cream"])
    for i in range(3): cv.hline(1426, 573 + i * 5, 42, P["stone"])
    cv.rect(1426, 588, 42, 28, P["grey"])  # подъезд к гаражу
    fence_h(cv, md, 1256, 612, 80); fence_h(cv, md, 1366, 612, 54)
    building(cv, lights, md, 1484, 470, 68, 56, 60, roof="stone", fac="tan", win="navy", door_x=1518, deco="tile", floors=2, lit=0.3)
    md.door("rayhouse", 1342, 598, 18, 14, "rayhouse", "door", "Дом Рэя Кастильо")
    md.door("raygarage", 1430, 586, 34, 12, "rayhouse", "garage", "Гараж Рэя")
    for (tx, ty) in [(1270, 470), (1380, 450), (1460, 460), (1540, 466)]: tree(cv, over, md, tx, ty, 9)
    lamp(cv, over, lights, md, 1240, 616, dark=True)

    # --- набережная, пляж, океан, марина
    cv.rect(0, 672, W, 32, P["stone"]); cv.speckle(0, 672, W, 32, [P["sand"], P["grey"]], 0.08)
    for x in range(0, W, 16): cv.vline(x, 672, 32, shade(P["stone"], 0.9))
    cv.hline(0, 703, W, P["dark"])
    cv.rect(0, 704, 1250, 96, P["tan"]); cv.speckle(0, 704, 1250, 96, [P["brown"], P["cream"]], 0.07)
    # океан
    cv.rect(0, 800, W, 224, P["navy"])
    cv.rect(1250, 704, 350, 96, P["navy"])
    for _ in range(420):
        wx, wy = R.randrange(0, W), R.randrange(800, H)
        if wx > 1250 or wy > 806:
            cv.rect(wx, wy, R.randrange(2, 6), 1, R.choice([P["blue"], P["blue"], P["cream"]]))
    for x in range(0, 1250, 3):
        cv.px(x, 800 + int(math.sin(x / 7) * 1.5), P["cream"]); cv.px(x, 801 + int(math.sin(x / 7) * 1.5), P["blue"])
    # пирс марины
    cv.rect(1250, 704, 350, 24, P["stone"]); cv.frame(1250, 704, 350, 24, P["dark"])
    docks = [(1296, 728, 14, 210), (1400, 728, 14, 210), (1500, 728, 14, 210)]
    for (dx, dy, dw, dh) in docks:
        cv.rect(dx, dy, dw, dh, P["brown"])
        for yy in range(dy, dy + dh, 3): cv.hline(dx, yy, dw, P["dbrown"])
        cv.vline(dx - 1, dy, dh, P["ink"])
    boats = [(1312, 860, "white", "dexboat"), (1312, 780, "cream", None), (1416, 800, "white", None), (1384, 900, "cream", None),
             (1516, 870, "white", "rayboat"), (1484, 780, "teal", None)]
    for (bx, by, col, tag) in boats:
        bc = Canvas(16, 40)
        bc.poly([(8, 0), (15, 10), (15, 38), (1, 38), (1, 10)], P[col])
        bc.poly([(8, 3), (13, 11), (13, 36), (3, 36), (3, 11)], shade(P[col], 0.92))
        bc.rect(4, 14, 8, 10, P["navy"] if tag != "dexboat" else P["teal"]); bc.rect(5, 15, 6, 4, P["cream"])
        bc.hline(1, 37, 15, shade(P[col], 0.6))
        paste(cv, bc.im, bx, by)
        md.solid(bx + 1, by, 15, 40)
    md.interact("boat", 1296, 880, 20, 24, "Лодка «Slice of Life»")
    md.zone("rayboat", 1490, 840, 40, 80)
    md.point("rayboat", 1507, 860)
    # твёрдые: океан (кроме мостков)
    md.solid(0, 806, 1296, 218); md.solid(1310, 940, 90, 84); md.solid(1414, 940, 86, 84); md.solid(1514, 940, 86, 84)
    md.solid(1250, 728, 46, 296); md.solid(1310, 728, 90, 212); md.solid(1414, 728, 86, 212); md.solid(1514, 728, 86, 212)
    md.solid(1296, 938, 14, 86); md.solid(1400, 938, 14, 86); md.solid(1500, 938, 14, 86)
    for x in range(30, 1250, 120): palm(cv, over, x, 696, 28)
    for x in range(90, 1250, 240): lamp(cv, over, lights, md, x, 700)
    # пляжные зонтики
    for (ux, uy, c) in [(200, 740, "rust"), (420, 760, "teal"), (760, 735, "pink"), (980, 770, "yellow")]:
        cv.ellipse(ux - 9, uy - 5, 18, 10, P[c]); cv.ellipse(ux - 5, uy - 3, 10, 6, shade(P[c], 1.15)); cv.px(ux, uy, P["dark"])
        cv.rect(ux + 4, uy + 6, 10, 4, P["cream"])

    # --- v1.53: жизнь пляжа и марины (только декор, без коллизий)
    RB = random.Random(153)
    # кнехты и спасательные круги вдоль мостков
    for (dx, dy, dw, dh) in docks:
        for yy in range(dy + 14, dy + dh - 6, 40):
            for sx in (dx - 3, dx + dw + 1):
                cv.rect(sx, yy, 3, 3, P["dark"]); cv.px(sx + 1, yy, P["grey"])
        cv.ellipse(dx + dw + 2, dy + 2, 8, 8, P["rust"]); cv.ellipse(dx + dw + 4, dy + 4, 4, 4, P["navy"])
        cv.px(dx + dw + 5, dy + 2, P["white"]); cv.px(dx + dw + 5, dy + 8, P["white"])
        # канат, свёрнутый бухтой
        cv.ellipse(dx + 2, dy + dh - 30, 9, 7, shade(P["tan"], 0.85)); cv.ellipse(dx + 4, dy + dh - 28, 5, 3, P["brown"])
    # ящики, бочки с топливом, сети на пирсе
    for (bx, by) in [(1262, 707), (1352, 709), (1452, 706), (1560, 708)]:
        cv.rect(bx, by, 10, 9, P["brown"]); cv.frame(bx, by, 10, 9, P["dbrown"]); cv.hline(bx + 1, by + 4, 8, P["dbrown"])
    for (bx, by) in [(1276, 709), (1572, 712)]:
        cv.ellipse(bx, by, 8, 8, P["blue"]); cv.ellipse(bx + 2, by + 2, 4, 4, shade(P["blue"], 0.7))
    for i in range(14):
        cv.px(1470 + RB.randrange(0, 16), 709 + RB.randrange(0, 10), P["dgreen"])
    # пляж: полотенца, замок из песка, мяч, сумка-холодильник, ракушки, следы
    for (tx, ty, c) in [(260, 752, "teal"), (520, 772, "pink"), (820, 748, "yellow"), (1040, 778, "blue")]:
        cv.rect(tx, ty, 16, 7, P[c])
        for k in range(0, 16, 4): cv.vline(tx + k, ty, 7, shade(P[c], 1.2))
    for (cx, cy) in [(340, 786), (1160, 784)]:
        cv.rect(cx, cy, 8, 5, shade(P["tan"], 0.85)); cv.rect(cx + 2, cy - 3, 4, 3, shade(P["tan"], 0.8)); cv.px(cx + 3, cy - 4, P["rust"])
    cv.ellipse(700, 785, 6, 6, P["white"]); cv.px(702, 786, P["rust"]); cv.px(703, 788, P["blue"])
    cv.rect(920, 770, 9, 6, P["blue"]); cv.rect(920, 770, 9, 2, P["white"])
    for _ in range(60):
        cv.px(RB.randrange(10, 1240), RB.randrange(790, 799), RB.choice([P["cream"], P["white"], P["pink"]]))
    for k in range(12):   # цепочка следов к воде
        fx, fy = 470 + k * 3 + (2 if k % 2 else 0), 712 + k * 7
        cv.px(fx, fy, shade(P["tan"], 0.8)); cv.px(fx, fy + 1, shade(P["tan"], 0.8))
    # водоросли и коряги у кромки
    for _ in range(18):
        sx = RB.randrange(10, 1230)
        cv.rect(sx, 796 + RB.randrange(0, 3), RB.randrange(3, 8), 1, P["dgreen"])
    for sx in (150, 640, 1010):
        cv.rect(sx, 794, 14, 2, P["dbrown"]); cv.px(sx + 4, 793, P["dbrown"])

    # --- плотность: доп. дома
    grass(cv, 48, 48, 150, 110, "olive")
    building(cv, lights, md, 60, 60, 90, 40, 30, roof="stone", fac="cream", win="navy", deco="tile", floors=1, lit=0.4)
    building(cv, lights, md, 300, 54, 70, 44, 30, roof="tan", fac="teal", win="ink", deco="tile", floors=1, lit=0.4)
    building(cv, lights, md, 456, 380, 96, 46, 44, roof="stone", fac="cream", win="navy", floors=2, lit=0.4)
    building(cv, lights, md, 1268, 374, 84, 44, 40, roof="tan", fac="pink", win="navy", deco="tile", floors=2, lit=0.35)
    building(cv, lights, md, 1446, 374, 96, 40, 40, roof="stone", fac="cream", win="navy", deco="tile", floors=2, lit=0.35)
    building(cv, lights, md, 724, 384, 66, 40, 40, roof="cream", fac="teal", win="navy", floors=2, lit=0.4)
    street_props(cv, over, lights, md)
    # вышка спасателей
    tw = Canvas(30, 34)
    tw.rect(4, 20, 2, 14, P["cream"]); tw.rect(24, 20, 2, 14, P["cream"]); tw.rect(14, 24, 2, 10, P["cream"])
    tw.rect(2, 8, 26, 14, P["pink"]); tw.rect(5, 11, 20, 6, P["teal"]); tw.poly([(0, 9), (15, 1), (30, 9)], P["yellow"])
    tw.rect(18, 22, 10, 2, P["cream"])
    paste(cv, tw.im, 600, 712); md.solid(602, 728, 26, 12)
    for (ux, uy, c) in [(120, 770, "teal"), (880, 745, "rust"), (1100, 760, "pink")]:
        cv.ellipse(ux - 9, uy - 5, 18, 10, P[c]); cv.ellipse(ux - 5, uy - 3, 10, 6, shade(P[c], 1.15)); cv.px(ux, uy, P["dark"])
        cv.rect(ux + 4, uy + 6, 10, 4, P["cream"])

    # машина Декстера
    dex = car_sprite("navy", True); paste(cv, dex, 236, 640); md.solid(237, 641, 16, 8)
    md.interact("car", 232, 636, 26, 18, "Машина Декстера")
    # фонари вдоль дорог
    for x in range(64, 1560, 160):
        if 852 < x < 1196: continue
        lamp(cv, over, lights, md, x, 352 - 2)
    # края карты
    md.solid(-20, -20, W + 40, 20); md.solid(-20, H, W + 40, 20); md.solid(-20, 0, 20, H); md.solid(W, 0, 20, H)

    # свет фонарей в слой света
    for (lx, ly) in md.d["lamps"]:
        for r in range(34, 0, -2):
            a = int(70 * (1 - r / 34) ** 1.4)
            lights.d.ellipse([lx - r, ly + 8 - r * 0.55, lx + r, ly + 8 + r * 0.55], fill=(255, 214, 150, a))

    # точки спавна и маршруты
    md.spawn("start", 200, 628)
    S = {"apt": (200, 626), "metro": (676, 306), "carwash": (1132, 306), "abandoned": (1372, 306), "rayhouse": (1350, 626),
         "raygarage": (1446, 626), "bar": (630, 626), "bar_back": (708, 548), "rita": (122, 306), "car": (246, 664), "boat": (1303, 870)}
    for k, (x, y) in S.items(): md.spawn(k, x, y)
    md.path("ray_home_work", [(1350, 622), (1350, 628), (1244, 628), (1244, 348), (1132, 348), (1132, 308), (1132, 300)])
    md.path("ray_work_home", list(reversed(md.d["paths"]["ray_home_work"])))
    md.path("ray_home_bar", [(1350, 622), (1350, 628), (630, 628), (630, 620)])
    md.path("ray_bar_home", list(reversed(md.d["paths"]["ray_home_bar"])))
    md.path("ray_home_marina", [(1350, 622), (1350, 668), (1440, 668), (1440, 690), (1507, 690), (1507, 716), (1507, 860)])
    md.path("ray_marina_home", list(reversed(md.d["paths"]["ray_home_marina"])))
    md.path("patrol", [(416, 336), (1232, 336), (1232, 640), (400, 640)])
    def loop(x0, y0, x1, y1): return [(x0 - 8, y0 - 8), (x1 + 8, y0 - 8), (x1 + 8, y1 + 8), (x0 - 8, y1 + 8)]
    for i, (k, b) in enumerate(blocks.items()):
        md.path("civ_" + k, loop(*b))
    md.path("civ_beach", [(60, 690), (1240, 690)])
    md.path("civ_park", [(1023, 364), (1023, 610), (860, 486), (1190, 486)])
    # трафик: правостороннее движение
    md.d["traffic"] = [
        [[-30, 336], [1630, 336]], [[1630, 320], [-30, 320]], [[-30, 656], [1630, 656]], [[1630, 640], [-30, 640]],
        [[400, -30], [400, 656], [1630, 656]], [[1630, 640], [832, 640], [832, -30]], [[1216, -30], [1216, 640], [-30, 640]],
        [[-30, 656], [416, 656], [416, -30]], [[-30, 20], [1630, 20]], [[1232, 656], [1232, -30]], [[816, -30], [816, 336], [1630, 336]],
    ]
    # --- v1.48: жизнь улиц — масляные пятна, заплатки, трещины, мусор, ливнёвки
    RS = random.Random(148)
    for _ in range(70):   # масляные пятна и следы шин на полосах
        if RS.random() < 0.6:
            a, b = RS.choice(HR); ox, oy = RS.randrange(10, W - 30), RS.randrange(a + 12, b - 14)
        else:
            a, b = RS.choice(VR); ox, oy = RS.randrange(a + 12, b - 14), RS.randrange(50, 640)
        cv.ellipse(ox, oy, RS.randrange(4, 10), RS.randrange(2, 5), shade(road, RS.uniform(0.72, 0.82)))
    for _ in range(18):   # асфальтовые заплатки
        a, b = RS.choice(HR[1:]); ox, oy = RS.randrange(20, W - 60), RS.randrange(a + 12, b - 20)
        pw, ph = RS.randrange(14, 34), RS.randrange(6, 12)
        cv.rect(ox, oy, pw, ph, shade(road, 0.9)); cv.frame(ox, oy, pw, ph, shade(road, 0.8))
    def crack(x, y, n):
        for i in range(n):
            cv.px(x, y, shade(walk, 0.78)); x += RS.choice([-1, 0, 1, 1]); y += RS.choice([0, 1, 1, -1])
    for (a, b) in HR:
        for _ in range(26):
            yy = RS.choice([a + 2, b - 6]) if a > 0 else b - 6
            crack(RS.randrange(10, W - 10), yy, RS.randrange(3, 7))
    for (a, b) in VR:
        for _ in range(12):
            xx = RS.choice([a + 2, b - 6]) if a > 0 else b - 6
            if xx < W: crack(xx, RS.randrange(50, 640), RS.randrange(3, 7))
    litter_cols = [P["white"], P["cream"], P["rust"], P["yellow"], P["teal"], P["pink"]]
    for (a, b) in HR:
        for _ in range(40):   # мусор у бордюров: стаканчики, бумажки, окурки
            yy = RS.choice([a + 8 + 2, b - 10]) if a > 0 else b - 10
            xx = RS.randrange(6, W - 6); c = RS.choice(litter_cols)
            if RS.random() < 0.5: cv.rect(xx, yy, 2, 1, c)
            else: cv.px(xx, yy, c); cv.px(xx + 1, yy + 1, shade(c, 0.8))
    for (a, b) in HR[1:]:
        for x in range(60, W - 40, 180):   # ливнёвки у бордюра
            for yy in (a + 10, b - 12):
                cv.rect(x, yy, 8, 3, P["dark"])
                for k in range(1, 8, 2): cv.vline(x + k, yy, 3, P["black"])
    save(cv.im, "maps", "city.png"); save(over.im, "maps", "city_over.png"); save(lights.im, "maps", "city_lights.png")
    save_json(md.d, "maps", "city.json")
    # миникарта
    mini = cv.im.copy(); mini.alpha_composite(over.im); mini = mini.resize((W // 4, H // 4), Image.LANCZOS)
    save(mini, "maps", "city_mini.png")
    return md

# ================================================================ ИНТЕРЬЕРЫ
class Interior:
    def __init__(self, name, w, h, floor="wood", wall="cream"):
        self.name = name; self.w, self.h = w, h
        self.cv = Canvas(w, h, P["black"]); self.over = Canvas(w, h); self.lights = Canvas(w, h)
        self.md = MapData(name, w, h)
        self.floor_kind = floor; self.wall = wall
    def room(self, x, y, w, h, floor=None, wall=None, wall_h=22):
        """Комната: пол (x,y,w,h), над ним стенка высотой wall_h."""
        fk = floor or self.floor_kind; wc = P[wall or self.wall]
        cv = self.cv
        if fk == "wood":
            cv.rect(x, y, w, h, P["brown"])
            for yy in range(y, y + h, 4):
                cv.hline(x, yy, w, P["dbrown"])
                off = (yy // 4) * 7 % 23
                for xx in range(x + off, x + w, 23): cv.vline(xx, yy, 4, P["dbrown"])
            cv.speckle(x, y, w, h, [shade(P["brown"], 1.08)], 0.04)
        elif fk == "tile":
            cv.rect(x, y, w, h, P["cream"])
            for yy in range(y, y + h, 8): cv.hline(x, yy, w, P["sand"])
            for xx in range(x, x + w, 8): cv.vline(xx, y, h, P["sand"])
        elif fk == "lab":
            cv.rect(x, y, w, h, P["sand"])
            for yy in range(y, y + h, 10): cv.hline(x, yy, w, shade(P["sand"], 0.92))
            for xx in range(x, x + w, 10): cv.vline(xx, y, h, shade(P["sand"], 0.92))
        elif fk == "concrete":
            cv.rect(x, y, w, h, P["grey"]); cv.speckle(x, y, w, h, [P["stone"], P["dark"]], 0.07)
        elif fk == "dirty":
            cv.rect(x, y, w, h, P["dbrown"]); cv.speckle(x, y, w, h, [P["brown"], P["grey"], P["ink"], P["olive"]], 0.12)
            for yy in range(y, y + h, 5): cv.hline(x, yy, w, shade(P["dbrown"], 0.85))
        elif fk == "carpet":
            cv.rect(x, y, w, h, P["wine"]); cv.speckle(x, y, w, h, [shade(P["wine"], 1.15), shade(P["wine"], 0.85)], 0.1)
        # стена сверху
        cv.rect(x, y - wall_h, w, wall_h, wc)
        cv.speckle(x, y - wall_h, w, wall_h, [shade(wc, 0.95)], 0.05)
        cv.hline(x, y - 3, w, shade(wc, 0.7)); cv.hline(x, y - 2, w, shade(wc, 0.55))
        cv.hline(x, y - wall_h, w, shade(wc, 1.08))
        # контур
        cv.rect(x - 4, y - wall_h - 4, w + 8, 4, P["ink"]); cv.rect(x - 4, y - wall_h, 4, h + wall_h, P["ink"])
        cv.rect(x + w, y - wall_h, 4, h + wall_h, P["ink"]); cv.rect(x - 4, y + h, w + 8, 4, P["ink"])
        md = self.md
        md.solid(x - 4, y - wall_h - 4, w + 8, wall_h + 4 + 6)
        md.solid(x - 4, y - wall_h, 4, h + wall_h); md.solid(x + w, y - wall_h, 4, h + wall_h); md.solid(x - 4, y + h, w + 8, 4)
    def opening(self, x, y, w, h):
        """Проём в стене (стираем контур/твёрдое) — рисуем пол."""
        self.cv.rect(x, y, w, h, P["dark"])
        self.md.d["solids"] = [s for s in self.md.d["solids"] if not (s[0] < x + w and x < s[0] + s[2] and s[1] < y + h and y < s[1] + s[3]) or (s[2] > 40 and s[3] > 40 and False)]
    def cut_solid(self, x, y, w, h):
        out = []
        for s in self.md.d["solids"]:
            sx, sy, sw, sh = s
            if not (sx < x + w and x < sx + sw and sy < y + h and y < sy + sh):
                out.append(s); continue
            # разрезать прямоугольник на части вне (x,y,w,h)
            if sy < y: out.append([sx, sy, sw, y - sy])
            if sy + sh > y + h: out.append([sx, y + h, sw, sy + sh - (y + h)])
            ty0, ty1 = max(sy, y), min(sy + sh, y + h)
            if sx < x: out.append([sx, ty0, x - sx, ty1 - ty0])
            if sx + sw > x + w: out.append([x + w, ty0, sx + sw - (x + w), ty1 - ty0])
        self.md.d["solids"] = [s for s in out if s[2] > 0 and s[3] > 0]
    def doorway_bottom(self, x, y, w, label, to, spawn, id="exit"):
        self.cv.rect(x, y, w, 4, P["dark"]); self.cv.rect(x + 1, y + 1, w - 2, 2, P["stone"])
        self.cut_solid(x, y, w, 4)
        self.md.solid(x - 2, y + 7, w + 4, 30)
        self.md.door(id, x, y - 2, w, 10, to, spawn, label)
    def inner_door(self, x, y, w, h):
        """Проход между комнатами."""
        self.cv.rect(x, y, w, h, P["dbrown"]); self.cut_solid(x, y, w, h)
    def furn(self, kind, x, y, solid=True, **kw):
        cv = self.cv; md = self.md
        if kind == "bed":
            cv.rect(x, y, 26, 40, P["dbrown"]); cv.rect(x + 1, y + 1, 24, 38, P[kw.get("col", "navy")])
            cv.rect(x + 2, y + 2, 22, 9, P["white"]); cv.rect(x + 4, y + 3, 8, 6, P["cream"]); cv.rect(x + 14, y + 3, 8, 6, P["cream"])
            cv.hline(x + 1, y + 13, 24, shade(P[kw.get("col", "navy")], 1.3)); size = (26, 40)
        elif kind == "sofa":
            c = P[kw.get("col", "teal")]
            cv.rect(x, y, 44, 16, shade(c, 0.7)); cv.rect(x + 2, y + 5, 40, 10, c); cv.rect(x, y + 4, 4, 12, shade(c, 0.8)); cv.rect(x + 40, y + 4, 4, 12, shade(c, 0.8))
            cv.hline(x + 2, y + 9, 40, shade(c, 0.85)); size = (44, 16)
        elif kind == "tv":
            cv.rect(x, y, 30, 8, P["dbrown"]); cv.rect(x + 3, y - 14, 24, 15, P["black"]); cv.rect(x + 5, y - 12, 20, 11, P["navy"])
            cv.px(x + 8, y - 10, P["blue"]); size = (30, 8)
            self.lights.rect(x + 2, y - 15, 26, 30, (120, 150, 255, 40))
        elif kind == "table":
            c = P[kw.get("col", "brown")]
            cv.rect(x, y, kw.get("w", 30), kw.get("h", 18), c); cv.frame(x, y, kw.get("w", 30), kw.get("h", 18), shade(c, 0.65))
            cv.hline(x + 1, y + 1, kw.get("w", 30) - 2, shade(c, 1.2)); size = (kw.get("w", 30), kw.get("h", 18))
        elif kind == "counter":
            w_ = kw.get("w", 60); c = P[kw.get("col", "cream")]
            cv.rect(x, y, w_, 14, shade(c, 0.75)); cv.rect(x, y, w_, 9, c); cv.hline(x, y + 9, w_, shade(c, 0.5)); size = (w_, 14)
        elif kind == "fridge":
            cv.rect(x, y - 10, 14, 24, P["white"]); cv.frame(x, y - 10, 14, 24, P["stone"]); cv.hline(x, y - 1, 14, P["stone"])
            cv.rect(x + 11, y - 7, 1, 4, P["grey"]); size = (14, 14)
        elif kind == "shelf":
            w_ = kw.get("w", 34)
            cv.rect(x, y - 18, w_, 26, P["dbrown"])
            for i in range(3):
                cv.hline(x, y - 12 + i * 7, w_, P["brown"])
                for j in range(x + 2, x + w_ - 2, 4): cv.rect(j, y - 17 + i * 7, 2, 5, R.choice([P["rust"], P["cream"], P["teal"], P["navy"], P["tan"], P["green"]]))
            size = (w_, 8)
        elif kind == "desk":
            cv.rect(x, y, 36, 16, P["stone"]); cv.frame(x, y, 36, 16, P["grey"])
            cv.rect(x + 8, y - 8, 16, 11, P["dark"]); cv.rect(x + 9, y - 7, 14, 8, P["blue"]); cv.rect(x + 14, y + 3, 4, 2, P["dark"])
            self.lights.rect(x + 6, y - 10, 20, 16, (120, 170, 255, 50)); size = (36, 16)
        elif kind == "bench":
            w_ = kw.get("w", 60)
            cv.rect(x, y, w_, 16, P["white"]); cv.frame(x, y, w_, 16, P["stone"]); cv.hline(x, y + 15, w_, P["grey"])
            for j in range(x + 6, x + w_ - 8, 18):
                cv.rect(j, y + 3, 6, 6, P["grey"]); cv.rect(j + 2, y + 1, 2, 4, P["dark"])  # микроскопы/приборы
                cv.rect(j + 9, y + 5, 3, 4, R.choice([P["blood"], P["teal"], P["yellow"]]))
            size = (w_, 16)
        elif kind == "lightbox":
            cv.rect(x, y, 34, 22, P["dark"]); cv.rect(x + 2, y + 2, 30, 18, P["cream"])
            for _ in range(8): cv.px(x + R.randrange(4, 30), y + R.randrange(4, 18), P["blood"])
            self.lights.rect(x, y, 34, 22, (255, 255, 230, 60)); size = (34, 22)
        elif kind == "plant":
            cv.rect(x + 2, y + 4, 6, 6, P["rust"]); over_ = self.over
            over_.ellipse(x - 2, y - 8, 14, 13, P["dgreen"]); over_.ellipse(x, y - 7, 10, 9, P["olive"]); size = (10, 10)
        elif kind == "barcounter":
            w_ = kw.get("w", 160)
            cv.rect(x, y, w_, 16, P["dbrown"]); cv.rect(x, y, w_, 6, P["brown"]); cv.hline(x, y + 6, w_, P["tan"])
            for j in range(x + 4, x + w_ - 4, 7):
                cv.rect(j, y - 26, 2, 6, R.choice([P["green"], P["rust"], P["cream"], P["teal"], P["yellow"]]))
            cv.rect(x, y - 20, w_, 2, P["dbrown"]); size = (w_, 16)
        elif kind == "stool":
            cv.ellipse(x, y, 7, 6, P["rust"]); cv.px(x + 3, y + 5, P["dark"]); size = (7, 6); solid = False
        elif kind == "booth":
            cv.rect(x, y, 40, 30, P["wine"]); cv.rect(x + 4, y + 8, 32, 14, P["dbrown"]); cv.hline(x + 4, y + 8, 32, P["brown"])
            cv.rect(x + 14, y + 11, 3, 4, P["yellow"]); cv.rect(x + 22, y + 12, 3, 3, P["cream"]); size = (40, 30)
        elif kind == "pool":
            cv.rect(x, y, 50, 28, P["dbrown"]); cv.rect(x + 3, y + 3, 44, 22, P["dgreen"])
            for (bx, by) in [(x + 10, y + 10), (x + 30, y + 14), (x + 34, y + 9)]: cv.px(bx, by, P["cream"])
            size = (50, 28)
        elif kind == "car":
            im = car_sprite(kw.get("col", "wine")).resize((20, 36), Image.NEAREST)
            if kw.get("horiz"): im = im.rotate(90, expand=True)
            paste(cv, im, x, y); size = im.size
        elif kind == "brushes":
            cv.rect(x, y, 14, 60, P["navy"]); cv.speckle(x, y, 14, 60, [P["blue"], P["cream"], P["teal"]], 0.4); size = (14, 60)
        elif kind == "safe":
            cv.rect(x, y - 6, 16, 18, P["grey"]); cv.frame(x, y - 6, 16, 18, P["dark"]); cv.ellipse(x + 5, y - 1, 6, 6, P["stone"]); size = (16, 12)
        elif kind == "cabinet":
            cv.rect(x, y - 12, 14, 22, P["stone"]); cv.frame(x, y - 12, 14, 22, P["grey"])
            for i in range(3): cv.hline(x + 2, y - 9 + i * 6, 10, P["grey"])
            size = (14, 10)
        elif kind == "mattress":
            cv.rect(x, y, 28, 16, P["tan"]); cv.speckle(x, y, 28, 16, [P["brown"], P["dbrown"]], 0.25); size = (28, 16); solid = False
        elif kind == "debris":
            for _ in range(10): cv.rect(x + R.randrange(0, 24), y + R.randrange(0, 12), R.randrange(2, 6), R.randrange(1, 3), R.choice([P["brown"], P["grey"], P["stone"], P["dbrown"]]))
            size = (28, 14); solid = False
        elif kind == "wardrobe":
            cv.rect(x, y - 16, 26, 26, P["dbrown"]); cv.vline(x + 13, y - 15, 24, P["ink"]); cv.px(x + 11, y - 4, P["tan"]); cv.px(x + 15, y - 4, P["tan"]); size = (26, 10)
        elif kind == "kit":
            cv.rect(x, y - 14, 22, 22, P["grey"]); cv.frame(x, y - 14, 22, 22, P["dark"])
            cv.rect(x + 3, y - 11, 16, 7, P["white"]); cv.rect(x + 3, y - 2, 16, 6, P["stone"]); size = (22, 8)
        elif kind == "slidebox":
            cv.rect(x, y, 16, 8, P["dbrown"]); cv.rect(x + 1, y + 1, 14, 3, P["brown"])
            for j in range(x + 2, x + 14, 2): cv.px(j, y + 2, P["blood"])
            size = (16, 8)
        elif kind == "window":
            w_ = kw.get("w", 20)
            cv.rect(x, y, w_, 12, P["navy"]); cv.frame(x, y, w_, 12, P["cream"]); cv.vline(x + w_ // 2, y, 12, P["cream"])
            if kw.get("boarded"):
                for i in range(3): cv.rect(x - 1, y + 1 + i * 4, w_ + 2, 2, P["brown"])
            size = (0, 0); solid = False
        elif kind == "photo":
            cv.rect(x, y, 8, 10, P["cream"]); cv.rect(x + 1, y + 1, 6, 6, P["stone"]); size = (0, 0); solid = False
        elif kind == "coffee":
            cv.rect(x, y, 22, 12, P["stone"]); cv.rect(x + 3, y - 10, 10, 12, P["dark"]); cv.rect(x + 5, y - 8, 6, 3, P["rust"]); size = (22, 12)
        elif kind == "rug":
            cv.rect(x, y, kw["w"], kw["h"], P[kw.get("col", "rust")]); cv.frame(x + 2, y + 2, kw["w"] - 4, kw["h"] - 4, P["tan"]); size = (0, 0); solid = False
        elif kind == "armchair":
            c = P[kw.get("col", "wine")]
            cv.rect(x, y, 18, 16, shade(c, 0.7)); cv.rect(x + 2, y + 5, 14, 10, c); cv.rect(x, y + 4, 3, 12, shade(c, 0.85)); cv.rect(x + 15, y + 4, 3, 12, shade(c, 0.85))
            cv.hline(x + 3, y + 6, 12, shade(c, 1.15)); size = (18, 16)
        elif kind == "floorlamp":
            cv.rect(x + 3, y + 8, 4, 2, P["dark"]); cv.vline(x + 5, y - 10, 18, P["grey"])
            self.over.rect(x, y - 16, 10, 7, P["cream"]); self.over.hline(x, y - 10, 10, shade(P["cream"], 0.8))
            for r in range(26, 0, -3): self.lights.d.ellipse([x + 5 - r, y - 6 - r * 0.7, x + 5 + r, y - 6 + r * 0.7], fill=(255, 220, 160, int(26 * (1 - r / 26))))
            size = (10, 4)
        elif kind == "bookshelf":
            w_ = kw.get("w", 34)
            cv.rect(x, y - 18, w_, 26, P["dbrown"]); cv.frame(x, y - 18, w_, 26, shade(P["dbrown"], 0.6))
            for row in range(3):
                yy = y - 16 + row * 8; cv.hline(x + 1, yy + 7, w_ - 2, shade(P["dbrown"], 0.6)); bx = x + 2
                while bx < x + w_ - 3:
                    bw = R.randrange(2, 4); cv.rect(bx, yy + R.randrange(0, 2), bw, 6, R.choice([P["rust"], P["navy"], P["olive"], P["cream"], P["wine"], P["tan"]])); bx += bw + R.randrange(0, 2)
            size = (w_, 8)
        elif kind == "nightstand":
            cv.rect(x, y, 12, 10, P["brown"]); cv.frame(x, y, 12, 10, shade(P["brown"], 0.6)); cv.hline(x + 2, y + 5, 8, shade(P["brown"], 0.6))
            cv.rect(x + 3, y - 4, 5, 4, P["cream"]); cv.px(x + 5, y - 5, P["yellow"])
            for r in range(14, 0, -2): self.lights.d.ellipse([x + 5 - r, y - 2 - r * 0.7, x + 5 + r, y - 2 + r * 0.7], fill=(255, 210, 150, int(22 * (1 - r / 14))))
            size = (12, 10)
        elif kind == "stove":
            cv.rect(x, y, 18, 14, P["white"]); cv.frame(x, y, 18, 14, P["stone"])
            for (ox, oy) in [(3, 2), (11, 2), (3, 7), (11, 7)]: cv.ellipse(x + ox, y + oy, 5, 4, P["dark"])
            size = (18, 14)
        elif kind == "sink":
            cv.rect(x, y, 14, 9, P["stone"]); cv.rect(x + 2, y + 2, 10, 5, P["grey"]); cv.px(x + 7, y + 1, P["white"]); size = (0, 0); solid = False
        elif kind == "chair":
            c = P[kw.get("col", "brown")]
            cv.rect(x, y, 9, 9, c); cv.rect(x, y - 4, 9, 4, shade(c, 0.75)); size = (9, 9)
        elif kind == "boxes":
            for (ox, oy, bw, bh) in [(0, 6, 12, 10), (10, 8, 10, 8), (3, 0, 10, 8)]:
                cv.rect(x + ox, y + oy, bw, bh, P["tan"]); cv.frame(x + ox, y + oy, bw, bh, P["brown"]); cv.hline(x + ox + 1, y + oy + bh // 2, bw - 2, P["brown"])
            size = (22, 16)
        elif kind == "barrel":
            cv.ellipse(x, y, 14, 14, P["rust"]); cv.ellipse(x + 2, y + 2, 10, 10, shade(P["rust"], 0.7)); cv.ellipse(x + 4, y + 4, 6, 6, P["ink"]); size = (14, 14)
        elif kind == "brokenchair":
            cv.rect(x, y + 3, 9, 3, P["brown"]); cv.rect(x + 1, y + 7, 2, 4, P["dbrown"]); cv.rect(x + 10, y, 2, 9, P["dbrown"]); cv.rect(x + 3, y - 2, 7, 2, P["brown"]); size = (0, 0); solid = False
        elif kind == "bottles":
            for i in range(6): cv.rect(x + R.randrange(0, 20), y + R.randrange(0, 10), 2, 4, R.choice([P["dgreen"], P["brown"], P["cream"]]))
            size = (0, 0); solid = False
        elif kind == "graffiti":
            for i in range(kw.get("n", 14)):
                cv.rect(x + R.randrange(0, kw.get("w", 50)), y + R.randrange(0, 12), R.randrange(2, 7), 2, R.choice([P["pink"], P["teal"], P["yellow"], P["rust"]]))
            size = (0, 0); solid = False
        elif kind == "stains":
            for i in range(kw.get("n", 8)): cv.ellipse(x + R.randrange(0, kw.get("w", 60)), y + R.randrange(0, kw.get("h", 30)), R.randrange(4, 12), R.randrange(2, 6), R.choice([(78, 58, 44, 255), (70, 62, 40, 255), (84, 52, 44, 255)]))
            size = (0, 0); solid = False
        elif kind == "bartable":
            cv.ellipse(x, y, 16, 12, P["dbrown"]); cv.ellipse(x + 2, y + 1, 12, 8, P["brown"]); cv.px(x + 7, y + 4, P["cream"]); cv.px(x + 9, y + 5, P["tan"])
            cv.ellipse(x - 7, y + 3, 7, 6, P["wine"]); cv.ellipse(x + 16, y + 3, 7, 6, P["wine"]); size = (16, 10)
        elif kind == "jukebox":
            cv.rect(x, y - 14, 18, 22, P["wine"]); cv.ellipse(x, y - 18, 18, 10, P["rust"]); cv.rect(x + 3, y - 10, 12, 6, P["yellow"])
            for i in range(3): cv.hline(x + 3, y - 2 + i * 2, 12, P["pink"])
            for r in range(20, 0, -3): self.lights.d.ellipse([x + 9 - r, y - 6 - r * 0.7, x + 9 + r, y - 6 + r * 0.7], fill=(255, 120, 200, int(30 * (1 - r / 20))))
            size = (18, 8)
        elif kind == "dartboard":
            cv.ellipse(x, y, 12, 12, P["black"]); cv.ellipse(x + 2, y + 2, 8, 8, P["cream"]); cv.ellipse(x + 4, y + 4, 4, 4, P["rust"]); size = (0, 0); solid = False
        elif kind == "microscope":
            cv.rect(x, y + 6, 8, 2, P["dark"]); cv.vline(x + 5, y, 7, P["grey"]); cv.rect(x + 2, y, 6, 2, P["dark"]); cv.px(x + 3, y + 4, P["stone"]); size = (0, 0); solid = False
        elif kind == "watercooler":
            cv.rect(x, y, 10, 12, P["white"]); cv.frame(x, y, 10, 12, P["stone"]); cv.ellipse(x + 1, y - 9, 8, 10, (140, 190, 230, 255)); cv.px(x + 4, y + 4, P["blue"]); size = (10, 12)
        elif kind == "corkboard":
            w_ = kw.get("w", 40)
            cv.rect(x, y, w_, 14, P["brown"]); cv.frame(x, y, w_, 14, P["dbrown"])
            for i in range(6): cv.rect(x + 2 + R.randrange(0, w_ - 8), y + 2 + R.randrange(0, 8), 5, 4, R.choice([P["cream"], P["white"], P["yellow"]]))
            size = (0, 0); solid = False
        elif kind == "toolbench":
            cv.rect(x, y, 30, 12, P["dbrown"]); cv.frame(x, y, 30, 12, shade(P["dbrown"], 0.6)); cv.rect(x + 2, y - 8, 26, 7, P["grey"])
            for i in range(5): cv.vline(x + 4 + i * 5, y - 7, 5, R.choice([P["rust"], P["stone"], P["yellow"]]))
            size = (30, 12)
        elif kind == "puddles":
            for i in range(kw.get("n", 6)):
                pw, ph = R.randrange(8, 20), R.randrange(3, 7); px_, py_ = x + R.randrange(0, kw.get("w", 60)), y + R.randrange(0, kw.get("h", 30))
                cv.ellipse(px_, py_, pw, ph, (92, 108, 120, 255)); cv.ellipse(px_ + 2, py_ + 1, max(2, pw - 6), max(1, ph - 3), (120, 142, 156, 255))
                cv.px(px_ + pw // 3, py_ + 1, (200, 220, 230, 255))
            size = (0, 0); solid = False
        elif kind == "drain":
            cv.rect(x, y, 14, 6, P["dark"]); cv.frame(x, y, 14, 6, P["grey"])
            for i in range(1, 7): cv.vline(x + i * 2, y + 1, 4, P["black"])
            size = (0, 0); solid = False
        elif kind == "hosereel":
            cv.rect(x, y, 4, 14, P["grey"]); cv.ellipse(x - 4, y + 1, 12, 12, P["yellow"]); cv.ellipse(x - 1, y + 4, 6, 6, P["ink"])
            cv.hline(x + 6, y + 13, 10, P["yellow"]); cv.hline(x + 14, y + 14, 8, P["yellow"]); size = (8, 14)
        elif kind == "bucket":
            cv.rect(x, y, 8, 8, P["blue"]); cv.frame(x, y, 8, 8, shade(P["blue"], 0.6)); cv.hline(x + 1, y + 1, 6, (150, 190, 220, 255)); cv.hline(x, y - 2, 8, P["grey"]); size = (8, 8)
        elif kind == "tires":
            for i in range(3):
                cv.ellipse(x, y - i * 4, 16, 10, P["black"]); cv.ellipse(x + 4, y + 2 - i * 4, 8, 5, P["dark"])
            size = (16, 10)
        elif kind == "soap":
            for i, c in enumerate([P["pink"], P["teal"], P["yellow"]]):
                cv.rect(x + i * 8, y, 7, 11, c); cv.frame(x + i * 8, y, 7, 11, shade(c, 0.6)); cv.rect(x + i * 8 + 2, y - 2, 3, 2, P["white"]); cv.hline(x + i * 8 + 1, y + 5, 5, P["white"])
            size = (24, 11)
        elif kind == "vacuum":
            cv.rect(x, y - 10, 12, 20, P["rust"]); cv.frame(x, y - 10, 12, 20, shade(P["rust"], 0.6)); cv.rect(x + 2, y - 7, 8, 4, P["yellow"])
            cv.px(x + 5, y - 1, P["white"]); cv.hline(x + 12, y + 4, 6, P["black"]); cv.vline(x + 17, y + 4, 8, P["black"]); size = (12, 10)
        elif kind == "sign":
            w_ = kw.get("w", 60)
            cv.rect(x, y, w_, 12, P["ink"]); cv.frame(x, y, w_, 12, P[kw.get("col", "teal")])
            cx = x + 4
            while cx < x + w_ - 6:
                cv.rect(cx, y + 3, 4, 6, P["cream"]); cx += 6
            for r in range(26, 0, -4): self.lights.d.ellipse([x + w_ / 2 - r - w_ / 2, y + 6 - r * 0.5, x + w_ / 2 + r + w_ / 2, y + 6 + r * 0.5], fill=(120, 230, 220, int(22 * (1 - r / 26))))
            size = (0, 0); solid = False
        elif kind == "ceilingfan_shadow":
            for a in range(4):
                import math
                ang = a * math.pi / 2 + 0.4
                self.over.poly([(x, y), (x + int(22 * math.cos(ang) - 3 * math.sin(ang)), y + int(22 * math.sin(ang) + 3 * math.cos(ang))), (x + int(22 * math.cos(ang) + 3 * math.sin(ang)), y + int(22 * math.sin(ang) - 3 * math.cos(ang)))], (0, 0, 0, 28))
            size = (0, 0); solid = False
        else:
            raise ValueError(kind)
        if solid and size[0] and size[1]:
            md.solid(x, y + (2 if kind not in ("bed", "pool", "booth", "car", "brushes") else 0), size[0], max(2, size[1] - 2))
        return size
    def save(self):
        save(self.cv.im, "maps", self.name + ".png"); save(self.over.im, "maps", self.name + "_over.png")
        save(self.lights.im, "maps", self.name + "_lights.png"); save_json(self.md.d, "maps", self.name + ".json")

def gen_apt():
    it = Interior("apt", 400, 250, floor="wood", wall="cream")
    it.room(24, 48, 210, 176)
    it.room(246, 48, 130, 176, floor="carpet", wall="teal")
    it.inner_door(234, 150, 12, 26)
    it.furn("counter", 30, 50, w=70); it.furn("fridge", 104, 54)
    it.furn("sofa", 60, 140, col="navy"); it.furn("tv", 66, 110); it.furn("rug", 50, 132, w=90, h=50, col="dbrown")
    it.furn("table", 150, 70, w=34, h=20); it.furn("plant", 206, 60)
    it.furn("window", 130, 30, w=24); it.furn("window", 300, 30, w=24)
    it.furn("bed", 330, 70, col="navy"); it.furn("wardrobe", 252, 60); it.furn("kit", 252, 188)
    it.furn("table", 300, 190, w=40, h=16, col="dbrown"); it.furn("slidebox", 312, 191)
    # детали v1.33
    it.furn("stove", 30, 66); it.furn("sink", 60, 52)
    it.furn("chair", 156, 92); it.furn("chair", 172, 92)
    it.furn("armchair", 150, 150, col="wine"); it.furn("floorlamp", 196, 146)
    it.furn("bookshelf", 176, 200, w=40); it.furn("boxes", 30, 196)
    it.furn("nightstand", 362, 72); it.furn("rug", 300, 120, w=60, h=36, col="navy")
    it.furn("chair", 344, 176, col="dbrown")
    it.doorway_bottom(120, 224, 24, "Выйти на улицу", "city", "apt")
    md = it.md
    md.interact("bed", 326, 68, 34, 46, "Кровать — спать до утра")
    md.interact("kit", 248, 176, 30, 22, "Набор: плёнка, стяжки, шприцы")
    md.interact("slides", 298, 186, 44, 24, "Коробка со стёклами")
    md.interact("fridge", 100, 44, 22, 26, "Холодильник")
    md.interact("tv", 62, 96, 38, 22, "Телевизор")
    md.spawn("door", 132, 212); md.spawn("bed", 344, 124)
    it.save()

def gen_lab():
    it = Interior("lab", 480, 270, floor="lab", wall="stone")
    it.room(24, 54, 432, 190, wall="stone")
    for wx in (60, 160, 300, 400): it.furn("window", wx, 34, w=26)
    it.furn("bench", 40, 90, w=90); it.furn("bench", 40, 150, w=90)
    it.furn("lightbox", 170, 60); it.furn("desk", 220, 70)
    it.furn("bench", 290, 90, w=70)
    it.furn("desk", 390, 70); it.furn("desk", 390, 140)
    it.furn("cabinet", 160, 200); it.furn("cabinet", 176, 200); it.furn("coffee", 420, 210); it.furn("plant", 440, 60)
    it.furn("rug", 200, 120, w=70, h=40, col="navy")
    # детали v1.38
    it.furn("microscope", 60, 82); it.furn("microscope", 100, 142); it.furn("microscope", 312, 82)
    it.furn("corkboard", 90, 32, w=44); it.furn("corkboard", 330, 32, w=36)
    it.furn("watercooler", 382, 200); it.furn("chair", 396, 92, col="grey"); it.furn("chair", 396, 162, col="grey"); it.furn("chair", 232, 94, col="grey")
    it.furn("cabinet", 192, 200); it.furn("cabinet", 208, 200); it.furn("boxes", 44, 206)
    it.doorway_bottom(228, 244, 26, "Выйти на улицу", "city", "metro")
    md = it.md
    md.interact("spatter", 166, 58, 42, 30, "Световой стол — брызги крови")
    md.interact("typing", 288, 88, 74, 24, "Анализатор крови")
    md.interact("archive", 216, 66, 44, 26, "Архив полиции (компьютер)")
    md.interact("coffee", 414, 196, 30, 26, "Кофе")
    md.point("deb", 408, 100); md.point("masuka", 300, 128); md.point("doakes", 250, 170); md.point("laguerta", 120, 200)
    md.spawn("door", 241, 232)
    it.save()

def gen_carwash():
    it = Interior("carwash", 420, 250, floor="concrete", wall="teal")
    it.room(24, 50, 230, 176, floor="concrete", wall="teal")
    it.room(266, 50, 130, 176, floor="tile", wall="cream")
    it.inner_door(254, 170, 12, 26)
    it.furn("brushes", 60, 70); it.furn("brushes", 180, 70); it.furn("car", 112, 100, col="wine")
    for i in range(30, 250, 18): it.cv.rect(i, 210, 10, 2, P["navy"])
    it.furn("desk", 320, 80); it.furn("safe", 370, 150); it.furn("cabinet", 276, 70); it.furn("cabinet", 292, 70)
    it.furn("plant", 280, 196); it.furn("photo", 300, 34); it.furn("photo", 340, 34)
    # детали v1.43: мокрый бокс мойки, хозяйство, офис
    it.furn("puddles", 70, 120, w=150, h=80, n=9); it.furn("drain", 70, 196); it.furn("drain", 170, 196)
    it.furn("hosereel", 34, 60); it.furn("soap", 210, 60); it.furn("bucket", 92, 176); it.furn("bucket", 104, 180)
    it.furn("tires", 224, 176); it.furn("vacuum", 36, 182)
    it.furn("sign", 92, 26, w=70); it.furn("corkboard", 360, 34, w=26)
    it.furn("watercooler", 384, 66); it.furn("boxes", 368, 200); it.furn("rug", 300, 120, w=50, h=30)
    for (lx, ly) in [(80, 110), (190, 110), (330, 110)]:
        for r in range(44, 0, -4): it.lights.d.ellipse([lx - r, ly - r * 0.6, lx + r, ly + r * 0.6], fill=(220, 240, 255, int(28 * (1 - r / 44))))
    it.doorway_bottom(120, 226, 26, "Выйти на улицу", "city", "carwash")
    md = it.md
    md.interact("ledger", 316, 78, 44, 24, "Бухгалтерия на столе")
    md.interact("safe", 366, 140, 24, 24, "Сейф")
    md.point("ray", 336, 110); md.point("ray_patrol_a", 140, 190); md.point("ray_patrol_b", 336, 120)
    md.spawn("door", 133, 214)
    it.save()

def gen_rayhouse():
    it = Interior("rayhouse", 480, 260, floor="wood", wall="tan")
    it.room(24, 50, 200, 180)                                 # гостиная
    it.room(236, 50, 110, 86, floor="carpet", wall="cream")   # спальня
    it.room(236, 148, 110, 82, floor="tile", wall="cream")    # кухня
    it.room(358, 50, 98, 180, floor="concrete", wall="stone") # гараж
    it.inner_door(224, 90, 12, 24); it.inner_door(224, 180, 12, 24); it.inner_door(346, 180, 12, 24); it.inner_door(270, 118, 26, 40)
    it.furn("sofa", 70, 140, col="wine"); it.furn("tv", 76, 108); it.furn("rug", 60, 134, w=80, h=40)
    it.furn("table", 150, 70, w=30, h=20); it.furn("plant", 36, 60); it.furn("window", 100, 30, w=26)
    it.furn("bed", 300, 64, col="wine"); it.furn("wardrobe", 244, 60)
    it.furn("counter", 240, 150, w=60); it.furn("fridge", 320, 152)
    it.furn("car", 392, 80, col="wine"); it.furn("shelf", 362, 210, w=40)
    # детали v1.38
    it.furn("armchair", 160, 150, col="dbrown"); it.furn("floorlamp", 40, 120); it.furn("bookshelf", 150, 214, w=40)
    it.furn("chair", 152, 94); it.furn("chair", 168, 94)
    it.furn("nightstand", 328, 64); it.furn("stove", 252, 204); it.furn("table", 292, 194, w=26, h=16); it.furn("chair", 298, 214)
    it.furn("toolbench", 410, 150); it.furn("boxes", 420, 196); it.furn("bottles", 50, 196)
    it.doorway_bottom(100, 230, 24, "Выйти на улицу", "city", "rayhouse")
    it.doorway_bottom(392, 230, 34, "Выйти через гараж", "city", "raygarage", id="exit_garage")
    md = it.md
    md.interact("closet", 240, 50, 32, 22, "Шкаф в спальне")
    md.interact("trunk", 388, 112, 28, 16, "Багажник старого «Шевроле»")
    md.interact("tvray", 72, 96, 40, 20, "Телевизор")
    md.point("ray_sofa", 92, 148); md.point("ray_bed", 312, 84); md.point("ray_kitchen", 270, 196)
    md.spawn("door", 112, 218); md.spawn("garage", 409, 218)
    md.zone("bedroom", 236, 50, 110, 86)
    it.save()

def gen_bar():
    it = Interior("bar", 460, 250, floor="wood", wall="wine")
    it.room(24, 56, 412, 170, wall="wine")
    it.furn("barcounter", 40, 70, w=200)
    for sx in range(48, 236, 22): it.furn("stool", sx, 92)
    it.furn("booth", 380, 70); it.furn("booth", 380, 120); it.furn("booth", 380, 170)
    it.furn("pool", 160, 150); it.furn("plant", 280, 60); it.furn("plant", 40, 190)
    # детали v1.38
    it.furn("bartable", 82, 140); it.furn("bartable", 276, 118); it.furn("bartable", 300, 180)
    it.furn("jukebox", 330, 64); it.furn("dartboard", 352, 36)
    it.furn("bottles", 60, 212); it.furn("stains", 60, 110, w=300, h=100, n=8)
    # неон
    it.cv.rect(260, 24, 60, 10, P["ink"]); it.cv.frame(260, 24, 60, 10, P["pink"]); it.lights.rect(254, 20, 72, 18, (255, 90, 170, 90))
    for (lx, ly) in [(100, 120), (220, 150), (380, 110)]:
        for r in range(40, 0, -3): it.lights.d.ellipse([lx - r, ly - r * 0.6, lx + r, ly + r * 0.6], fill=(255, 180, 120, int(40 * (1 - r / 40))))
    it.doorway_bottom(210, 226, 26, "Выйти на улицу", "city", "bar")
    # задняя дверь в правой стене
    it.cv.rect(436, 200, 4, 22, P["dark"]); it.cut_solid(436, 200, 4, 22); it.md.solid(446, 190, 20, 40)
    it.md.door("exit_back", 430, 200, 10, 22, "city", "bar_back", "Задняя дверь в переулок")
    md = it.md
    md.zone("ray_booth", 350, 160, 34, 50)
    md.interact("bartender", 120, 84, 50, 14, "Бармен")
    md.point("ray", 400, 192); md.point("deb", 104, 100); md.point("bartender", 140, 62)
    md.point("guest1", 60, 100); md.point("guest2", 190, 140); md.point("guest3", 400, 92)
    md.spawn("door", 223, 214); md.spawn("back", 420, 211)
    it.save()

def gen_abandoned():
    it = Interior("abandoned", 420, 250, floor="dirty", wall="dbrown")
    it.room(24, 54, 372, 170, floor="dirty", wall="dbrown")
    for wx in (60, 160, 260, 340): it.furn("window", wx, 34, w=22, boarded=True)
    it.furn("mattress", 40, 70); it.furn("debris", 300, 190); it.furn("debris", 60, 190); it.furn("debris", 340, 80)
    # детали v1.33
    it.furn("stains", 40, 90, w=330, h=120, n=18)
    it.furn("graffiti", 100, 32, w=40, n=16); it.furn("graffiti", 290, 32, w=44, n=14)
    it.furn("barrel", 370, 62); it.furn("brokenchair", 110, 100); it.furn("bottles", 250, 196)
    it.furn("boxes", 360, 196); it.furn("bottles", 70, 110)
    for _ in range(18):
        x, y = R.randrange(30, 390), R.randrange(60, 220); it.cv.rect(x, y, R.randrange(3, 10), 1, P["ink"])
    # стена с пятнами
    it.cv.speckle(24, 32, 372, 20, [P["ink"], P["olive"], P["brown"]], 0.06)
    it.doorway_bottom(198, 224, 26, "Выйти", "city", "abandoned")
    md = it.md
    spots = [("wrap1", 40, 40, "Стена слева"), ("wrap2", 150, 40, "Окно"), ("wrap3", 250, 40, "Стена"), ("wrap4", 340, 40, "Угол"),
             ("wrap5", 120, 150, "Пол"), ("wrap6", 280, 150, "Пол у стола")]
    for (id_, x, y, lab) in spots:
        md.interact(id_, x - 8, y - 6, 36, 26, "Закрыть плёнкой: " + lab.lower())
        md.point(id_, x + 10, y + 6)
    md.interact("photos", 194, 36, 30, 20, "Повесить фото жертв")
    md.point("table", 210, 130); md.point("squatter", 54, 78)
    md.spawn("door", 211, 212)
    it.save()

# ================================================================ ПЕРСОНАЖИ
CHARS = {
    "dexter":   dict(skin="skin", hair="dbrown", style="short", shirt="stone", pants="tan", shoes="dbrown"),
    "ray":      dict(skin="skin2", hair="black", style="buzz", shirt="white", pants="navy", shoes="ink", wide=True, mustache=True),
    "deb":      dict(skin="skin", hair="black", style="pony", shirt="teal", pants="ink", shoes="ink"),
    "rita":     dict(skin="skin", hair="yellow", style="long", shirt="pink", pants="pink", shoes="cream"),
    "doakes":   dict(skin="skin3", hair="skin3", style="bald", shirt="ink", pants="ink", shoes="black", collar="cream", wide=True),
    "masuka":   dict(skin="skin2", hair="black", style="short", shirt="rust", pants="tan", shoes="dbrown"),
    "laguerta": dict(skin="skin2", hair="black", style="bun", shirt="wine", pants="ink", shoes="black"),
    "cop":      dict(skin="skin2", hair="navy", style="cap", shirt="navy", pants="navy", shoes="black"),
    "homeless": dict(skin="skin2", hair="stone", style="beard", shirt="dbrown", pants="olive", shoes="dark"),
    "bartender":dict(skin="skin3", hair="black", style="short", shirt="cream", pants="ink", shoes="black"),
    "civ1":     dict(skin="skin", hair="tan", style="long", shirt="yellow", pants="blue", shoes="white"),
    "civ2":     dict(skin="skin3", hair="black", style="buzz", shirt="green", pants="tan", shoes="white"),
    "civ3":     dict(skin="skin2", hair="dbrown", style="short", shirt="pink", pants="cream", shoes="dbrown"),
    "civ4":     dict(skin="skin", hair="rust", style="pony", shirt="blue", pants="ink", shoes="white"),
    "civ5":     dict(skin="skin2", hair="grey", style="short", shirt="cream", pants="olive", shoes="dbrown"),
    "civ6":     dict(skin="skin3", hair="black", style="long", shirt="rust", pants="navy", shoes="cream"),
}
CW, CH = 12, 18

def draw_char(spec, direction, frame):
    """direction: 0 вниз, 1 влево, 2 вправо, 3 вверх. frame 0..3."""
    c = Canvas(CW, CH)
    sk, hr, sh, pa, so = P[spec["skin"]], P[spec["hair"]], P[spec["shirt"]], P[spec["pants"]], P[spec["shoes"]]
    wide = spec.get("wide", False)
    bob = 1 if frame in (1, 3) else 0
    ox = 2
    tw = 8 if wide else 7
    tx = ox + (0 if wide else 1)
    # тень
    c.rect(2, 16, 8, 2, (20, 20, 40, 90))
    # ноги
    step = 0 if frame in (0, 2) else (1 if frame == 1 else -1)
    if direction in (0, 3):
        c.rect(ox + 2, 11, 2, 4 + (1 if step > 0 else 0), pa); c.rect(ox + 5, 11, 2, 4 + (1 if step < 0 else 0), pa)
        c.rect(ox + 2, 15 + (1 if step > 0 else 0), 2, 1, so); c.rect(ox + 5, 15 + (1 if step < 0 else 0), 2, 1, so)
    else:
        f = 1 if direction == 2 else -1
        c.rect(ox + 3 + step * f, 11, 2, 4, pa); c.rect(ox + 4 - step * f, 11, 2, 4, shade(pa, 0.8))
        c.rect(ox + 3 + step * f + (1 if f > 0 else 0), 15, 2, 1, so); c.rect(ox + 4 - step * f, 15, 2, 1, shade(so, 0.8))
    # торс
    ty = 6 - bob
    if direction in (0, 3):
        c.rect(tx, ty, tw, 6, sh); c.hline(tx, ty + 5, tw, shade(sh, 0.75))
        if spec.get("collar") and direction == 0: c.rect(tx + tw // 2 - 1, ty, 2, 2, P[spec["collar"]])
        # руки
        sw = 1 if frame == 1 else (-1 if frame == 3 else 0)
        c.rect(tx - 1, ty + 1 + max(0, sw), 1, 4, shade(sh, 0.85)); c.rect(tx + tw, ty + 1 + max(0, -sw), 1, 4, shade(sh, 0.85))
        c.px(tx - 1, ty + 5 + max(0, sw), sk); c.px(tx + tw, ty + 5 + max(0, -sw), sk)
    else:
        c.rect(ox + 2, ty, 5, 6, sh); c.hline(ox + 2, ty + 5, 5, shade(sh, 0.75))
        ax = ox + (4 if direction == 2 else 3) + step
        c.rect(ax, ty + 1, 1, 4, shade(sh, 0.8)); c.px(ax, ty + 5, sk)
    # голова
    hy = 1 - bob
    c.rect(ox + 2, hy, 5, 5, sk)
    st = spec["style"]
    if direction == 0:
        c.px(ox + 3, hy + 2, P["ink"]); c.px(ox + 5, hy + 2, P["ink"])
        if spec.get("mustache"): c.hline(ox + 3, hy + 4, 3, P["black"])
    elif direction in (1, 2):
        ex = ox + (5 if direction == 2 else 3); c.px(ex, hy + 2, P["ink"])
    # волосы
    if st == "bald":
        c.hline(ox + 2, hy, 5, shade(sk, 1.15))
    elif st == "buzz":
        c.hline(ox + 2, hy, 5, hr)
        if direction == 3: c.rect(ox + 2, hy, 5, 3, hr)
    elif st == "cap":
        c.rect(ox + 1, hy - 1, 7, 2, hr); c.hline(ox + 2, hy + 1, 5, hr)
        if direction == 0: c.hline(ox + 2, hy + 1, 5, shade(hr, 0.7))
        if direction == 3: c.rect(ox + 2, hy, 5, 3, hr)
    else:
        c.rect(ox + 2, hy - 1, 5, 2, hr)
        if direction == 3: c.rect(ox + 2, hy, 5, 4, hr)
        elif direction == 1: c.rect(ox + 5, hy, 2, 3, hr)
        elif direction == 2: c.rect(ox + 2, hy, 2, 3, hr)
        if st == "long":
            c.rect(ox + 1, hy, 1, 6, hr); c.rect(ox + 7, hy, 1, 6, hr)
            if direction == 3: c.rect(ox + 2, hy + 4, 5, 3, hr)
        if st == "pony":
            if direction == 3: c.rect(ox + 4, hy + 4, 1, 4, hr)
            elif direction == 1: c.rect(ox + 7, hy + 1, 1, 4, hr)
            elif direction == 2: c.rect(ox + 1, hy + 1, 1, 4, hr)
        if st == "bun": c.rect(ox + 3, hy - 2, 3, 2, hr)
        if st == "beard" and direction != 3: c.rect(ox + 2, hy + 3, 5, 3, hr)
    # контур
    im = c.im; out = im.copy(); px_ = im.load(); po = out.load()
    for y in range(CH):
        for x in range(CW):
            if px_[x, y][3] == 0:
                for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    xx, yy = x + dx, y + dy
                    if 0 <= xx < CW and 0 <= yy < CH and px_[xx, yy][3] == 255 and yy < 16:
                        po[x, y] = (21, 23, 42, 200); break
    return out

def gen_chars():
    for name, spec in CHARS.items():
        sheet = Image.new("RGBA", (CW * 4, CH * 5), CLEAR)
        for d in range(4):
            for f in range(4):
                sheet.alpha_composite(draw_char(spec, d, f), (f * CW, d * CH))
        # 5-я строка: лежит без сознания (для захвата) и сидит
        lying = draw_char(spec, 0, 0).rotate(90, expand=True)
        sheet.alpha_composite(lying.crop((0, 0, CW * 2 if lying.width > CW * 2 else lying.width, CH)), (0, CH * 4))
        save(sheet, "sprites", name + ".png")

# ================================================================ ПОРТРЕТЫ (для диалогов)
PORTRAITS = {
    "dexter": dict(skin="skin", hair="dbrown", style="short", shirt="stone", bg="navy", brow=1),
    "ray": dict(skin="skin2", hair="black", style="buzz", shirt="white", bg="wine", mustache=True, wide=True),
    "deb": dict(skin="skin", hair="dbrown", style="deb", shirt="teal", bg="dark", fem=True),
    "rita": dict(skin="skin", hair="yellow", style="long", shirt="pink", bg="teal", fem=True),
    "doakes": dict(skin="skin3", hair="skin3", style="bald", shirt="ink", bg="rust", brow=2, wide=True),
    "masuka": dict(skin="skin2", hair="black", style="short", shirt="rust", bg="olive", glasses=True),
    "laguerta": dict(skin="skin2", hair="black", style="bun", shirt="wine", bg="stone", fem=True),
    "harry": dict(skin="skin", hair="stone", style="short", shirt="navy", bg="ink", ghost=True),
    "bartender": dict(skin="skin3", hair="black", style="short", shirt="cream", bg="dbrown"),
    "homeless": dict(skin="skin2", hair="stone", style="beard", shirt="dbrown", bg="dgreen"),
}

def gen_portraits():
    for name, s in PORTRAITS.items():
        S_ = 48
        c = Canvas(S_, S_, P[s["bg"]])
        for y in range(S_):
            c.hline(0, y, S_, shade(P[s["bg"]], 1 - y / S_ * 0.35))
        sk, hr, sh = P[s["skin"]], P[s["hair"]], P[s["shirt"]]
        w = 22 if s.get("wide") else 20
        hx_ = (S_ - w) // 2
        # плечи
        c.ellipse(6, 36, 36, 26, sh); c.ellipse(9, 38, 30, 20, shade(sh, 1.08))
        c.rect(20, 32, 8, 8, shade(sk, 0.85))
        # голова
        c.ellipse(hx_, 10, w, 26, sk)
        c.ellipse(hx_ + 2, 26, w - 4, 10, shade(sk, 0.93))
        # уши
        c.rect(hx_ - 1, 21, 2, 5, shade(sk, 0.85)); c.rect(hx_ + w - 1, 21, 2, 5, shade(sk, 0.85))
        # глаза, брови
        ey = 21
        c.rect(hx_ + 4, ey, 4, 2, P["white"]); c.rect(hx_ + w - 8, ey, 4, 2, P["white"])
        c.rect(hx_ + 6, ey, 2, 2, P["ink"]); c.rect(hx_ + w - 6, ey, 2, 2, P["ink"])
        b = s.get("brow", 0)
        c.rect(hx_ + 3, ey - 3 + (1 if b == 2 else 0), 6, 1, shade(hr if s["style"] != "bald" else sk, 0.5))
        c.rect(hx_ + w - 9, ey - 3 + (1 if b == 2 else 0), 6, 1, shade(hr if s["style"] != "bald" else sk, 0.5))
        if s.get("glasses"):
            c.frame(hx_ + 3, ey - 1, 6, 4, P["ink"]); c.frame(hx_ + w - 9, ey - 1, 6, 4, P["ink"])
        # нос, рот
        c.rect(S_ // 2 - 1, 24, 2, 4, shade(sk, 0.82))
        if s.get("fem"):
            c.rect(S_ // 2 - 3, 30, 6, 2, (176, 70, 82, 255)); c.rect(S_ // 2 - 2, 30, 4, 1, (200, 96, 104, 255))
            c.rect(hx_ + 3, ey - 1, 1, 1, P["ink"]); c.rect(hx_ + w - 4, ey - 1, 1, 1, P["ink"])
        else:
            c.rect(S_ // 2 - 3, 30, 6, 1, shade(sk, 0.6))
        if s.get("mustache"): c.rect(S_ // 2 - 4, 28, 8, 2, P["black"])
        # волосы
        st = s["style"]
        if st == "bald":
            c.ellipse(hx_ + 3, 11, 8, 4, shade(sk, 1.15))
        elif st == "buzz":
            c.ellipse(hx_, 8, w, 10, hr); c.rect(hx_, 14, w, 2, sk)
        else:
            c.ellipse(hx_ - 1, 7, w + 2, 12, hr)
            if st in ("long",):
                c.rect(hx_ - 2, 14, 4, 22, hr); c.rect(hx_ + w - 2, 14, 4, 22, hr)
            if st == "pony": c.rect(hx_ + w - 1, 12, 3, 10, hr)
            if st == "deb":
                # тёмные волнистые волосы ниже плеч, чёлка набок
                for k in range(0, 26, 2):
                    off = 1 if (k // 2) % 2 else 0
                    c.rect(hx_ - 3 - off, 12 + k, 5, 2, hr); c.rect(hx_ + w - 2 + off, 12 + k, 5, 2, hr)
                c.ellipse(hx_ + 1, 9, w - 6, 8, shade(hr, 1.15))
                c.rect(hx_ + 2, 14, w - 10, 3, hr)
            if st == "bun": c.ellipse(S_ // 2 - 4, 4, 8, 7, hr)
            if st == "beard": c.ellipse(hx_ + 1, 25, w - 2, 13, hr); c.rect(S_ // 2 - 3, 30, 6, 1, shade(hr, 0.5))
        c.frame(0, 0, S_, S_, P["ink"])
        im = c.im
        if s.get("ghost"):
            px_ = im.load()
            for y in range(S_):
                for x in range(S_):
                    r, g, b_, a = px_[x, y]; l = int(0.3 * r + 0.59 * g + 0.11 * b_)
                    px_[x, y] = (int(l * 0.75), int(l * 0.85), int(min(255, l * 1.1)), 255)
        save(im, "portraits", name + ".png")

# ================================================================ ФОНЫ СЦЕН
def gen_scenes():
    W, H = 480, 270
    # комната ритуала: стены в плёнке, лампа, стол
    c = Canvas(W, H, P["dbrown"])
    c.rect(0, 0, W, 120, shade(P["dbrown"], 0.8))
    for x in range(0, W, 30):
        c.rect(x, 0, 30, 120, (230, 236, 240, 255) if (x // 30) % 2 else (210, 220, 228, 255))
        for _ in range(6):
            lx = x + R.randrange(0, 30); c.vline(lx, R.randrange(0, 60), R.randrange(20, 60), (250, 252, 255, 255))
    c.rect(0, 120, W, 150, (190, 200, 208, 255))
    for _ in range(140):
        x, y = R.randrange(0, W), R.randrange(122, H); c.hline(x, y, R.randrange(4, 30), (220, 228, 236, 255))
    c.hline(0, 120, W, (150, 160, 170, 255))
    # фото на стене
    for i, x in enumerate(range(150, 340, 34)):
        c.rect(x, 22, 24, 30, P["cream"]); c.rect(x + 2, 24, 20, 22, P["stone"]); c.ellipse(x + 7, 27, 10, 12, shade(P["skin"], 0.9))
        c.rect(x + 11, 18, 2, 4, P["rust"])
    # лампа
    c.rect(236, 0, 8, 10, P["dark"]); c.poly([(226, 10), (254, 10), (262, 18), (218, 18)], P["grey"])
    glow = Image.new("RGBA", (W, H), CLEAR); gd = ImageDraw.Draw(glow)
    gd.polygon([(220, 18), (260, 18), (380, 250), (100, 250)], fill=(255, 240, 200, 40))
    c.im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(6)))
    # стол
    c.rect(110, 150, 260, 70, P["stone"]); c.rect(110, 150, 260, 6, P["cream"]); c.rect(110, 218, 260, 6, P["grey"])
    c.rect(124, 224, 8, 40, P["grey"]); c.rect(348, 224, 8, 40, P["grey"])
    c.rect(400, 180, 50, 8, P["grey"])  # столик с инструментами
    for i, x in enumerate(range(404, 446, 8)):
        c.rect(x, 170, 2, 10, P["cream"]); c.rect(x, 168, 2, 3, P["stone"])
    c.rect(410, 188, 4, 70, P["dark"]); c.rect(440, 188, 4, 70, P["dark"])
    save(c.im, "ui", "killroom.png")

    # тело (вид сверху, на плёнке) — 220x60, голова справа
    b = Canvas(220, 64)
    sk = P["skin2"]
    b.ellipse(176, 16, 30, 32, sk); b.ellipse(196, 18, 12, 28, P["black"]); b.ellipse(194, 20, 6, 24, shade(P["black"], 1.3))  # голова, затылок
    b.rect(184, 24, 3, 3, P["ink"]); b.rect(184, 37, 3, 3, P["ink"]); b.rect(178, 30, 4, 4, shade(sk, 0.8))           # глаза, нос
    b.rect(166, 26, 14, 12, shade(sk, 0.9))                                          # шея
    b.ellipse(88, 8, 82, 48, sk); b.rect(96, 14, 70, 36, sk)                          # торс
    b.rect(110, 2, 56, 10, shade(sk, 0.92)); b.rect(110, 52, 56, 10, shade(sk, 0.92)) # руки
    b.rect(60, 2, 52, 9, shade(sk, 0.9)); b.rect(60, 53, 52, 9, shade(sk, 0.9))
    b.ellipse(52, 1, 12, 11, shade(sk, 0.85)); b.ellipse(52, 52, 12, 11, shade(sk, 0.85))
    b.rect(70, 14, 30, 36, P["navy"])                                                # трусы/таз
    b.rect(10, 15, 62, 14, sk); b.rect(10, 35, 62, 14, sk)                            # ноги
    b.ellipse(2, 13, 14, 17, shade(sk, 0.85)); b.ellipse(2, 33, 14, 17, shade(sk, 0.85))
    for x in range(0, 220, 9): b.vline(x, 0, 64, (240, 245, 250, 70))                # плёнка поверх
    save(b.im, "ui", "body.png")

    # стена для анализа брызг
    c = Canvas(W, H, P["cream"])
    for y in range(0, H, 3): c.hline(0, y, W, shade(P["cream"], 0.97))
    c.speckle(0, 0, W, H, [shade(P["cream"], 0.93), P["sand"]], 0.03)
    c.rect(0, 230, W, 40, P["dbrown"]); c.hline(0, 230, W, P["brown"])
    c.rect(330, 40, 90, 70, P["navy"]); c.frame(330, 40, 90, 70, P["white"]); c.vline(375, 40, 70, P["white"])
    save(c.im, "ui", "spatter_wall.png")

    # океан для лодки
    W2, H2 = 1200, 540
    c = Canvas(W2, H2, P["navy"])
    for _ in range(3000):
        x, y = R.randrange(0, W2), R.randrange(0, H2)
        c.rect(x, y, R.randrange(2, 7), 1, R.choice([P["blue"], P["blue"], shade(P["navy"], 0.8), P["cream"]]) if R.random() < 0.97 else P["cream"])
    # Гольфстрим справа — тёмная полоса с течением
    for x in range(900, W2):
        for y in range(0, H2, 2):
            if R.random() < 0.05: c.rect(x, y, 4, 1, P["teal"])
    c.darken_rect(900, 0, 300, H2, 0.78)
    # берег/марина слева
    c.rect(0, 0, 90, H2, P["tan"]); c.speckle(0, 0, 90, H2, [P["brown"], P["cream"]], 0.08)
    c.rect(60, 0, 40, H2, P["stone"])
    for (y,) in [(120,), (260,), (400,)]:
        c.rect(100, y, 70, 10, P["brown"])
        for xx in range(100, 170, 3): c.vline(xx, y, 10, P["dbrown"])
    for x in range(0, 90, 30):
        for y in range(10, H2, 70):
            c.rect(x + 10, y, 2, 10, P["dbrown"]); c.ellipse(x + 4, y - 6, 14, 8, P["olive"])
    save(c.im, "ui", "ocean.png")
    # лодки-спрайты
    def boat(col, cabin, L=34):
        bc = Canvas(16, L)
        bc.poly([(8, 0), (15, 9), (15, L - 2), (1, L - 2), (1, 9)], P[col])
        bc.poly([(8, 3), (13, 10), (13, L - 4), (3, L - 4), (3, 10)], shade(P[col], 0.9))
        bc.rect(4, 12, 8, 9, P[cabin]); bc.rect(5, 13, 6, 3, P["cream"]); bc.hline(1, L - 2, 15, shade(P[col], 0.55))
        return bc.im
    save(boat("white", "teal"), "sprites", "boat_dexter.png")
    cg = boat("white", "rust", 40); cgc = Canvas(16, 40); cgc.im = cg; cgc.rect(1, 26, 15, 3, P["rust"])
    save(cgc.im, "sprites", "boat_coast.png")
    bag = Canvas(10, 10); bag.ellipse(0, 1, 10, 9, P["black"]); bag.rect(4, 0, 2, 3, P["dark"]); bag.px(3, 3, P["grey"])
    save(bag.im, "sprites", "bag.png")
    sheet = Image.new("RGBA", (10 * 9, 18), CLEAR)
    for i, col in enumerate(["cream", "navy", "wine", "stone", "teal", "tan", "ink", "rust", "blue"]):
        sheet.alpha_composite(car_sprite(col), (i * 10, 0))
    save(sheet, "sprites", "cars.png")

    # титульный фон: ночной Майами
    c = Canvas(W, H, P["ink"])
    for y in range(H):
        k = y / H
        col = (int(21 + 120 * k ** 2.2), int(23 + 30 * k ** 2), int(42 + 40 * k), 255)
        c.hline(0, y, W, col)
    for _ in range(120): c.px(R.randrange(W), R.randrange(150), P["cream"] if R.random() < 0.3 else P["stone"])
    c.ellipse(370, 40, 34, 34, P["cream"]); c.ellipse(378, 36, 30, 30, (36, 40, 70, 255))
    x = 0
    while x < W:
        bw = R.randrange(18, 46); bh = R.randrange(40, 140)
        c.rect(x, 210 - bh, bw, bh + 10, P["black"])
        for wy in range(210 - bh + 4, 210, 7):
            for wx in range(x + 3, x + bw - 3, 5):
                if R.random() < 0.25: c.rect(wx, wy, 2, 3, P["yellow"] if R.random() < 0.7 else P["pink"])
        x += bw + R.randrange(0, 6)
    c.rect(0, 216, W, 54, P["black"])
    for y in range(218, H, 3):
        for x in range(0, W, 7):
            if R.random() < 0.3: c.rect(x, y, R.randrange(2, 6), 1, R.choice([P["navy"], P["pink"], P["yellow"]]))
    for (px_, h) in [(30, 60), (70, 50), (430, 70), (455, 52)]:
        for i in range(h):
            c.rect(px_ + int(math.sin(i / h * 1.5) * 4), 216 - i, 3, 1, P["black"])
        cx, cy = px_ + int(math.sin(1.5) * 4), 216 - h
        for a in range(0, 360, 30):
            ang = math.radians(a)
            for r in range(1, 18):
                c.rect(int(cx + math.cos(ang) * r), int(cy + math.sin(ang) * r * 0.6 + r * r / 30), 2, 1, P["black"])
    save(c.im, "ui", "title_bg.png")

    # ячейка «стекло» для меток
    s = Canvas(14, 6); s.rect(0, 0, 14, 6, (220, 230, 235, 230)); s.frame(0, 0, 14, 6, P["stone"]); s.ellipse(5, 1, 4, 4, P["blood"])
    save(s.im, "ui", "slide.png")
    # пустое стекло
    s = Canvas(14, 6); s.rect(0, 0, 14, 6, (220, 230, 235, 120)); s.frame(0, 0, 14, 6, P["grey"])
    save(s.im, "ui", "slide_empty.png")

def gen_paper():
    # пробка
    c = Canvas(452, 250, hx("a87a52"))
    for _ in range(9000):
        c.px(R.randrange(452), R.randrange(250), R.choice([hx("8e6340"), hx("c09066"), hx("7a5236"), hx("b9875c")]))
    for _ in range(140):
        x, y = R.randrange(452), R.randrange(250); c.rect(x, y, R.randrange(1, 3), 1, hx("6e4a30"))
    save(c.im, "ui", "cork.png")
    # бумага в линейку (блокнот)
    c = Canvas(300, 220, hx("f4efdf"))
    for y in range(24, 220, 11): c.hline(0, y, 300, hx("b9c8dc"))
    c.vline(26, 0, 220, hx("d98b8b"))
    for _ in range(600): c.px(R.randrange(300), R.randrange(220), hx("e8e1cc"))
    save(c.im, "ui", "notebook.png")
    # бумага карты
    c = Canvas(480, 270, hx("e3d3ad"))
    for _ in range(5000): c.px(R.randrange(480), R.randrange(270), R.choice([hx("d6c49a"), hx("ecdfbf"), hx("cdb88b")]))
    for x in (160, 320): c.vline(x, 0, 270, hx("c9b68a")); c.vline(x + 1, 0, 270, hx("efe4c6"))
    c.hline(0, 135, 480, hx("c9b68a")); c.hline(0, 136, 480, hx("efe4c6"))
    save(c.im, "ui", "mappaper.png")
    # газета
    c = Canvas(360, 200, hx("ebe4cf"))
    for _ in range(3000): c.px(R.randrange(360), R.randrange(200), hx("dcd3ba"))
    for y in range(92, 196, 5):
        for x0 in (14, 128, 242):
            c.hline(x0, y, R.randrange(70, 104), hx("9a9384"))
    c.rect(14, 40, 104, 46, hx("8a8476")); c.rect(16, 42, 100, 42, hx("b3ab98"))
    c.ellipse(46, 48, 30, 34, hx("8a8476"))
    save(c.im, "ui", "newspaper.png")

def main():
    gen_paper()
    gen_city(); gen_apt(); gen_lab(); gen_carwash(); gen_rayhouse(); gen_bar(); gen_abandoned()
    gen_chars(); gen_portraits(); gen_scenes()
    print("ok")

if __name__ == "__main__":
    main()

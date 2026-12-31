#!/usr/bin/env python3
"""Wuber2.0's own brand art, drawn from code (no image library needed): icon, badge, header, wordmark, and the
window/phone backdrops in the Express palette. Writes uncompressed 32-bit TGA files (top-left origin).

    python3 make_art.py <Media folder>
"""
import math, os, struct, sys

OUT = sys.argv[1]

def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))

PAL = {k: hexrgb(v) for k, v in dict(
    black="0E0812", top="1C0F24", line="46305A", fel="7CF25A", felDeep="2E9E3A", gold="FFB13D", goldLight="FFD27A",
    ember="FF6A2B", violet="6B2FA8", white="F5EEFA").items()}

def write_tga(path, w, h, px):
    """px: list of rows of (r, g, b, a) floats 0..1."""
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    body = bytearray()
    for row in px:
        for r, g, b, a in row:
            body += bytes((clamp8(b), clamp8(g), clamp8(r), clamp8(a)))
    with open(path, "wb") as f:
        f.write(head + bytes(body))

def clamp8(v):
    return max(0, min(255, int(round(v * 255))))

def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))

def over(dst, src_rgb, alpha):
    """src over dst (dst: r, g, b, a premultiplied-free)."""
    if alpha <= 0:
        return dst
    r, g, b, a = dst
    out_a = alpha + a * (1 - alpha)
    if out_a <= 0:
        return (0, 0, 0, 0)
    k = a * (1 - alpha)
    return ((src_rgb[0] * alpha + r * k) / out_a, (src_rgb[1] * alpha + g * k) / out_a,
            (src_rgb[2] * alpha + b * k) / out_a, out_a)

def smooth(e0, e1, x):
    if e0 == e1:
        return 1.0 if x >= e1 else 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)

def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / l2))
    qx, qy = ax + dx * t - px, ay + dy * t - py
    return math.sqrt(qx * qx + qy * qy)

def rrect_dist(px, py, x0, y0, x1, y1, r):
    """signed distance to a rounded rectangle (negative inside)."""
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2 - r, (y1 - y0) / 2 - r
    qx, qy = abs(px - cx) - hx, abs(py - cy) - hy
    out = math.sqrt(max(qx, 0) ** 2 + max(qy, 0) ** 2)
    return out + min(max(qx, qy), 0) - r

# ---------------------------------------------------------------------------------------------------------------
# A small stroke font (uppercase, on a 0..1 box, y down): each letter is a list of polylines.
def arc(cx, cy, rx, ry, a0, a1, n=14):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
            for i in range(n + 1)]

FONT = {
    "W": ([[(0, 0), (0.22, 1), (0.5, 0.35), (0.78, 1), (1, 0)]], 1.25),
    "A": ([[(0, 1), (0.5, 0), (1, 1)], [(0.22, 0.62), (0.78, 0.62)]], 1.0),
    "R": ([[(0, 1), (0, 0), (0.55, 0)] + arc(0.55, 0.27, 0.4, 0.27, -90, 90)[1:] + [(0, 0.54)], [(0.45, 0.54), (0.95, 1)]], 0.95),
    "L": ([[(0, 0), (0, 1), (0.85, 1)]], 0.8),
    "O": ([arc(0.5, 0.5, 0.5, 0.5, 0, 360, 28)], 1.05),
    "C": ([arc(0.55, 0.5, 0.55, 0.5, 45, 315, 24)], 0.95),
    "K": ([[(0, 0), (0, 1)], [(0.9, 0), (0, 0.6)], [(0.3, 0.42), (0.95, 1)]], 0.9),
    "E": ([[(0.85, 0), (0, 0), (0, 1), (0.85, 1)], [(0, 0.5), (0.7, 0.5)]], 0.8),
    "X": ([[(0, 0), (1, 1)], [(1, 0), (0, 1)]], 0.95),
    "P": ([[(0, 1), (0, 0), (0.55, 0)] + arc(0.55, 0.27, 0.4, 0.27, -90, 90)[1:] + [(0, 0.54)]], 0.9),
    "S": ([arc(0.5, 0.26, 0.45, 0.26, -20, -270, 14)[::-1] + arc(0.5, 0.74, 0.45, 0.26, -90, 160, 14)], 0.9),
    "U": ([[(0, 0), (0, 0.62)] + arc(0.5, 0.62, 0.5, 0.38, 180, 0, 14)[::-1][::-1][1:] + [(1, 0)]], 1.0),
    "B": ([[(0, 0), (0, 1), (0.6, 1)] + arc(0.6, 0.75, 0.36, 0.25, 90, -90, 12)[1:] + [(0, 0.5), (0.55, 0.5)]
           + arc(0.55, 0.25, 0.33, 0.25, 90, -90, 12)[1:] + [(0, 0)]], 0.9),
    "2": ([arc(0.5, 0.3, 0.45, 0.3, 200, 360, 12) + arc(0.5, 0.3, 0.45, 0.3, 0, 60, 6)[1:] + [(0, 1), (1, 1)]], 0.9),
    "0": ([arc(0.5, 0.5, 0.5, 0.5, 0, 360, 28)], 0.85),
    ".": ([[(0.5, 0.97), (0.5, 1.0)]], 0.35),
    " ": ([], 0.5),
}
FONT["S"] = ([arc(0.5, 0.26, 0.46, 0.26, 340, 90, 14)[::-1][::-1] if False else
              arc(0.5, 0.26, 0.46, 0.26, -20, -270, 16) + arc(0.5, 0.74, 0.46, 0.26, -90, 160, 16)], 0.9)

def layout(text, x, y, h, gap=0.28):
    """-> list of segments (ax, ay, bx, by) in pixels for text at (x, y) with letter height h; and the width."""
    segs, cx = [], x
    for ch in text:
        lines, wk = FONT[ch]
        for pl in lines:
            pts = [(cx + px * h * wk * 0.62, y + py * h) for px, py in pl]
            for i in range(len(pts) - 1):
                segs.append(pts[i] + pts[i + 1])
        cx += h * wk * 0.62 + h * gap
    return segs, cx - x - h * gap

def text_width(text, h, gap=0.28):
    return layout(text, 0, 0, h, gap)[1]

def stroke_cover(px, py, segs, half, aa):
    d = 1e9
    for s in segs:
        if abs(px - (s[0] + s[2]) / 2) > abs(s[0] - s[2]) / 2 + half + aa + 2 or abs(py - (s[1] + s[3]) / 2) > abs(s[1] - s[3]) / 2 + half + aa + 2:
            continue
        d = min(d, seg_dist(px, py, *s))
    return 1.0 - smooth(half - aa, half + aa, d)

def render(w, h, fn, ss=3):
    """fn(x, y) -> (r, g, b, a) at a sub-pixel; averaged over ss x ss samples (colour weighted by alpha)."""
    rows = []
    n = ss * ss
    for y in range(h):
        row = []
        for x in range(w):
            r = g = b = a = 0.0
            for j in range(ss):
                for i in range(ss):
                    cr, cg, cb, ca = fn(x + (i + 0.5) / ss, y + (j + 0.5) / ss)
                    r += cr * ca; g += cg * ca; b += cb * ca; a += ca
            row.append((r / a, g / a, b / a, a / n) if a > 0 else (0, 0, 0, 0))
        rows.append(row)
    return rows

# ---------------------------------------------------------------------------------------------------------------
# The emblem: a fel portal ring with a soulfire "W" sweeping through it, on a deep shadowflame disc.
def emblem(size, ring=True, bg=True):
    c = size / 2.0
    R = size / 2.0 - size * 0.02
    wsegs, ww = layout("W", 0, 0, size * 0.40)
    ox, oy = c - ww / 2, c - size * 0.20
    wsegs = [(a + ox, b + oy, cc + ox, d + oy) for a, b, cc, d in wsegs]
    half = size * 0.052
    def fn(x, y):
        dx, dy = x - c, y - c
        r = math.sqrt(dx * dx + dy * dy)
        col = (0, 0, 0, 0)
        if bg:
            t = min(1.0, r / R)
            base = mix(mix(PAL["violet"], PAL["top"], 0.35), PAL["black"], t ** 0.8)
            col = (base[0], base[1], base[2], 1.0 - smooth(R - 0.8, R + 0.4, r))
        if ring:
            ang = math.atan2(dy, dx)
            # a swirl: brighter where the spiral arm passes
            swirl = 0.5 + 0.5 * math.cos(3 * ang + r / size * 18)
            ring_d = abs(r - R * 0.80)
            glow = math.exp(-(ring_d / (size * 0.07)) ** 2) * (0.55 + 0.45 * swirl)
            core = 1.0 - smooth(size * 0.022, size * 0.04, ring_d)
            col = over(col, PAL["felDeep"], glow * 0.85)
            col = over(col, PAL["fel"], core)
            inner = math.exp(-((r) / (R * 0.55)) ** 2) * 0.35
            col = over(col, PAL["fel"], inner * (0.6 + 0.4 * swirl))
        # speed lines behind the W
        for k, yy in enumerate((0.47, 0.56, 0.65)):
            ly = c + (yy - 0.5) * size * 0.9
            lx0, lx1 = c - R * (0.95 - k * 0.1), c - R * (0.38 - k * 0.05)
            cov = stroke_cover(x, y, [(lx0, ly, lx1, ly)], size * 0.012, size * 0.01)
            col = over(col, PAL["gold"], cov * 0.7 * (1 - abs(x - lx1) / (lx1 - lx0 + 1e-9) * 0.0))
        glow_w = stroke_cover(x, y, wsegs, half * 2.2, half * 1.2)
        col = over(col, PAL["ember"], glow_w * 0.45)
        cov = stroke_cover(x, y, wsegs, half, max(0.6, size / 256))
        tint = mix(PAL["goldLight"], PAL["gold"], min(1.0, max(0.0, (y - oy) / (size * 0.4))))
        col = over(col, tint, cov)
        return col
    return fn

def icon():
    s = 64
    return s, s, render(s, s, emblem(s), ss=4)

def badge():
    s = 512
    em = emblem(s * 0.70)
    off = s * 0.15
    title, tw = layout("WUBER 2.0", 0, 0, s * 0.055, gap=0.35)
    tx, ty = (s - tw) / 2, s * 0.86
    title = [(a + tx, b + ty, c + tx, d + ty) for a, b, c, d in title]
    def fn(x, y):
        d = rrect_dist(x, y, 0, 0, s, s, s * 0.11)
        inside = 1.0 - smooth(-1, 0.5, d)
        t = y / s
        base = mix(PAL["top"], PAL["black"], t)
        col = (base[0], base[1], base[2], inside)
        if inside <= 0:
            return col
        r, g, b, a = em(x - off, y - off * 0.55)
        col = over(col, (r, g, b), a)
        cov = stroke_cover(x, y, title, s * 0.0065, 0.8)
        col = over(col, PAL["white"], cov * inside)
        return col
    return s, s, render(s, s, fn, ss=2)

def wordmark():
    w, h = 256, 64
    segs1, w1 = layout("WUBER", 0, 0, 30, gap=0.26)
    segs2, w2 = layout("2.0", 0, 0, 18, gap=0.32)
    scale = min(1.0, 248 / max(w1, w2))
    segs1 = [(a * scale + 3, b * scale + 6, c * scale + 3, d * scale + 6) for a, b, c, d in segs1]
    segs2 = [(a * scale + 3, b * scale + 42, c * scale + 3, d * scale + 42) for a, b, c, d in segs2]
    def fn(x, y):
        cov = max(stroke_cover(x, y, segs1, 2.6, 0.7), stroke_cover(x, y, segs2, 1.6, 0.7))
        return (1, 1, 1, cov)
    return w, h, render(w, h, fn, ss=3)

def header():
    w, h = 1024, 512
    em = emblem(360, bg=False)
    import random
    rnd = random.Random(7)
    stars = [(rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(0.3, 1.2), rnd.uniform(0.2, 0.9)) for _ in range(160)]
    def fn(x, y):
        t = y / h
        base = mix(PAL["top"], PAL["black"], t ** 0.9)
        # a fel glow low on the left and an ember one on the right
        gl = math.exp(-(((x - 260) / 420) ** 2 + ((y - 420) / 260) ** 2)) * 0.35
        ge = math.exp(-(((x - 860) / 380) ** 2 + ((y - 120) / 240) ** 2)) * 0.25
        col = (base[0], base[1], base[2], 1.0)
        col = over(col, PAL["felDeep"], gl)
        col = over(col, PAL["ember"], ge * 0.6)
        col = over(col, PAL["violet"], 0.12)
        for sx, sy, sr, sa in stars:
            if abs(x - sx) < 3 and abs(y - sy) < 3:
                d = math.hypot(x - sx, y - sy)
                col = over(col, PAL["white"], sa * (1 - smooth(sr * 0.5, sr + 0.6, d)))
        r, g, b, a = em(x - (w / 2 - 180), y - (h / 2 - 180))
        col = over(col, (r, g, b), a)
        return (col[0], col[1], col[2], 1.0)
    return w, h, render(w, h, fn, ss=1)

def backdrop(W_, H_, used_w, used_h, radius):
    """the window's or the phone's background: nightTop to black, rounded, a 1.4 px line edge; clear outside."""
    def fn(x, y):
        if x > used_w or y > used_h:
            return (0, 0, 0, 0)
        d = rrect_dist(x, y, 0, 0, used_w, used_h, radius)
        inside = 1.0 - smooth(-0.6, 0.6, d)
        if inside <= 0:
            return (0, 0, 0, 0)
        t = y / used_h
        base = mix(PAL["top"], PAL["black"], smooth(0, 1, t))
        glow = math.exp(-(((x - used_w * 0.5) / (used_w * 0.7)) ** 2 + ((y - used_h * 0.08) / (used_h * 0.25)) ** 2)) * 0.10
        col = over((base[0], base[1], base[2], 1.0), PAL["violet"], glow)
        edge = 1.0 - smooth(0.8, 2.0, -d)
        col = over(col, PAL["line"], edge)
        return (col[0], col[1], col[2], inside)
    return W_, H_, render(W_, H_, fn, ss=2)

JOBS = [
    ("icon", icon),
    ("wordmark", wordmark),
    ("badge", badge),
    ("winbg", lambda: backdrop(512, 1024, 504, 840, 18 * 1.4)),
    ("screen", lambda: backdrop(512, 1024, 504, 898, 43 * 1.4)),
    ("header", header),
]
only = set(sys.argv[2:])
for name, fn in JOBS:
    if only and name not in only:
        continue
    w, h, px = fn()
    write_tga(os.path.join(OUT, name + ".tga"), w, h, px)
    print("wrote", name, w, h)

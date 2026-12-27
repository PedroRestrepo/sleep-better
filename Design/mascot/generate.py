"""Lupita, Nightlock's mascot, drawn in code.

    python3 Design/mascot/generate.py            # SVGs + previews in Design/mascot
    python3 Design/mascot/generate.py --export   # also the PNGs in the asset catalogs

Each pose is an SVG with a transparent background. Shapes are smooth Bezier outlines;
`fuzz()` turns an outline into scruffy terrier fur. PNGs need rsvg-convert
(brew install librsvg).
"""
import json
import math
import os
import random
import re
import shutil
import subprocess
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(OUT, "..", ".."))

# Where each pose ships, and at what pixel size (@3x).
ASSETS = {
    "App/Assets.xcassets": (900, ["awake", "asleep", "sleepy", "morning", "guard", "proud"]),
    "Widget/Assets.xcassets": (240, ["awake", "sleepy", "asleep", "morning"]),
}

# The block screen shows one small image, so there Lupita sits in a round sky "badge"
# (night sky with moon and stars, dusk, or sunrise) instead of on a transparent background.
BADGES = {
    "ShieldConfig/Assets.xcassets": (360, {"guard": "night", "sleepy": "dusk", "morning": "morning"}),
}
SKIES = {  # top colour, bottom colour, show moon (else sun)
    "night": ("#2E2A6B", "#0E1030", True),
    "dusk": ("#6E4F9E", "#1B1B46", True),
    "morning": ("#FFB27A", "#7C78E0", False),
}

# Palette (from her photos)
WHITE = "#FDFAF4"
WHITE_SH = "#E7DCCB"
WHITE_DK = "#D6C6AF"
TAN = "#E6B47E"
TAN_LT = "#F2CB98"
TAN_SH = "#C88F55"
PINK = "#EBA898"
PINK_DK = "#D88676"
NOSE = "#231D22"
EYE = "#24160F"
MOUTH = "#5A2A2F"
TONGUE = "#F08C92"
BLUSH = "#F5A3A0"
LAV = "#8C88FF"
LAV_LT = "#B9B6FF"
SUN = "#FFD27A"
NIGHT = "#12142E"

DEFS = []


def uid(prefix, _n=[0]):
    _n[0] += 1
    return f"{prefix}{_n[0]}"


# ---------------------------------------------------------------- geometry

def parse(d):
    """Absolute M/C/L/Z paths only -> list of cubic segments."""
    toks = re.findall(r"[MCLZ]|-?\d+(?:\.\d+)?", d)
    segs, cur, start, i, cmd = [], None, None, 0, None
    nums = lambda k: [float(t) for t in toks[i:i + k]]
    while i < len(toks):
        t = toks[i]
        if t in "MCLZ":
            cmd = t
            i += 1
            if cmd == "Z":
                if cur and start and cur != start:
                    segs.append((cur, cur, start, start))
                cur = start
            continue
        if cmd == "M":
            x, y = nums(2); i += 2
            cur = start = (x, y)
            cmd = "L"
        elif cmd == "L":
            x, y = nums(2); i += 2
            segs.append((cur, cur, (x, y), (x, y)))
            cur = (x, y)
        elif cmd == "C":
            a, b, c, e, x, y = nums(6); i += 6
            segs.append((cur, (a, b), (c, e), (x, y)))
            cur = (x, y)
    return segs


def cubic(s, t):
    p0, p1, p2, p3 = s
    m = 1 - t
    return (m**3 * p0[0] + 3 * m * m * t * p1[0] + 3 * m * t * t * p2[0] + t**3 * p3[0],
            m**3 * p0[1] + 3 * m * m * t * p1[1] + 3 * m * t * t * p2[1] + t**3 * p3[1])


def sample(d, step):
    pts = []
    for s in parse(d):
        length, prev = 0, s[0]
        for k in range(1, 17):
            q = cubic(s, k / 16)
            length += math.dist(prev, q)
            prev = q
        n = max(1, round(length / step))
        pts += [cubic(s, k / n) for k in range(n)]
    return pts


def fuzz(d, amount, seed=1, spacing=16, cover=0.9, bend=0.5, flow=None, step=4):
    """Scruffy version of a closed outline.

    amount(x, y) -> tuft length (0 keeps the edge smooth). Tufts are spaced ~`spacing` px
    apart, each `cover` of that wide, and lean along `flow(x, y)` like brushed fur.
    """
    pts = sample(d, step)
    rnd = random.Random(seed)
    n = len(pts)
    area = sum(pts[k][0] * pts[(k + 1) % n][1] - pts[(k + 1) % n][0] * pts[k][1] for k in range(n))
    sg = 1 if area > 0 else -1
    out = [f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"]
    k = 0
    gap = spacing * rnd.uniform(0.0, 1.0)
    while k < n:
        p = pts[k]
        width = max(2, round(spacing * cover * rnd.uniform(0.75, 1.25) / step))
        q = pts[(k + width) % n] if k + width < n else pts[0]
        mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
        a = amount(mx, my) if callable(amount) else amount
        gap -= step
        if a < 0.8 or gap > 0 or k + width >= n:
            nxt = pts[(k + 1) % n]
            out.append(f"L{nxt[0]:.1f},{nxt[1]:.1f}")
            k += 1
            continue
        tx, ty = q[0] - p[0], q[1] - p[1]
        ln = math.hypot(tx, ty) or 1
        tx, ty = tx / ln, ty / ln
        nx, ny = sg * ty, -sg * tx
        if flow:
            fx, fy = flow(mx, my)
            nx, ny = nx + fx, ny + fy
            nl = math.hypot(nx, ny) or 1
            nx, ny = nx / nl, ny / nl
        h = a * rnd.uniform(0.6, 1.35)
        b = rnd.uniform(-1, 1) * bend * h
        tip = (mx + nx * h + tx * b, my + ny * h + ty * b)
        # flame-shaped tuft: wide base, soft concave flanks, curled tip
        c1 = (p[0] + (tip[0] - p[0]) * 0.55 - nx * h * 0.04 + tx * b * 0.2,
              p[1] + (tip[1] - p[1]) * 0.55 - ny * h * 0.04 + ty * b * 0.2)
        c2 = (q[0] + (tip[0] - q[0]) * 0.55 - nx * h * 0.04 + tx * b * 0.2,
              q[1] + (tip[1] - q[1]) * 0.55 - ny * h * 0.04 + ty * b * 0.2)
        out.append(f"Q{c1[0]:.1f},{c1[1]:.1f} {tip[0]:.1f},{tip[1]:.1f} Q{c2[0]:.1f},{c2[1]:.1f} {q[0]:.1f},{q[1]:.1f}")
        k += width
        gap = max(0.0, spacing - width * step) * rnd.uniform(0.6, 1.4)
    return " ".join(out) + " Z"


def mirror(d, cx=0):
    def flip(m):
        return f"{2 * cx - float(m.group(1)):.1f},{m.group(2)}"
    return re.sub(r"(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)", flip, d)


# ---------------------------------------------------------------- painting

def soft_filter(sd):
    fid = uid("blur")
    DEFS.append(f'<filter id="{fid}" x="-30%" y="-30%" width="160%" height="160%">'
                f'<feGaussianBlur stdDeviation="{sd}"/></filter>')
    return fid


def shape(d, fill, shade=None, light=None, depth=14, blur=6, shade_op=0.45, light_op=0.3,
          extra="", base=None, over=""):
    """Filled path with a soft inner shadow (bottom-right) and rim light (top-left).
    `base` is the smooth outline the shading follows (defaults to d)."""
    base = base or d
    cid = uid("clip")
    DEFS.append(f'<clipPath id="{cid}"><path d="{d}"/></clipPath>')
    s = f'<path d="{d}" fill="{fill}" {extra}/>'
    fid = soft_filter(blur)
    inner = ""
    if shade:
        inner += (f'<path d="{base}" transform="translate({-depth * 0.6:.1f} {-depth:.1f})" fill="none" '
                  f'stroke="{shade}" stroke-width="{depth * 2:.0f}" opacity="{shade_op}" filter="url(#{fid})"/>')
    if light:
        inner += (f'<path d="{base}" transform="translate({depth * 0.45:.1f} {depth * 0.55:.1f})" fill="none" '
                  f'stroke="{light}" stroke-width="{depth:.0f}" opacity="{light_op}" filter="url(#{fid})"/>')
    if inner or over:
        s += f'<g clip-path="url(#{cid})">{over}{inner}</g>'
    return s


def strokes(lines, color=WHITE_SH, width=3.2, opacity=1.0):
    """lines: (x, y, angle_deg, length, curl) little fur flicks."""
    out = []
    for x, y, ang, ln, curl in lines:
        a = math.radians(ang)
        ex, ey = x + math.cos(a) * ln, y + math.sin(a) * ln
        cx = (x + ex) / 2 - math.sin(a) * curl
        cy = (y + ey) / 2 + math.cos(a) * curl
        out.append(f'<path d="M{x:.1f},{y:.1f} Q{cx:.1f},{cy:.1f} {ex:.1f},{ey:.1f}" />')
    return (f'<g fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" '
            f'opacity="{opacity}">{"".join(out)}</g>')


def radial(stops, cx="50%", cy="50%", r="50%"):
    gid = uid("rg")
    st = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    DEFS.append(f'<radialGradient id="{gid}" cx="{cx}" cy="{cy}" r="{r}">{st}</radialGradient>')
    return f"url(#{gid})"


def linear(stops, x1=0, y1=0, x2=0, y2=1):
    gid = uid("lg")
    st = "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a}"/>' for o, c, a in stops)
    DEFS.append(f'<linearGradient id="{gid}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{st}</linearGradient>')
    return f"url(#{gid})"


# ---------------------------------------------------------------- head
# Local coordinates: face centre at (0, 0). Skull top y=-110, beard bottom y~124.

HEAD = ("M0,-110 C40,-110 76,-100 94,-74 C110,-50 116,-16 114,14 C112,50 92,84 58,104 "
        "C38,116 18,122 0,123 C-18,122 -38,116 -58,104 C-92,84 -112,50 -114,14 "
        "C-116,-16 -110,-50 -94,-74 C-76,-100 -40,-110 0,-110 Z")

MUZZLE = "M0,4 C42,4 70,26 72,56 C74,88 44,106 0,108 C-44,106 -74,88 -72,56 C-70,26 -42,4 0,4 Z"


def head_fur(x, y):
    if y > 20:
        return 8 + min(9, (y - 20) * 0.12)     # cheeks and beard
    if y < -90 and abs(x) < 46:
        return 10                              # cowlick wisps on the crown
    return 0


def head_flow(x, y):
    side = 1 if x > 0 else -1
    if y > 50:
        return (0.35 * side, 1.1)    # beard hangs down
    if y > 0:
        return (0.6 * side, 0.6)     # cheeks brush out and down
    return (0.3 * side, -0.2)


# Left ear; the right one is mirrored. It rises up and out, then the tip folds over
# and hangs down the outside, like hers.
def ear_shapes(tip):
    tx, ty = tip
    sil = (f"M-28,-106 C-44,-134 -68,-160 -96,-168 C-124,-176 {tx + 8},{ty - 48} {tx},{ty} "
           f"C{tx + 10},{ty - 8} -148,-112 -140,-124 C-128,-100 -114,-80 -100,-64 Z")
    flap = (f"M-96,-168 C-124,-176 {tx + 8},{ty - 48} {tx},{ty} C{tx + 10},{ty - 8} -148,-112 -140,-124 "
            f"C-128,-138 -112,-156 -96,-168 Z")
    inner = "M-40,-102 C-54,-126 -74,-148 -94,-156 C-108,-146 -122,-134 -132,-122 C-122,-104 -110,-88 -96,-72 Z"
    shadow = "M-94,-158 C-110,-146 -124,-134 -134,-122 C-126,-116 -116,-114 -110,-118 C-104,-132 -100,-144 -94,-158 Z"
    crease = "M-140,-124 C-128,-138 -112,-156 -96,-168"
    return sil, flap, inner, shadow, crease


EAR_TIPS = {"up": (-168, -94), "soft": (-170, -78)}


def ear(side, mood="up", fold="up"):
    """side=-1 left, +1 right. mood tilts it: up (alert), soft (relaxed), down (asleep)."""
    rot = {"up": 0, "soft": -14, "down": -38}[mood]
    seed = 11 if side < 0 else 23
    sil, flap, inner, shadow, crease = ear_shapes(EAR_TIPS[fold])
    parts = [
        shape(fuzz(sil, lambda x, y: 3.5 if x < -130 else 0, seed=seed, spacing=22, cover=0.5),
              TAN, shade=TAN_SH, depth=8, blur=4, base=sil),
        shape(inner, linear([(0, PINK_DK, 1), (1, PINK, 1)], 0.1, 0.2, 0.8, 0.9)),
        strokes([(-48, -96, -120, 18, 3), (-62, -88, -130, 18, 3), (-78, -80, -142, 14, 2)],
                color=WHITE, width=2.6, opacity=0.75),
        f'<path d="{shadow}" fill="{PINK_DK}" opacity="0.6"/>',
        shape(fuzz(flap, lambda x, y: 3 if x < -160 else 0, seed=seed + 5, spacing=18, cover=0.45),
              TAN_LT, shade=TAN_SH, depth=8, blur=4, shade_op=0.5, base=flap),
        f'<path d="{crease}" stroke="{TAN_SH}" stroke-width="2.5" fill="none" stroke-linecap="round" opacity="0.45"/>',
    ]
    g = f'<g transform="rotate({rot} -64 -84)">{"".join(parts)}</g>'
    if side > 0:
        g = f'<g transform="scale(-1 1)">{g}</g>'
    return g


def eyes(kind):
    def open_eye(cx, look=(0, 0), lid=0.0):
        cid = uid("eyeclip")
        top = -18 - 21 + 42 * lid
        DEFS.append(f'<clipPath id="{cid}"><rect x="{cx - 30}" y="{top:.1f}" width="60" height="70"/></clipPath>')
        ring = f'<ellipse cx="{cx}" cy="-17" rx="25" ry="25" fill="{PINK}" opacity="0.25"/>'
        ball = (f'<g clip-path="url(#{cid})"><ellipse cx="{cx}" cy="-18" rx="20" ry="21" fill="{EYE}"/>'
                f'<circle cx="{cx + 6 + look[0]}" cy="{max(-26 + look[1], top + 6):.1f}" r="{7 - 4 * lid:.1f}" fill="white" opacity="{1 - lid * 0.6:.2f}"/>'
                f'<circle cx="{cx - 7 + look[0]}" cy="{-9 + look[1]}" r="2.6" fill="white" opacity="0.8"/></g>')
        lidline = ""
        if lid > 0:
            lidline = (f'<path d="M{cx - 23},{top + 1:.1f} Q{cx},{top - 4:.1f} {cx + 23},{top + 1:.1f}" '
                       f'stroke="{EYE}" stroke-width="5.5" fill="none" stroke-linecap="round"/>')
        return ring + ball + lidline

    def arc(cx, up):
        dy = -14 if up else 12
        return (f'<path d="M{cx - 17},-16 Q{cx},{-16 + dy} {cx + 17},-16" stroke="{EYE}" '
                f'stroke-width="6" fill="none" stroke-linecap="round"/>')

    L, R = -46, 46
    if kind == "open":
        return open_eye(L) + open_eye(R)
    if kind == "bright":
        return open_eye(L, (0, -1)) + open_eye(R, (0, -1))
    if kind == "sleepy":
        tear = (f'<path d="M{R + 24},-8 C{R + 30},0 {R + 32},6 {R + 27},10 C{R + 22},13 {R + 17},8 {R + 20},2 '
                f'C{R + 21},-2 {R + 23},-5 {R + 24},-8 Z" fill="#BFE3FF"/>'
                f'<circle cx="{R + 24}" cy="4" r="1.8" fill="white"/>')
        return open_eye(L, lid=0.56) + open_eye(R, lid=0.56) + tear
    if kind == "closed":
        return arc(L, False) + arc(R, False)
    if kind == "happy":
        return arc(L, True) + arc(R, True)
    if kind == "peek":
        return arc(L, False) + open_eye(R, (-3, 2), lid=0.38)
    raise ValueError(kind)


def brows(kind):
    lift = {"open": 0, "bright": -7, "sleepy": -4, "closed": 4, "happy": -5, "peek": 2}[kind]
    out = []
    for side in (-1, 1):
        cx = 46 * side
        if kind == "sleepy":
            continue
        else:
            out.append((cx - side * 10, -50 + lift, -90 + side * 30, 12, side * 2))
            out.append((cx + side * 4, -52 + lift, -90 + side * 12, 12, side * 2))
    return strokes(out, color="#E9C499", width=4.5, opacity=0.9)


def mouth(kind):
    philtrum = f'<path d="M0,48 L0,58" stroke="{NOSE}" stroke-width="4" stroke-linecap="round"/>'
    if kind == "smile":
        return philtrum + (f'<path d="M-20,58 Q-10,68 0,58 Q10,68 20,58" stroke="{NOSE}" stroke-width="4.5" '
                           f'fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
    if kind == "open":
        return philtrum + (f'<path d="M-26,56 Q0,104 26,56 Q13,62 0,57 Q-13,62 -26,56 Z" fill="{MOUTH}"/>'
                           f'<path d="M-15,78 Q0,104 15,78 Q8,72 0,74 Q-8,72 -15,78 Z" fill="{TONGUE}"/>'
                           f'<path d="M0,75 L0,86" stroke="{PINK_DK}" stroke-width="2" stroke-linecap="round"/>')
    if kind == "yawn":
        return (f'<path d="M0,50 L0,56" stroke="{NOSE}" stroke-width="4" stroke-linecap="round"/>'
                f'<ellipse cx="0" cy="80" rx="19" ry="26" fill="{MOUTH}"/>'
                f'<path d="M-13,92 Q0,110 13,92 Q6,86 0,88 Q-6,86 -13,92 Z" fill="{TONGUE}"/>')
    if kind == "rest":
        return philtrum + (f'<path d="M-12,60 Q-6,65 0,59 Q6,65 12,60" stroke="{NOSE}" stroke-width="4" '
                           f'fill="none" stroke-linecap="round"/>')
    raise ValueError(kind)


def head(expr="open", mouth_kind="smile", ears=("up", "up"), folds=("up", "up"), blush=True, seed=3,
         only=None):
    """only: None (whole head), or one animation layer: "ear_l", "ear_r", "face" (no ears or
    eyes) or "eyes"."""
    if only == "ear_l":
        return ear(-1, ears[0], folds[0])
    if only == "ear_r":
        return ear(1, ears[1], folds[1])
    if only == "eyes":
        return eyes(expr)
    face = fuzz(HEAD, head_fur, seed=seed, spacing=15, cover=0.85, flow=head_flow)
    muzzle = fuzz(MUZZLE, lambda x, y: 7 if y > 74 else 0, seed=seed + 1, spacing=13, cover=0.8,
                  flow=lambda x, y: (0, 1.0))
    tan_wash = radial([(0, TAN, 0.7), (0.55, TAN, 0.3), (1, TAN, 0)])
    parts = [
        ear(-1, ears[0], folds[0]), ear(1, ears[1], folds[1]),
        # light apricot on the crown and ear bases, like her photos
        shape(face, WHITE, shade=WHITE_DK, light=LAV_LT, depth=16, blur=9, shade_op=0.35, light_op=0.18,
              base=HEAD, over=(f'<ellipse cx="0" cy="-92" rx="72" ry="36" fill="{tan_wash}"/>'
                               f'<ellipse cx="-74" cy="-76" rx="32" ry="24" fill="{tan_wash}" opacity="0.8"/>'
                               f'<ellipse cx="74" cy="-76" rx="32" ry="24" fill="{tan_wash}" opacity="0.8"/>')),
        shape(muzzle, "#F9F3EA", shade=WHITE_SH, depth=10, blur=6, shade_op=0.4, base=MUZZLE),
        strokes([(-104, -6, 190, 12, 3), (-100, 26, 165, 14, 3),
                 (104, -6, -10, 12, -3), (100, 26, 15, 14, -3),
                 (-16, -100, -100, 12, 2), (12, -102, -80, 12, -2),
                 (-30, 96, 100, 14, 3), (0, 104, 90, 14, 0), (30, 96, 80, 14, -3)],
                color=WHITE_SH, width=3.2, opacity=0.9),
    ]
    if blush:
        parts.append(f'<ellipse cx="-74" cy="34" rx="17" ry="10" fill="{BLUSH}" opacity="0.32"/>'
                     f'<ellipse cx="74" cy="34" rx="17" ry="10" fill="{BLUSH}" opacity="0.32"/>')
    parts += [eyes(expr) if only is None else "", brows(expr)]
    if only == "face":
        parts = parts[2:]  # no ears
    ny = -6 if mouth_kind == "yawn" else 0
    parts.append(
        f'<g transform="translate(0 {ny})">'
        f'<path d="M-29,30 C-29,12 29,12 29,30 C29,46 14,52 0,52 C-14,52 -29,46 -29,30 Z" fill="{NOSE}"/>'
        f'<ellipse cx="-11" cy="24" rx="10" ry="5" fill="white" opacity="0.38"/>'
        f'<ellipse cx="13" cy="22" rx="4" ry="2.5" fill="white" opacity="0.25"/></g>')
    parts.append(mouth(mouth_kind))
    return "".join(parts)


# ---------------------------------------------------------------- bodies

def sitting_body(tail="rest", seed=7, part="all"):
    """part: "all", or one animation layer: "tail" or "body" (everything but the tail)."""
    torso = ("M200,286 C186,320 170,360 164,400 C158,436 160,470 196,478 L316,478 "
             "C352,470 354,436 348,400 C342,360 326,320 312,286 Z")
    chest = "M212,292 C204,330 206,372 220,404 C232,428 280,428 292,404 C306,372 308,330 300,292 Z"
    leg_l = ("M214,366 C212,406 210,436 207,454 C203,474 212,481 229,481 C246,481 253,474 250,456 "
             "C248,436 248,406 246,366 Z")
    leg_r = mirror(leg_l, 256)
    tails = {
        "rest": "M338,452 C378,452 408,424 414,384 C416,366 434,364 434,382 C434,428 402,466 344,468 Z",
        "wag": "M338,446 C372,430 394,394 400,354 C402,336 420,332 420,350 C420,400 394,450 344,464 Z",
    }
    tail_tip = {"rest": "M414,386 C414,368 434,362 434,382 C434,392 432,400 428,408 Z",
                "wag": "M400,356 C400,340 420,332 420,350 C420,360 418,368 414,376 Z"}
    t = tails[tail]
    side = lambda x: 1 if x > 256 else -1
    out = [
        f'<ellipse cx="256" cy="483" rx="138" ry="11" fill="#000" opacity="0.28"/>',
        shape(fuzz(t, lambda x, y: 4, seed=seed, spacing=44, cover=0.35, flow=lambda x, y: (0.4, 0.2)),
              TAN, shade=TAN_SH, depth=7, blur=4, base=t),
        shape(fuzz(tail_tip[tail], 3.5, seed=seed + 9, spacing=14, cover=0.5), WHITE, base=tail_tip[tail]),
        shape(fuzz(torso, lambda x, y: 4 if y < 370 else 0, seed=seed + 1, spacing=40, cover=0.4,
                   flow=lambda x, y: (0.4 * side(x), 0.5)),
              TAN, shade=TAN_SH, light=TAN_LT, depth=18, blur=9, base=torso),
        # thighs
        f'<path d="M172,470 C164,432 176,406 202,404" stroke="{TAN_SH}" stroke-width="5" fill="none" '
        f'stroke-linecap="round" opacity="0.4"/>',
        f'<path d="M340,470 C348,432 336,406 310,404" stroke="{TAN_SH}" stroke-width="5" fill="none" '
        f'stroke-linecap="round" opacity="0.4"/>',
        # hind paws
        shape(f"M156,476 C156,464 172,460 190,462 C204,464 208,476 198,480 L162,481 C158,480 156,478 156,476 Z",
              WHITE, shade=WHITE_DK, depth=5, blur=3),
        shape(mirror("M156,476 C156,464 172,460 190,462 C204,464 208,476 198,480 L162,481 C158,480 156,478 156,476 Z", 256),
              WHITE, shade=WHITE_DK, depth=5, blur=3),
        shape(fuzz(leg_l, lambda x, y: 3.5 if 380 < y < 450 and x < 230 else 0, seed=seed + 5, spacing=18, cover=0.5),
              WHITE, shade=WHITE_DK, light=LAV_LT, depth=10, blur=5, shade_op=0.45, light_op=0.2, base=leg_l),
        shape(fuzz(leg_r, lambda x, y: 3.5 if 380 < y < 450 and x > 282 else 0, seed=seed + 6, spacing=18, cover=0.5),
              WHITE, shade=WHITE_DK, depth=10, blur=5, shade_op=0.45, base=leg_r),
        shape(fuzz(chest, lambda x, y: 6 if y > 360 else (4 if y > 320 else 0), seed=seed + 4, spacing=16,
                   cover=0.75, bend=0.3, flow=lambda x, y: (0, 1.0)),
              WHITE, shade=WHITE_DK, light=LAV_LT, depth=12, blur=7, shade_op=0.35, light_op=0.2, base=chest),
        strokes([(219, 472, -90, 7, 0), (231, 472, -90, 7, 0), (281, 472, -90, 7, 0), (293, 472, -90, 7, 0),
                 (236, 372, 100, 14, 3), (276, 372, 80, 14, -3), (256, 392, 90, 14, 0)],
                color=WHITE_SH, width=3),
    ]
    if part == "tail":
        out = out[1:3]
    elif part == "body":
        out = out[:1] + out[3:]
    return "".join(out)


def paw(x, y, length, seed, light=False):
    """Front leg lying flat, pointing left, toes at (x, y)."""
    d = (f"M{x + length},{y - 13} C{x + length * 0.6},{y - 14} {x + 30},{y - 16} {x + 12},{y - 15} "
         f"C{x - 2},{y - 14} {x - 8},{y - 6} {x - 8},{y + 1} C{x - 8},{y + 9} {x - 1},{y + 14} {x + 12},{y + 14} "
         f"C{x + 30},{y + 14} {x + length * 0.6},{y + 13} {x + length},{y + 13} Z")
    return (shape(d, WHITE, shade=WHITE_DK, light=LAV_LT if light else None, depth=8, blur=4, shade_op=0.5,
                  light_op=0.25)
            + strokes([(x + 4, y - 2, 180, 6, 0), (x + 5, y + 6, 180, 6, 0)], color=WHITE_DK, width=2.6))


CHEST_LYING = "M196,372 C214,352 250,350 270,368 C286,384 286,430 270,446 C250,456 214,456 200,446 Z"


def curled_body(seed=31):
    """Lying curled up, facing left; the head rests on the front paws."""
    body = ("M214,282 C250,240 340,236 396,262 C446,286 462,336 450,384 C440,420 408,440 360,442 "
            "L220,442 C200,442 196,420 200,400 C204,350 196,310 214,282 Z")
    thigh = "M332,440 C310,400 322,340 378,328 C422,320 448,350 444,388 C440,416 424,436 396,442 Z"
    hind = "M290,442 C290,430 308,424 332,426 C354,428 362,442 350,448 L302,450 C294,449 290,446 290,442 Z"
    tail = ("M448,384 C466,432 434,466 366,466 C330,466 300,465 276,462 C262,460 262,446 276,446 "
            "C306,448 336,450 374,444 C410,438 432,418 440,388 Z")
    tip = "M282,446 C272,446 262,447 260,453 C258,460 268,462 282,462 Z"
    out = [
        f'<ellipse cx="276" cy="458" rx="196" ry="14" fill="#000" opacity="0.28"/>',
        shape(fuzz(body, lambda x, y: 4 if y < 300 else 0, seed=seed, spacing=40, cover=0.4,
                   flow=lambda x, y: (0.3, -0.4)),
              TAN, shade=TAN_SH, light=TAN_LT, depth=20, blur=10, base=body),
        shape(thigh, TAN, shade=TAN_SH, light=TAN_LT, depth=12, blur=7, light_op=0.45),
        f'<path d="M348,332 C390,312 432,330 444,370" stroke="{TAN_LT}" stroke-width="5" fill="none" '
        f'stroke-linecap="round" opacity="0.6"/>',
        shape(hind, WHITE, shade=WHITE_DK, depth=6, blur=3),
        shape(fuzz(tail, lambda x, y: 4 if y > 452 else 0, seed=seed + 3, spacing=40, cover=0.35),
              TAN, shade=TAN_SH, light=TAN_LT, depth=8, blur=4, base=tail),
        shape(tip, WHITE, shade=WHITE_DK, depth=5, blur=3),
        # white chest the front legs come out of
        shape(fuzz(CHEST_LYING, lambda x, y: 5 if x > 250 else 0, seed=seed + 7, spacing=14, cover=0.6,
                   flow=lambda x, y: (0.6, 0.3)),
              WHITE, shade=WHITE_DK, depth=12, blur=6, shade_op=0.5, base=CHEST_LYING),
        paw(112, 440, 130, seed + 5),
        paw(126, 418, 120, seed + 6, light=True),
        strokes([(304, 440, 180, 6, 0)], color=WHITE_SH, width=2.6),
    ]
    return "".join(out)


def chin_shadow(x, y):
    return f'<ellipse cx="{x}" cy="{y}" rx="70" ry="12" fill="{WHITE_DK}" opacity="0.8" filter="url(#{soft_filter(6)})"/>'


def zzz(x, y, s=1.0, n=3):
    sizes = [52, 38, 26][:n]
    offs = [(0, 0), (40, -40), (72, -74)]
    out = []
    for k, (size, (dx, dy)) in enumerate(zip(sizes, offs)):
        out.append(f'<text x="{x + dx * s:.0f}" y="{y + dy * s:.0f}" font-size="{size * s:.0f}" '
                   f'opacity="{1 - k * 0.22:.2f}">z</text>')
    return (f'<g fill="{LAV}" font-family="Avenir Next, Helvetica Neue, Arial" font-weight="800">'
            f'{"".join(out)}</g>')


def sparkle(x, y, r, color, op=1.0):
    return (f'<path d="M{x},{y - r} C{x + r * 0.15},{y - r * 0.15} {x + r * 0.15},{y - r * 0.15} {x + r},{y} '
            f'C{x + r * 0.15},{y + r * 0.15} {x + r * 0.15},{y + r * 0.15} {x},{y + r} '
            f'C{x - r * 0.15},{y + r * 0.15} {x - r * 0.15},{y + r * 0.15} {x - r},{y} '
            f'C{x - r * 0.15},{y - r * 0.15} {x - r * 0.15},{y - r * 0.15} {x},{y - r} Z" fill="{color}" opacity="{op}"/>')


def svg(body, bg=None, size=512):
    back = f'<rect width="512" height="512" fill="{bg}"/>' if bg else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 512 512">'
            f'<defs>{"".join(DEFS)}</defs>{back}{body}</svg>')


def place(inner, x, y, s=1.0, rot=0):
    return f'<g transform="translate({x} {y}) rotate({rot}) scale({s})">{inner}</g>'


# ---------------------------------------------------------------- poses

def pose_awake():
    return sitting_body() + place(head("open", "smile"), 256, 196, 0.98, -3)


def pose_asleep():
    return (curled_body() + chin_shadow(200, 412)
            + place(head("closed", "rest", ears=("down", "down"), folds=("soft", "soft")), 196, 318, 0.80, -12)
            + zzz(300, 196))


def pose_guard():
    return (curled_body() + chin_shadow(200, 412)
            + place(head("peek", "rest", ears=("down", "up"), folds=("soft", "up")), 196, 318, 0.80, -8)
            + zzz(312, 196, 0.8, 1))


def pose_sleepy():
    return (sitting_body()
            + place(head("sleepy", "yawn", ears=("soft", "soft"), folds=("soft", "soft")), 256, 200, 0.98, 7)
            + zzz(440, 70, 0.6, 2))


def pose_morning():
    glow = radial([(0, SUN, 0.55), (0.5, SUN, 0.18), (1, SUN, 0)])
    return (f'<circle cx="256" cy="230" r="230" fill="{glow}"/>'
            + sitting_body(tail="wag")
            + f'<path d="M444,330 Q458,344 452,362 M458,314 Q478,336 470,364" stroke="{SUN}" stroke-width="5" '
              f'fill="none" stroke-linecap="round" opacity="0.8"/>'
            + place(head("bright", "open"), 256, 196, 0.98, -4))


def pose_proud():
    return (sitting_body(tail="wag")
            + place(head("happy", "open"), 256, 196, 0.98, 3)
            + sparkle(96, 120, 22, SUN) + sparkle(420, 96, 16, LAV_LT) + sparkle(438, 236, 12, SUN, 0.8)
            + sparkle(70, 250, 12, LAV_LT, 0.8))


POSES = {
    "lupita-awake": pose_awake,
    "lupita-asleep": pose_asleep,
    "lupita-guard": pose_guard,
    "lupita-sleepy": pose_sleepy,
    "lupita-morning": pose_morning,
    "lupita-proud": pose_proud,
}

# ---------------------------------------------------------------- animation rig
# The app animates Lupita (App/LupitaView.swift) by stacking these layers, each a full
# 512x512 canvas so they line up exactly, and rotating some around pivot points. Pivots are
# written to App/LupitaRig+Generated.swift as fractions of the canvas.

def to_canvas(p, x, y, s, rot):
    r = math.radians(rot)
    px, py = p[0] * s, p[1] * s
    return (x + px * math.cos(r) - py * math.sin(r), y + px * math.sin(r) + py * math.cos(r))



def rig_sitting(head_args, at, tail="rest", closed=("closed",), back=None):
    x, y, sc, rot = at
    layers = {}
    if back:
        layers["Back"] = back
    layers["Tail"] = lambda: sitting_body(tail=tail, part="tail")
    layers["Body"] = lambda: sitting_body(tail=tail, part="body")
    for name, only in (("EarL", "ear_l"), ("EarR", "ear_r"), ("Face", "face"), ("Eyes", "eyes")):
        layers[name] = (lambda only=only: place(head(**head_args, only=only), x, y, sc, rot))
    closed_args = dict(head_args, expr=closed[0])
    layers["EyesClosed"] = lambda: place(head(**closed_args, only="eyes"), x, y, sc, rot)
    pivots = {
        "earL": to_canvas((-64, -84), *at), "earR": to_canvas((64, -84), *at),
        "neck": to_canvas((0, 104), *at), "tail": (342, 454) if tail == "rest" else (340, 448),
    }
    return layers, pivots



def rig_lying(head_args, at):
    x, y, sc, rot = at
    layers = {
        "Body": lambda: curled_body() + chin_shadow(200, 412),
        "EarL": lambda: place(head(**head_args, only="ear_l"), x, y, sc, rot),
        "EarR": lambda: place(head(**head_args, only="ear_r"), x, y, sc, rot),
        "Face": lambda: place(head(**head_args, only="face") + head(**head_args, only="eyes"), x, y, sc, rot),
    }
    pivots = {"earL": to_canvas((-64, -84), *at), "earR": to_canvas((64, -84), *at),
              "neck": to_canvas((0, 104), *at), "zzz": (318, 176)}
    return layers, pivots


def rigs():
    glow = lambda: (f'<circle cx="256" cy="230" r="230" fill="{radial([(0, SUN, 0.55), (0.5, SUN, 0.18), (1, SUN, 0)])}"/>'
                    f'<path d="M444,330 Q458,344 452,362 M458,314 Q478,336 470,364" stroke="{SUN}" stroke-width="5" '
                    f'fill="none" stroke-linecap="round" opacity="0.8"/>')
    return {
        "Awake": rig_sitting(dict(expr="open", mouth_kind="smile"), (256, 196, 0.98, -3)),
        "Sleepy": rig_sitting(dict(expr="sleepy", mouth_kind="yawn", ears=("soft", "soft"), folds=("soft", "soft")),
                              (256, 200, 0.98, 7)),
        "Morning": rig_sitting(dict(expr="bright", mouth_kind="open"), (256, 196, 0.98, -4), tail="wag", back=glow),
        "Asleep": rig_lying(dict(expr="closed", mouth_kind="rest", ears=("down", "down"), folds=("soft", "soft")),
                            (196, 318, 0.80, -12)),
    }


RIG_PX = 900
RIG_DIR = os.path.join(OUT, "rig")


def write_rig(export):
    os.makedirs(RIG_DIR, exist_ok=True)
    swift = ["// Generated by Design/mascot/generate.py (animation rig). Don't edit by hand.",
             "import CoreGraphics", "", "extension LupitaRig {",
             "    /// Pose → layers and pivots. Pivots are fractions of the square canvas.",
             "    static let all: [String: LupitaRig] = ["]
    root = os.path.join(ROOT, "App/Assets.xcassets")
    if export:
        for old in os.listdir(root):
            if old.startswith("LupitaRig") and old.endswith(".imageset"):
                shutil.rmtree(os.path.join(root, old))
    for pose, (layers, pivots) in rigs().items():
        for layer, fn in layers.items():
            DEFS.clear()
            path = os.path.join(RIG_DIR, f"{pose.lower()}-{layer.lower()}.svg")
            with open(path, "w") as f:
                f.write(svg(fn()))
            if export:
                write_imageset(root, f"LupitaRig{pose}{layer}", path, RIG_PX)
        names = ", ".join(f'"{n}"' for n in layers)
        swift.append(f'        "Lupita{pose}": LupitaRig(')
        swift.append(f'            pose: "{pose}",')
        swift.append(f"            layers: [{names}],")
        pts = [f"            {k}: CGPoint(x: {v[0] / 512:.4f}, y: {v[1] / 512:.4f})" for k, v in pivots.items()]
        swift.append(",\n".join(pts) + "),")
    swift += ["    ]", "}", ""]
    with open(os.path.join(ROOT, "App/LupitaRig+Generated.swift"), "w") as f:
        f.write("\n".join(swift))


def badge(body, sky):
    """Lupita in a round sky: clipped circle, gradient, moon or sun, a few stars."""
    top, bottom, moon = SKIES[sky]
    cid = uid("clip")
    DEFS.append(f'<clipPath id="{cid}"><circle cx="256" cy="256" r="250"/></clipPath>')
    fill = linear([(0, top, 1), (1, bottom, 1)])
    rnd = random.Random(7)
    stars = "".join(
        f'<circle cx="{rnd.uniform(70, 440):.0f}" cy="{rnd.uniform(60, 230):.0f}" r="{rnd.uniform(1.8, 4):.1f}" '
        f'fill="#FFFFFF" opacity="{rnd.uniform(0.45, 0.95):.2f}"/>'
        for _ in range(14)
    ) if moon else ""
    if moon:
        glow = radial([(0, "#FFF6D8", 0.55), (1, "#FFF6D8", 0)])
        light = (f'<circle cx="372" cy="138" r="90" fill="{glow}"/>'
                 '<path d="M372 96 A42 42 0 1 1 372 180 A34 42 0 1 0 372 96 Z" fill="#FFF3D1"/>')
    else:
        glow = radial([(0, "#FFF1B8", 0.9), (1, "#FFD27A", 0)])
        light = f'<circle cx="256" cy="330" r="190" fill="{glow}"/><circle cx="256" cy="330" r="70" fill="#FFE59A"/>'
    hill = '<ellipse cx="256" cy="520" rx="330" ry="120" fill="#000000" opacity="0.28"/>'
    return (f'<g clip-path="url(#{cid})"><rect width="512" height="512" fill="{fill}"/>{stars}{light}{hill}'
            f'{place(body, 61, 92, 0.76)}</g>'
            '<circle cx="256" cy="256" r="249" fill="none" stroke="#FFFFFF" stroke-opacity="0.18" stroke-width="3"/>')


def render(src, dst, width):
    subprocess.run(["rsvg-convert", "-w", str(width), src, "-o", dst], check=True)


def write_imageset(root, name, svg_path, px):
    folder = os.path.join(root, name + ".imageset")
    os.makedirs(folder)
    render(svg_path, os.path.join(folder, name + ".png"), px)
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": [{"filename": name + ".png", "idiom": "universal", "scale": "3x"}],
                   "info": {"author": "xcode", "version": 1}}, f, indent=2)


def export_assets():
    for catalog, (px, poses) in BADGES.items():
        root = os.path.join(ROOT, catalog)
        for old in os.listdir(root):
            if old.startswith("Lupita") and old.endswith(".imageset"):
                shutil.rmtree(os.path.join(root, old))
        for pose in poses:
            write_imageset(root, "Lupita" + pose.capitalize(), os.path.join(OUT, f"lupita-{pose}-badge.svg"), px)
    for catalog, (px, poses) in ASSETS.items():
        root = os.path.join(ROOT, catalog)
        for old in os.listdir(root):
            if old.startswith("Lupita") and not old.startswith("LupitaRig") and old.endswith(".imageset"):
                shutil.rmtree(os.path.join(root, old))
        for pose in poses:
            name = "Lupita" + pose.capitalize()
            folder = os.path.join(root, name + ".imageset")
            os.makedirs(folder)
            render(os.path.join(OUT, f"lupita-{pose}.svg"), os.path.join(folder, name + ".png"), px)
            with open(os.path.join(folder, "Contents.json"), "w") as f:
                json.dump({"images": [{"filename": name + ".png", "idiom": "universal", "scale": "3x"}],
                           "info": {"author": "xcode", "version": 1}}, f, indent=2)


if __name__ == "__main__":
    sheet = []
    for name, fn in POSES.items():
        DEFS.clear()
        body = fn()
        with open(os.path.join(OUT, name + ".svg"), "w") as f:
            f.write(svg(body))
        sheet.append((body, list(DEFS)))
        pose = name.removeprefix("lupita-")
        for _, skies in BADGES.values():
            if pose in skies:
                with open(os.path.join(OUT, name + "-badge.svg"), "w") as f:
                    f.write(svg(badge(body, skies[pose])))
    # contact sheet on the app's dark background
    cols = 3
    rows = (len(sheet) + cols - 1) // cols
    cells, defs = [], []
    for i, (body, d) in enumerate(sheet):
        x, y = (i % cols) * 512, (i // cols) * 512
        cells.append(f'<g transform="translate({x} {y})"><rect width="512" height="512" fill="{NIGHT}"/>{body}</g>')
        defs += d
    with open(os.path.join(OUT, "sheet.svg"), "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{cols * 512}" height="{rows * 512}">'
                f'<defs>{"".join(defs)}</defs>{"".join(cells)}</svg>')
    if shutil.which("rsvg-convert"):
        for name in POSES:
            render(os.path.join(OUT, name + ".svg"), os.path.join(OUT, name + ".png"), 512)
        render(os.path.join(OUT, "sheet.svg"), os.path.join(OUT, "sheet.png"), cols * 512)
        write_rig("--export" in sys.argv)
        if "--export" in sys.argv:
            export_assets()
    elif "--export" in sys.argv:
        sys.exit("rsvg-convert not found: brew install librsvg")

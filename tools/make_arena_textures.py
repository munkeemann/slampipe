"""Makes the rooftop arena's textures (scripts/view/skyline.gd, rooftop.gd) into assets/arena/. Procedural and seeded,
so a rerun writes the same pictures; needs only Pillow.

    python tools/make_arena_textures.py [--only=sky,windows,...]

windows.png   2048 x 1024, the city's lit windows (an emission map), four styles side by side, 512 px (64 m) each:
              office strips, homes, dark glass, old dense blocks. 8 px a metre: a 2 m column, a 4 m floor. Each style
              tiles top to bottom, so a tower of any height wraps down its own column.
signs.png     1024 x 1024 neon signs on dark boards (no letters: abstract glyphs): eight 128 x 512 blades on top, eight
              512 x 128 banners below.
lights.png    16 x 1 palette for every small light (rails, aviation lights, trims, the floodlight faces): a mesh points
              all its corners at one texel (Skyline.L_* name the slots).
traffic.png   256 x 32 streaks of flying traffic (alpha = light): headlights on the top half, tail lights below. Scrolls.
haze.png      512 x 512 soft wisps (alpha), tiling, for the haze layers between the tower tops.
deck.jpg      1024 x 1024 roof plates, tiling (8 m).
billboard.png 1024 x 512 abstract neon art for the billboard, tiling left to right (it scrolls).
sky.jpg       4096 x 2048 equirectangular night sky: navy overhead, a magenta city glow on the horizon, low clouds lit
              from below; under the horizon the fog colour (FOG, = ArenaView.FOG_COLOR) so the far city melts into it.
"""
import math, os, random, sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "arena")
FOG = (52, 36, 80)          # keep equal to ArenaView.FOG_COLOR (sRGB)
SEED = 20261212


def tile_noise(w, h, cells_x, cells_y, rng, blur=0):
    """Smooth value noise that tiles both ways: random cells, tiled 3 x 3, scaled up, the middle cut out."""
    small = Image.new("L", (cells_x, cells_y))
    small.putdata([rng.randrange(256) for _ in range(cells_x * cells_y)])
    big = Image.new("L", (cells_x * 3, cells_y * 3))
    for i in range(3):
        for j in range(3):
            big.paste(small, (i * cells_x, j * cells_y))
    big = big.resize((w * 3, h * 3), Image.BICUBIC)
    if blur:
        big = big.filter(ImageFilter.GaussianBlur(blur))
    return big.crop((w, h, w * 2, h * 2))


def fbm(w, h, base_x, base_y, octaves, rng, wrap_y=True):
    """Octaves of tile_noise added up (each half the weight of the one before), normalised to 0..255."""
    acc = None
    total = 0.0
    weight = 1.0
    for o in range(octaves):
        cx, cy = base_x * (2 ** o), base_y * (2 ** o)
        n = tile_noise(w, h, cx, cy, rng)
        acc = n if acc is None else Image.blend(acc, n, weight / (total + weight))
        total += weight
        weight *= 0.5
    return stretch(acc)


def stretch(img):
    lo, hi = img.getextrema()
    if hi <= lo:
        return img
    return img.point(lambda v: int((v - lo) * 255 / (hi - lo)))


def mul(c, k):
    return tuple(max(0, min(255, int(round(v * k)))) for v in c)


# --- windows ----------------------------------------------------------------------------------------------------------

WARM = [(255, 214, 150), (255, 196, 120), (255, 230, 190), (255, 178, 92), (240, 220, 200)]
COOL = [(200, 218, 255), (180, 205, 255), (225, 235, 255)]
TINT = [(255, 90, 200), (90, 220, 255), (170, 110, 255)]


def windows():
    rng = random.Random(SEED + 1)
    W, H = 2048, 1024
    img = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(img)
    COL, FLOOR = 16, 32
    for style in range(4):
        x0 = style * 512
        for f in range(H // FLOOR):
            y = f * FLOOR
            if style == 0:
                # Offices: a glazed band per floor, lit in long runs, cool white; mullions every column.
                runs = []
                for _ in range(rng.choice([0, 0, 1, 1, 2])):
                    a = rng.randrange(0, 28)
                    b = min(32, a + rng.randrange(3, 20))
                    runs.append((a, b))
                k = rng.uniform(0.35, 0.85)
                c = rng.choice(COOL) if rng.random() < 0.65 else rng.choice(WARM)
                d.rectangle((x0, y + 10, x0 + 511, y + 23), fill=(9, 11, 20))
                for a, b in runs:
                    d.rectangle((x0 + a * COL, y + 10, x0 + b * COL - 1, y + 23), fill=mul(c, k * rng.uniform(0.8, 1.0)))
                for cidx in range(33):
                    d.rectangle((x0 + cidx * COL - 2, y + 10, x0 + cidx * COL + 1, y + 23), fill=(0, 0, 0))
            elif style == 1:
                # Homes: separate windows, about a third lit, warm, a few with a coloured glow (screens, neon).
                for cidx in range(32):
                    x = x0 + cidx * COL
                    r = rng.random()
                    if r < 0.3:
                        c = mul(rng.choice(WARM), rng.uniform(0.45, 1.0))
                    elif r < 0.33:
                        c = mul(rng.choice(TINT), rng.uniform(0.5, 0.9))
                    else:
                        c = (10, 11, 18)
                    d.rectangle((x + 4, y + 9, x + 11, y + 23), fill=c)
            elif style == 2:
                # Dark glass: tall panes, few lit, cool; every eighth floor a dim violet plant band.
                if f % 8 == 7:
                    d.rectangle((x0, y + 10, x0 + 511, y + 21), fill=(34, 20, 52))
                    continue
                for cidx in range(32):
                    x = x0 + cidx * COL
                    lit = rng.random() < 0.07
                    c = mul(rng.choice(COOL), rng.uniform(0.3, 0.65)) if lit else (7, 9, 16)
                    d.rectangle((x + 1, y + 2, x + 14, y + 29), fill=c)
            else:
                # Old dense blocks: two rows of small windows a floor, sodium and warm, the odd tinted one.
                for row in (5, 21):
                    for cidx in range(32):
                        x = x0 + cidx * COL
                        r = rng.random()
                        if r < 0.34:
                            c = mul(rng.choice([(255, 170, 80), (255, 200, 130), (255, 225, 170)]), rng.uniform(0.45, 1.0))
                        elif r < 0.37:
                            c = mul(rng.choice(TINT), rng.uniform(0.5, 0.9))
                        else:
                            c = (9, 9, 14)
                        d.rectangle((x + 5, y + row, x + 10, y + row + 7), fill=c)
    img.save(os.path.join(OUT, "windows.png"), optimize=True)


# --- signs ------------------------------------------------------------------------------------------------------------

NEON = [(255, 60, 200), (60, 225, 255), (170, 95, 255), (255, 190, 90), (255, 120, 175), (140, 170, 255)]


def glyph(d, x, y, s, rng, col, width):
    """An abstract blocky glyph in an s x s cell: a few strokes on a 3 x 3 grid (reads as signage, spells nothing)."""
    pts = [(x + s * (0.15 + 0.35 * i), y + s * (0.15 + 0.35 * j)) for j in range(3) for i in range(3)]
    for _ in range(rng.randrange(2, 5)):
        a, b = rng.sample(range(9), 2)
        pa, pb = pts[a], pts[b]
        if pa[0] != pb[0] and pa[1] != pb[1]:   # straight strokes only
            pb = (pb[0], pa[1]) if rng.random() < 0.5 else (pa[0], pb[1])
        d.line((pa, pb), fill=col, width=width)
    if rng.random() < 0.3:
        cx, cy = pts[4]
        r = s * 0.12
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=col, width=width)


def signs():
    rng = random.Random(SEED + 2)
    img = Image.new("RGB", (1024, 1024), (0, 0, 0))
    d = ImageDraw.Draw(img)
    boxes = [(i * 128, 0, i * 128 + 127, 511) for i in range(8)]
    boxes += [(c * 512, 512 + r * 128, c * 512 + 511, 512 + r * 128 + 127) for r in range(4) for c in range(2)]
    for n, (x0, y0, x1, y1) in enumerate(boxes):
        col = NEON[n % len(NEON)] if n < 12 else rng.choice(NEON)
        d.rectangle((x0 + 2, y0 + 2, x1 - 2, y1 - 2), fill=(14, 10, 22))
        d.rectangle((x0 + 6, y0 + 6, x1 - 6, y1 - 6), outline=col, width=4)
        vertical = (y1 - y0) > (x1 - x0)
        s = (x1 - x0 - 28) if vertical else (y1 - y0 - 28)
        steps = int(((y1 - y0) if vertical else (x1 - x0)) - 28) // s
        alt = rng.choice(NEON)
        for k in range(steps):
            gx = x0 + 14 if vertical else x0 + 14 + k * s
            gy = y0 + 14 + k * s if vertical else y0 + 14
            glyph(d, gx, gy, s, rng, col if k % 3 else alt, 7)
    glow = img.filter(ImageFilter.GaussianBlur(6))
    img = ImageChops.add(img, glow)
    img.save(os.path.join(OUT, "signs.png"), optimize=True)


# --- small textures ---------------------------------------------------------------------------------------------------

# Keep in step with Skyline's L_* slots.
PALETTE = [
    (235, 242, 255),   # 0 floodlight face, cool white
    (255, 40, 28),     # 1 aviation red
    (255, 55, 195),    # 2 magenta neon
    (50, 220, 255),    # 3 cyan neon
    (160, 90, 255),    # 4 violet neon
    (255, 178, 80),    # 5 sodium
    (195, 220, 255),   # 6 rail glow (as the pitch's glass rails)
    (120, 255, 110),   # 7 helipad edge, lime
    (255, 125, 175),   # 8 pink neon
    (255, 245, 225),   # 9 warm white (car headlights, lamps)
    (255, 30, 60),     # 10 tail light red
    (90, 120, 255),    # 11 blue
    (40, 30, 60),      # 12 dim violet (unlit trim)
    (255, 255, 255),   # 13 white
    (0, 0, 0),         # 14 black
    (0, 0, 0),         # 15 black
]


def lights():
    img = Image.new("RGB", (16, 1))
    img.putdata(PALETTE)
    img.save(os.path.join(OUT, "lights.png"))


def traffic():
    rng = random.Random(SEED + 3)
    W, H = 256, 32
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for half, base in ((0, (255, 240, 220)), (1, (255, 40, 60))):
        y0 = half * 16
        x = 0
        while x < W:
            ln = rng.randrange(6, 22)
            lane = rng.choice([4, 7, 10])
            k = rng.uniform(0.5, 1.0)
            c = mul(base, k)
            for i in range(ln):   # a streak brightest at its head
                a = int(255 * k * (0.25 + 0.75 * i / ln))
                xx = (x + i) % W
                d.line(((xx, y0 + lane), (xx, y0 + lane + 1)), fill=c + (a,))
            x += ln + rng.randrange(4, 30)
    img.save(os.path.join(OUT, "traffic.png"))


def haze():
    rng = random.Random(SEED + 4)
    n = fbm(512, 512, 4, 4, 4, rng)
    # A thin sheet everywhere, thicker in soft wisps.
    a = n.point(lambda v: int((0.3 + 0.7 * max(0.0, (v / 255.0 - 0.25) / 0.75) ** 1.4) * 255))
    img = Image.merge("RGBA", (Image.new("L", (512, 512), 255),) * 3 + (a,))
    img.save(os.path.join(OUT, "haze.png"), optimize=True)


def deck():
    rng = random.Random(SEED + 5)
    S = 1024                 # 8 m: 128 px a metre, 4 x 4 plates of 2 m
    base = fbm(S, S, 8, 8, 4, rng)
    img = Image.new("RGB", (S, S))
    tone = base.point(lambda v: int(34 + v * 0.07))
    img = Image.merge("RGB", (tone, tone.point(lambda v: v + 2), tone.point(lambda v: v + 9)))
    d = ImageDraw.Draw(img)
    for i in range(4):
        for j in range(4):
            k = rng.uniform(-6, 6)
            x0, y0 = i * 256, j * 256
            over = Image.new("RGB", (252, 252), (int(40 + k), int(42 + k), int(50 + k)))
            img.paste(Image.blend(img.crop((x0 + 2, y0 + 2, x0 + 254, y0 + 254)), over, 0.35), (x0 + 2, y0 + 2))
            for bx, by in ((10, 10), (244, 10), (10, 244), (244, 244)):
                d.ellipse((x0 + bx - 3, y0 + by - 3, x0 + bx + 3, y0 + by + 3), fill=(58, 60, 70))
    for i in range(5):
        d.line(((i * 256, 0), (i * 256, S)), fill=(16, 17, 22), width=4)
        d.line(((0, i * 256), (S, i * 256)), fill=(16, 17, 22), width=4)
    img.save(os.path.join(OUT, "deck.jpg"), quality=88)


def billboard():
    """Ribbons of neon over deep violet, periodic left to right so it scrolls without a seam."""
    W, H = 1024, 512
    img = Image.new("RGB", (W, H), (22, 8, 40))
    d = ImageDraw.Draw(img)
    rng = random.Random(SEED + 6)
    for band in range(7):
        col = [(255, 55, 195), (60, 225, 255), (170, 95, 255), (255, 125, 175)][band % 4]
        k1 = rng.choice([1, 2, 3])
        ph = rng.uniform(0, math.tau)
        amp = rng.uniform(60, 150)
        yc = rng.uniform(100, 412)
        wid = rng.randrange(6, 22)
        pts = [(x, yc + amp * math.sin(k1 * math.tau * x / W + ph)) for x in range(-8, W + 9, 8)]
        d.line(pts, fill=mul(col, 0.9), width=wid)
    for _ in range(26):   # shards
        x = rng.uniform(0, W)
        y = rng.uniform(0, H)
        s = rng.uniform(20, 70)
        col = rng.choice([(255, 55, 195), (60, 225, 255), (230, 220, 255)])
        tri = [(x, y), (x + s, y + s * 0.3), (x + s * 0.2, y + s)]
        for dx in (-W, 0, W):
            d.polygon([(p[0] + dx, p[1]) for p in tri], outline=col, width=3)
    glow = img.filter(ImageFilter.GaussianBlur(10))
    img = ImageChops.add(img, glow)
    for y in range(0, H, 4):   # scanlines
        d2 = ImageDraw.Draw(img)
        d2.line(((0, y), (W, y)), fill=(0, 0, 0), width=1)
    img.save(os.path.join(OUT, "billboard.png"), optimize=True)


def sky():
    rng = random.Random(SEED + 7)
    W, H = 4096, 2048
    # Elevation (degrees) -> colour, above the horizon.
    stops = [(0.0, (128, 58, 124)), (1.5, (110, 50, 118)), (5.0, (78, 38, 104)), (12.0, (46, 27, 80)),
             (25.0, (24, 18, 54)), (45.0, (13, 13, 36)), (90.0, (8, 9, 24))]

    def at(e):
        for (e0, c0), (e1, c1) in zip(stops, stops[1:]):
            if e <= e1:
                t = (e - e0) / (e1 - e0)
                return tuple(int(c0[i] + (c1[i] - c0[i]) * t) for i in range(3))
        return stops[-1][1]

    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        e = 90.0 - 180.0 * (y + 0.5) / H
        if e >= 0.0:
            c = at(e)
        else:
            # Just under the horizon the glow fades into the fog colour.
            t = min(1.0, -e / 2.0)
            c0 = at(0.0)
            c = tuple(int(c0[i] + (FOG[i] - c0[i]) * t) for i in range(3))
        d.line(((0, y), (W, y)), fill=c)
    # The glow is brighter toward some bearings (downtowns): a slow brightness swing round the horizon.
    swing = tile_noise(W, 1, 6, 1, rng).resize((W, H))
    glow_mask = Image.new("L", (1, H))
    glow_mask.putdata([int(255 * max(0.0, 1.0 - abs(90.0 - 180.0 * (y + 0.5) / H) / 14.0) ** 2) for y in range(H)])
    glow_mask = glow_mask.resize((W, H))
    bright = img.point(lambda v: min(255, int(v * 1.35)))
    img = Image.composite(bright, img, ImageChops.multiply(swing, glow_mask))
    # Low clouds lit from below: noise stretched along the horizon, from 2 to 30 degrees up, brightest low down.
    cl = fbm(W, H // 4, 16, 8, 5, rng)
    cl = cl.resize((W, H // 2), Image.BICUBIC)
    band = Image.new("L", (1, H // 2))
    vals = []
    for y in range(H // 2):
        e = 90.0 - 180.0 * (y + 0.5) / H
        k = 0.0 if e < 1.0 else min(1.0, (e - 1.0) / 4.0) * max(0.0, 1.0 - (e - 4.0) / 28.0)
        vals.append(int(255 * max(0.0, k)))
    band.putdata(vals)
    band = band.resize((W, H // 2))
    cover = cl.point(lambda v: int(max(0.0, (v / 255.0 - 0.45) / 0.55) ** 1.3 * 255))
    cover = ImageChops.multiply(cover, band).filter(ImageFilter.GaussianBlur(3))
    top = img.crop((0, 0, W, H // 2))
    lit = Image.new("RGB", (W, H // 2))
    ld = ImageDraw.Draw(lit)
    for y in range(H // 2):
        e = 90.0 - 180.0 * (y + 0.5) / H
        t = min(1.0, max(0.0, (e - 2.0) / 26.0))
        ld.line(((0, y), (W, y)), fill=tuple(int(a + (b - a) * t) for a, b in zip((150, 70, 140), (40, 30, 70))))
    top = Image.composite(Image.blend(top, lit, 0.8), top, cover.point(lambda v: int(v * 0.75)))
    # A few faint stars high up, through the gaps.
    sd = ImageDraw.Draw(top)
    for _ in range(260):
        x = rng.randrange(W)
        y = rng.randrange(0, int(H * 0.3))
        v = rng.randrange(60, 150)
        sd.point((x, y), fill=(v, v, min(255, v + 30)))
    img.paste(top, (0, 0))
    img.save(os.path.join(OUT, "sky.jpg"), quality=90)


ALL = {"windows": windows, "signs": signs, "lights": lights, "traffic": traffic, "haze": haze, "deck": deck,
       "billboard": billboard, "sky": sky}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = None
    for a in sys.argv[1:]:
        if a.startswith("--only="):
            only = a[7:].split(",")
    for name, fn in ALL.items():
        if only is None or name in only:
            fn()
            print("wrote", name)

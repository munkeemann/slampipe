"""Puts one of the logo options into the game, everywhere it shows. The options are docs/logo/logo_1.png to
logo_5.png (made with Gemini, tools/make_image.py), each with its icon, docs/logo/icon_N.png; docs/logo/options.png
shows them side by side, numbered, with each icon at 64 and 32 px.

    python tools/use_logo.py N        option N becomes the game's logo (writes assets/logo/)
    python tools/use_logo.py --cut    cuts Gemini's pictures (docs/logo/raw/logo_N.jpg, drawn on flat magenta) out to
                                      docs/logo/logo_N.png and icon_N.png (see-through), redraws docs/logo/options.png

assets/logo/ then holds:
  icon.png    256 px: the project icon (application/config/icon): the window icon on Linux, the fallback anywhere
  icon.ico    16 to 256 px: on Windows the window and taskbar icon (application/config/windows_native_icon) and
              Slampipe.exe's own icon (the Windows export preset's application/icon)
  splash.png  1600 x 900, the logo on the game's navy: the boot splash (application/boot_splash/image)
  logo.png    the logo cut out and trimmed: the front menu's title (scripts/view/menus.gd)
Godot imports the new pictures when the editor next opens (headless: Godot_console --headless --path . --import),
and the next build carries them. Needs Pillow.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs", "logo")
OUT = os.path.join(ROOT, "assets", "logo")
NAVY = (9, 15, 31)            # UiTheme.NAVY: the boot splash's background (bg_color in project.godot too)
EDGE = (8, 21, 48)            # the dark navy outline every option has round its outside
OPTIONS = 5
ICO_SIZES = [16, 24, 32, 48, 64, 128, 256]
# Each option's icon: the part of the 1024 px picture (x0, y0, x1, y1) that still reads at 16 to 64 px. Not listed:
# the whole logo.
MARK = {
    3: (170, 110, 856, 800),  # the S tile without the word under it
    4: (90, 80, 940, 684),    # the heavy's head, shoulders and fist with the ball, without the word
}
# Or a round icon: (centre x, centre y, radius), ringed in the outline's navy.
CIRCLE = {5: (561, 500, 100)}  # the ball smashing through
# Option 3's tile runs on behind its word: its icon draws the hidden bottom back in (the tile's box, corner radius,
# border width, fill, border colour, and the row from which the drawn tile takes over).
TILE = {3: ((178, 127, 846, 795), 110, 22, (36, 55, 88), EDGE, 742)}
# Gemini's slips, painted over before cutting out: a stray white spur between option 3's L and A.
RETOUCH = {3: [((310, 796, 341, 837), (9, 21, 47))]}


# --- cutting the options out ---

def key_out(im):
    """Gemini's picture on flat magenta -> RGBA. Alpha comes from how magenta a pixel is (min(r, b) - g: the logos
    have no magenta, pink or purple in them), measured against this picture's own background, and the magenta that
    blends into the soft edges is taken back out of their colour."""
    im = im.convert("RGB")
    w, h = im.size
    px = im.load()
    border = [px[x, y] for y in range(0, h, 3) for x in range(0, w, 3) if min(x, y, w - 1 - x, h - 1 - y) < 40]
    border.sort(key=lambda c: min(c[0], c[2]) - c[1])
    key = border[len(border) // 2]                       # the background's own colour (it drifts a little)
    least = border[len(border) // 100]                   # its least magenta (1st percentile)
    hi = min(least[0], least[2]) - least[1] - 8          # this magenta or more: background
    lo = 10                                              # this or less: the logo
    out = []
    pixels = im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata()
    for r, g, b in pixels:
        m = min(r, b) - g
        if m >= hi:
            out.append((0, 0, 0, 0))
            continue
        if m <= lo:
            out.append((r, g, b, 255))
            continue
        a = (hi - m) / float(hi - lo)
        # P = a * F + (1 - a) * key  ->  F. Where it is faint the sum is mostly noise: lean on the outline's navy.
        f = [max(0.0, min(255.0, (p - (1.0 - a) * k) / a)) for p, k in zip((r, g, b), key)]
        t = min(1.0, a / 0.4)
        out.append(tuple(int(e + (c - e) * t) for e, c in zip(EDGE, f)) + (int(a * 255 + 0.5),))
    res = Image.new("RGBA", (w, h))
    res.putdata(out)
    return res


def trimmed(im, pad=0):
    box = im.getchannel("A").point(lambda v: 255 if v > 12 else 0).getbbox()
    if box is None:
        return im
    x0, y0, x1, y1 = box
    return im.crop((max(0, x0 - pad), max(0, y0 - pad), min(im.width, x1 + pad), min(im.height, y1 + pad)))


def square(im, margin=0.03):
    """im (trimmed) centred on a see-through square with a small margin."""
    side = int(max(im.size) * (1.0 + 2.0 * margin))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(im, ((side - im.width) // 2, (side - im.height) // 2))
    return sq


def make_icon(logo, n):
    """The option's icon: square, see-through round it, 512 px."""
    part = logo
    if n in TILE:
        (x0, y0, x1, y1), radius, width, fill, edge, take = TILE[n]
        drawn = Image.new("RGBA", logo.size, (0, 0, 0, 0))
        ImageDraw.Draw(drawn).rounded_rectangle((x0, y0, x1, y1), radius=radius, fill=fill + (255,),
                                                outline=edge + (255,), width=width)
        fade = Image.new("L", logo.size, 255)           # the picture down to `take`, then the drawn tile
        d = ImageDraw.Draw(fade)
        for y in range(take - 12, logo.height):
            d.line([(0, y), (logo.width, y)], fill=max(0, int(255 * (take - y) / 12)))
        part = Image.composite(logo, drawn, fade)
    if n in MARK:
        part = part.crop(MARK[n])
    if n in CIRCLE:
        cx, cy, r = CIRCLE[n]
        part = part.crop((cx - r, cy - r, cx + r, cy + r))
        ring = Image.new("L", part.size, 0)
        ImageDraw.Draw(ring).ellipse((0, 0, 2 * r - 1, 2 * r - 1), fill=255)
        part.putalpha(Image.composite(part.getchannel("A"), ring, ring))
        ImageDraw.Draw(part).ellipse((0, 0, 2 * r - 1, 2 * r - 1), outline=EDGE + (255,), width=max(2, r // 14))
    ic = square(trimmed(part))
    return ic.resize((512, 512), Image.LANCZOS)


def sized(im, px):
    """Down to px, a touch sharper at the small sizes (where Lanczos alone goes soft)."""
    small = im.resize((px, px), Image.LANCZOS)
    if px <= 48:
        small = small.filter(ImageFilter.UnsharpMask(radius=0.6, percent=60, threshold=1))
    return small


def font(px):
    for f in ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]:
        if os.path.exists(f):
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def contact_sheet(options):
    """The options side by side on the game's navy, numbered, each with its icon at 64 and 32 px on navy and on a
    light grey (a dark and a light taskbar)."""
    cell, gap, top = 400, 24, 70
    w = gap + len(options) * (cell + gap)
    h = top + cell + 130
    sheet = Image.new("RGBA", (w, h), NAVY + (255,))
    d = ImageDraw.Draw(sheet)
    for i, (n, logo, ic) in enumerate(options):
        x = gap + i * (cell + gap)
        d.text((x + cell // 2, top // 2), str(n), font=font(44), fill=(255, 217, 90), anchor="mm")
        big = trimmed(logo)
        big.thumbnail((cell, cell), Image.LANCZOS)
        sheet.alpha_composite(big, (x + (cell - big.width) // 2, top + (cell - big.height) // 2))
        y = top + cell + 30
        cx = x + 40
        for bg in (NAVY, (225, 228, 235)):
            d.rectangle([cx - 8, y - 8, cx + 64 + 16 + 32 + 8, y + 64 + 8], fill=bg + (255,))
            sheet.alpha_composite(sized(ic, 64), (cx, y))
            sheet.alpha_composite(sized(ic, 32), (cx + 64 + 16, y + 32))
            cx += 64 + 16 + 32 + 40
    return sheet


def cut():
    options = []
    for n in range(1, OPTIONS + 1):
        raw = sorted(glob.glob(os.path.join(DOCS, "raw", "logo_%d.*" % n)))
        if not raw:
            print("no picture for option %d in docs/logo/raw/" % n)
            continue
        im = Image.open(raw[0]).convert("RGB")
        for box, colour in RETOUCH.get(n, []):
            ImageDraw.Draw(im).rectangle(box, fill=colour)
        logo = key_out(im)
        ic = make_icon(logo, n)
        logo.save(os.path.join(DOCS, "logo_%d.png" % n), optimize=True)
        ic.save(os.path.join(DOCS, "icon_%d.png" % n), optimize=True)
        options.append((n, logo, ic))
        print("cut docs/logo/logo_%d.png and icon_%d.png" % (n, n))
    contact_sheet(options).convert("RGB").save(os.path.join(DOCS, "options.png"), optimize=True)
    print("drew docs/logo/options.png")


# --- putting one in ---

def use(n):
    paths = [os.path.join(DOCS, "%s_%d.png" % (k, n)) for k in ("logo", "icon")]
    for p in paths:
        if not os.path.exists(p):
            sys.exit("no %s (python tools/use_logo.py --cut makes it from docs/logo/raw/)" % os.path.relpath(p, ROOT))
    logo, ic = (Image.open(p).convert("RGBA") for p in paths)
    os.makedirs(OUT, exist_ok=True)
    whole = trimmed(logo, pad=2)
    # The front menu shows it 200 canvas px high (320 at 2560 x 1440); menus.gd mipmaps it.
    menu = whole.copy()
    menu.thumbnail((800, 400), Image.LANCZOS)
    menu.save(os.path.join(OUT, "logo.png"), optimize=True)
    # Boot splash: the logo on navy, 1600 x 900 like the game's canvas (Godot fits it to the window, bars in navy).
    splash = Image.new("RGBA", (1600, 900), NAVY + (255,))
    big = whole.copy()
    big.thumbnail((1000, 560), Image.LANCZOS)
    splash.alpha_composite(big, ((1600 - big.width) // 2, (900 - big.height) // 2))
    splash.convert("RGB").save(os.path.join(OUT, "splash.png"), optimize=True)
    # Icons.
    sized(ic, 256).save(os.path.join(OUT, "icon.png"), optimize=True)
    sizes = [sized(ic, s) for s in ICO_SIZES]
    sizes[-1].save(os.path.join(OUT, "icon.ico"), format="ICO", sizes=[(s, s) for s in ICO_SIZES],
                   append_images=sizes[:-1])
    for name in ["logo.png", "splash.png", "icon.png", "icon.ico"]:
        print("  assets/logo/%-11s %4d KB" % (name, os.path.getsize(os.path.join(OUT, name)) // 1024))
    print("Option %d is the logo now. Re-import (open the editor, or Godot_console --headless --path . --import)." % n)


def main():
    args = sys.argv[1:]
    if args == ["--cut"]:
        cut()
    elif len(args) == 1 and args[0].isdigit() and 1 <= int(args[0]) <= OPTIONS:
        use(int(args[0]))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

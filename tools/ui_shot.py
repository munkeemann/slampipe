"""Draws tools/ui_shot.gd's layout dumps as flat mock-ups: every box in its colours, every line of text at its size
and place, the pictures (the logo), the cyan outline on whatever has focus, the crosshair overlays, and a plain
stand-in for the 3D view. Not a screenshot: no real font rendering, shadows or 3D. Good for checking layout: overlap,
clipping, text past its box, things off the screen.

    python tools/ui_shot.py <dir with the .json dumps> [--only=front]

Writes <name>.png beside each <name>.json, at the window's real pixel size. Needs Pillow.
"""
import glob
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
FONTS = ["C:/Windows/Fonts/seguisb.ttf", "C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf",
         "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]
_fonts = {}


def font(px):
    px = max(6, int(round(px)))
    if px not in _fonts:
        for f in FONTS:
            if os.path.exists(f):
                _fonts[px] = ImageFont.truetype(f, px)
                break
        else:
            _fonts[px] = ImageFont.load_default()
    return _fonts[px]


def rgba(c, alpha=1.0):
    return (int(c[0] * 255), int(c[1] * 255), int(c[2] * 255), int(max(0.0, min(1.0, c[3] * alpha)) * 255))


def backdrop(w, h, cells, k, is_match):
    """A stand-in for the 3D view: floor and glass in the game's blues, one per split cell."""
    img = Image.new("RGBA", (w, h), (10, 16, 30, 255))
    d = ImageDraw.Draw(img)
    rects = [[c[0] * k, c[1] * k, c[2] * k, c[3] * k] for c in cells] if (is_match and cells) else [[0, 0, w, h]]
    for x, y, cw, ch in rects:
        horizon = y + ch * 0.42
        for i in range(int(ch)):
            yy = y + i
            t = i / max(ch, 1)
            if yy < horizon:
                col = (int(14 + 26 * t), int(26 + 40 * t), int(52 + 60 * t), 255)
            else:
                col = (int(48 + 30 * t), int(66 + 34 * t), int(92 + 30 * t), 255)
            d.line([(x, yy), (x + cw, yy)], fill=col)
        d.line([(x, horizon), (x + cw, horizon)], fill=(150, 200, 230, 255), width=max(1, int(2 * k)))
    return img


def layer_draw(img, fn):
    """Draws on a clear layer and puts it over img (so see-through colours blend)."""
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fn(ImageDraw.Draw(over), over)
    return Image.alpha_composite(img, over)


def draw_box(img, r, box, k, alpha):
    x0, y0, x1, y1 = r[0] * k, r[1] * k, (r[0] + r[2]) * k, (r[1] + r[3]) * k
    if x1 - x0 < 1 or y1 - y0 < 1:
        return img
    rad = min(box.get("radius", 0) * k, (x1 - x0) / 2, (y1 - y0) / 2)
    bw = box.get("width", 0) * k
    if box.get("glow"):
        g = box["glow"]
        grow = box.get("glow_size", 8) * k

        def glow(d, over):
            d.rounded_rectangle([x0 - grow * 0.5, y0 - grow * 0.5, x1 + grow * 0.5, y1 + grow * 0.5], radius=rad + grow * 0.5,
                                outline=rgba(g, alpha), width=max(2, int(grow * 0.7)))
        over = Image.new("RGBA", img.size, (0, 0, 0, 0))
        glow(ImageDraw.Draw(over), over)
        img = Image.alpha_composite(img, over.filter(ImageFilter.GaussianBlur(max(1.0, grow * 0.45))))

    def body(d, over):
        fill = rgba(box["fill"], alpha) if box.get("fill") else None
        if fill and fill[3] == 0:
            fill = None
        outline = rgba(box["border"], alpha) if bw > 0 else None
        d.rounded_rectangle([x0, y0, x1, y1], radius=rad, fill=fill, outline=outline, width=max(1, int(round(bw))) if outline else 0)
        wb = box.get("width_bottom", 0) * k
        if outline and wb > bw + 0.5:
            d.rectangle([x0 + rad, y1 - wb, x1 - rad, y1], fill=outline)
    return layer_draw(img, body)


def wrap(text, f, max_w, squeeze):
    lines = []
    for para in text.split("\n"):
        cur = ""
        for word in para.split(" "):
            trial = (cur + " " + word) if cur else word
            if f.getlength(trial) * squeeze <= max_w or not cur:
                cur = trial
            else:
                lines.append(cur)
                cur = word
        lines.append(cur)
    return lines


def draw_text(img, n, k, alpha):
    r = n["rect"]
    size = n["font"] * k
    f = font(size * 0.98)
    text = n["text"]
    # Godot measured the text; squeeze ours to the same width so what fits there fits here.
    longest = max(text.split("\n"), key=lambda s: f.getlength(s))
    pil_w = max(f.getlength(longest), 1.0)
    squeeze = (n["text_w"] * k) / pil_w if n["text_w"] > 0 else 1.0
    lines = wrap(text, f, r[2] * k, squeeze) if n.get("wrap") else text.split("\n")
    line_h = (n.get("line_h") or n["text_h"] / max(1, text.count("\n") + 1)) * k
    total_h = line_h * len(lines)
    y = r[1] * k
    va = n.get("valign", 0)
    if va == 1:
        y += (r[3] * k - total_h) / 2
    elif va == 2:
        y += r[3] * k - total_h
    col = rgba(n["color"], alpha)
    out_w = n.get("outline", 0) * k * 0.5
    out_c = rgba(n.get("outline_color", [0, 0, 0, 0.85]), alpha)
    asc, desc = f.getmetrics()
    for i, line in enumerate(lines):
        if not line:
            continue
        w = f.getlength(line)
        pad = int(out_w) + 4
        tile = Image.new("RGBA", (int(w) + pad * 2 + 2, asc + desc + pad * 2), (0, 0, 0, 0))
        td = ImageDraw.Draw(tile)
        if out_w >= 1:
            td.text((pad, pad), line, font=f, fill=col, stroke_width=int(round(out_w)), stroke_fill=out_c)
        else:
            td.text((pad, pad), line, font=f, fill=col)
        tw = max(1, int(round(tile.width * squeeze)))
        if abs(squeeze - 1.0) > 0.02:
            tile = tile.resize((tw, tile.height), Image.LANCZOS)
        line_w = w * squeeze
        x = r[0] * k
        ha = n.get("halign", 0)
        if ha == 1:
            x += (r[2] * k - line_w) / 2
        elif ha == 2:
            x += r[2] * k - line_w
        ty = y + i * line_h + (line_h - (asc + desc)) / 2
        img.alpha_composite(tile, (max(0, int(x - pad * squeeze)), max(0, int(ty - pad)))) if 0 <= int(x - pad * squeeze) < img.width and 0 <= int(ty - pad) < img.height else None
    return img


def draw_image(img, n, k, alpha):
    """A picture (the front menu's logo): its file, fitted into its rectangle and centred."""
    path = n["image"].replace("res://", ROOT + "/")
    if not os.path.exists(path):
        return img
    pic = Image.open(path).convert("RGBA")
    x, y, rw, rh = [v * k for v in n["rect"]]
    s = min(rw / pic.width, rh / pic.height)
    if s <= 0:
        return img
    pic = pic.resize((max(1, int(pic.width * s)), max(1, int(pic.height * s))), Image.LANCZOS)
    if alpha < 1.0:
        pic.putalpha(pic.getchannel("A").point(lambda v: int(v * alpha)))
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    over.paste(pic, (int(x + (rw - pic.width) / 2), int(y + (rh - pic.height) / 2)))
    return Image.alpha_composite(img, over)


def render(path):
    data = json.load(open(path, encoding="utf-8"))
    w, h = data["window"]
    k = w / data["canvas"][0]
    img = backdrop(w, h, data.get("cells", []), k, data.get("match", False))
    for n in data["nodes"]:
        alpha = n.get("alpha", 1.0)
        if alpha < 0.02:
            continue
        if n.get("view"):
            continue
        if n.get("shapes"):
            def shapes(d, over, n=n):
                for s in n["shapes"]:
                    c = rgba(s["color"], alpha)
                    if "rect" in s:
                        x, y, rw, rh = [v * k for v in s["rect"]]
                        if s.get("outline", 0) > 0:
                            d.rectangle([x, y, x + rw - 1, y + rh - 1], outline=c, width=max(1, int(s["outline"] * k)))
                        elif rw >= 1 and rh >= 1:
                            d.rectangle([x, y, x + rw, y + rh], fill=c)
                    else:
                        x0, y0, x1, y1 = [v * k for v in s["line"]]
                        d.line([(x0, y0), (x1, y1)], fill=(0, 0, 0, 180), width=max(2, int(s["width"] * k * 2)))
                        d.line([(x0, y0), (x1, y1)], fill=c, width=max(1, int(s["width"] * k)))
            img = layer_draw(img, shapes)
            continue
        if n.get("image"):
            img = draw_image(img, n, k, alpha)
        if n.get("box"):
            img = draw_box(img, n["rect"], n["box"], k, alpha)
        if n.get("bar"):
            r = n["rect"]
            bar = {"fill": n["bar"]["fill"], "border": [0, 0, 0, 0], "width": 0, "radius": 2}
            img = draw_box(img, [r[0], r[1], r[2] * n["bar"]["value"], r[3]], bar, k, alpha)
        if n.get("text"):
            img = draw_text(img, n, k, alpha)
        if n.get("focus"):
            img = draw_box(img, n["rect"], n["focus"], k, alpha)
    out = os.path.splitext(path)[0] + ".png"
    img.convert("RGB").save(out)
    return out, data.get("problems", [])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only = [a[7:].split(",") for a in sys.argv[1:] if a.startswith("--only=")]
    if not args:
        print(__doc__)
        return 1
    files = sorted(glob.glob(os.path.join(args[0], "*.json")))
    if only:
        files = [f for f in files if any(os.path.basename(f).startswith(o + "_") for o in only[0])]
    bad = 0
    for f in files:
        out, problems = render(f)
        bad += len(problems)
        print("%s  %s" % ("LOOK" if problems else "ok  ", out))
    print("ui_shot.py: %d pictures, %d problems noted by ui_shot.gd" % (len(files), bad))
    return 0


if __name__ == "__main__":
    sys.exit(main())

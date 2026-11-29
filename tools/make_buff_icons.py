"""MedUI buff icons on one badge style.

Each existing picture is kept as the template and put on the same badge: a
dark rounded tile, a rim tinted from the picture's own main color (silver
for white pictures, red for debuffs), a soft glow and drop shadow behind
it, and every picture trimmed and scaled to the same size. Icons with no
picture yet are drawn here (Invisibility).

The originals are read from <originals dir>, so the script can be run again
after changing the style without stacking badges.

usage (from the repo root):
    python tools/make_buff_icons.py tools/icon_sources src/resources/icons [preview.png]
"""
import colorsys
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 128        # the icon
ART = 86          # the picture's box inside the tile
SS = 4            # supersampling for shapes drawn here

# picture file -> "buff" or "debuff"
ICONS = {
    "armor.png": "buff", "bless.png": "buff", "blind.png": "debuff",
    "breathwater.png": "buff", "detect_evil.png": "buff", "detect_good.png": "buff",
    "detect_inv.png": "buff", "detect_magic.png": "buff", "fireshield.png": "buff",
    "iceshield.png": "buff", "infravision.png": "buff", "levitate.png": "buff",
    "manashield.png": "buff", "phanimages.png": "buff", "prot_fire.png": "buff",
    "prot_ice.png": "buff", "prot_lightning.png": "buff", "protfromevil.png": "buff",
    "protfromgood.png": "buff", "quickness.png": "buff", "sanc.png": "buff",
    "senselife.png": "buff", "shield.png": "buff", "stoneskin_shield.png": "buff",
    "strength.png": "buff",
    "cursed.png": "debuff", "plague.png": "debuff", "poison.png": "debuff",
}

# Gauge icons: no tile, just the symbol. picture file -> (how to lift the
# symbol off its disc, the gauge's color, the luminance ramp for "light")
GAUGES = {
    "hp.png":     (None,     (220, 40, 40), None),  # already a bare heart
    "mana.png":   ("light-ring", (70, 130, 235), (70, 100)),  # light swirl on a dark disc with a light rim
    "mv.png":     ("boot",   (245, 200, 40), None),  # drawn here: a boot with speed lines
    "breath.png": ("light",  (60, 190, 90), (95, 145)),  # light wind lines on a dark disc
}
GLYPH = 108       # the symbol's box in a gauge icon


def trim(im):
    box = im.getchannel("A").point(lambda a: 255 if a > 16 else 0).getbbox()
    return im.crop(box) if box else im


def fit(im, box):
    w, h = im.size
    s = box / max(w, h)
    return im.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)


def main_color(im):
    """The most common saturated color of the picture, or None for a white
    or gray one."""
    small = im.resize((48, 48), Image.LANCZOS).convert("RGBA")
    buckets = {}
    for y in range(small.height):
        for x in range(small.width):
            r, g, b, a = small.getpixel((x, y))
            if a < 128:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.35 or v < 0.3:
                continue
            key = round(h * 24) % 24
            n, sr, sg, sb = buckets.get(key, (0, 0, 0, 0))
            buckets[key] = (n + 1, sr + r, sg + g, sb + b)
    if not buckets:
        return None
    n, sr, sg, sb = max(buckets.values())
    return (sr // n, sg // n, sb // n)


def recolor(c, v, s=None):
    h, ss, _ = colorsys.rgb_to_hsv(*(x / 255 for x in c))
    r, g, b = colorsys.hsv_to_rgb(h, ss if s is None else s, v)
    return (round(r * 255), round(g * 255), round(b * 255))


def strip_square_background(im):
    """Breathe Water has its bubbles on a blue square: keep only the bubbles."""
    out = Image.new("RGBA", im.size)
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = im.getpixel((x, y))
            if a and min(r, g, b) > 150:          # the white bubbles
                out.putpixel((x, y), (235, 245, 255, a))
            elif a and max(r, g, b) < 40:         # their dark outlines
                out.putpixel((x, y), (20, 90, 160, a))
    return out


DEBUFF_RIM = (235, 45, 45)
AMBER = (225, 160, 60)


def tile(rim, debuff=False):
    big = SIZE * SS
    inset, radius = 5 * SS, 24 * SS
    body = Image.new("RGBA", (big, big))
    bd = ImageDraw.Draw(body)
    # a debuff's tile is dark red, a buff's dark gray
    top, bottom = ((78, 22, 26), (32, 8, 10)) if debuff else ((52, 52, 62), (18, 18, 24))
    for y in range(big):
        f = y / big
        c = tuple(round(a + (b - a) * f) for a, b in zip(top, bottom))
        bd.line([(0, y), (big, y)], fill=c + (255,))
    mask = Image.new("L", (big, big))
    ImageDraw.Draw(mask).rounded_rectangle([inset, inset, big - inset, big - inset], radius, fill=255)
    t = Image.new("RGBA", (big, big))
    t.paste(body, (0, 0), mask)
    d = ImageDraw.Draw(t)
    d.rounded_rectangle([inset, inset, big - inset, big - inset], radius, outline=rim + (255,), width=5 * SS)
    hi = 10 * SS
    d.rounded_rectangle([hi, hi, big - hi, big - hi], radius - 5 * SS, outline=(255, 255, 255, 28), width=2 * SS)
    return t.resize((SIZE, SIZE), Image.LANCZOS)


def badge(art, kind):
    color = main_color(art)
    debuff = kind == "debuff"
    if debuff:
        # bright red rim on a dark red tile: bad at a glance
        rim = DEBUFF_RIM
        color = color or (230, 80, 80)
    elif color is None:
        color, rim = (235, 235, 245), (185, 188, 200)
    else:
        rim = recolor(color, 0.85, 0.75)
        # red is kept for debuffs, so a red or red-orange buff gets amber
        hue = colorsys.rgb_to_hsv(*(c / 255 for c in rim))[0] * 360
        if hue < 22 or hue > 330:
            rim = AMBER
    out = tile(rim, debuff)
    art = fit(trim(art), ART)
    x, y = (SIZE - art.width) // 2, (SIZE - art.height) // 2

    glow = Image.new("RGBA", (SIZE, SIZE))
    shape = Image.new("RGBA", art.size, color + (0,))
    shape.putalpha(art.getchannel("A").point(lambda a: round(a * 0.55)))
    glow.alpha_composite(shape, (x, y))
    out.alpha_composite(glow.filter(ImageFilter.GaussianBlur(7)))

    shadow = Image.new("RGBA", (SIZE, SIZE))
    sh = Image.new("RGBA", art.size, (0, 0, 0, 0))
    sh.putalpha(art.getchannel("A").point(lambda a: round(a * 0.6)))
    shadow.alpha_composite(sh, (x + 2, y + 3))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(2)))

    out.alpha_composite(art, (x, y))
    return out


def figure_mask(n):
    """A standing figure, like Sense Life's and Levitate's, on an n x n mask."""
    m = Image.new("L", (n, n))
    d = ImageDraw.Draw(m)
    s = n / 256
    d.ellipse([100 * s, 12 * s, 156 * s, 68 * s], fill=255)                     # head
    d.rounded_rectangle([80 * s, 78 * s, 176 * s, 170 * s], 34 * s, fill=255)  # torso
    # arms, joined to the shoulders and angled a little outward
    for side in (-1, 1):
        cx = 128 + side * 58
        d.polygon([((cx - 12 * side) * s, 92 * s), ((cx + 12 * side) * s, 92 * s),
                   ((cx + 20 * side) * s, 160 * s), ((cx - 2 * side) * s, 164 * s)], fill=255)
        d.ellipse([(cx + 9 * side - 13) * s, 150 * s, (cx + 9 * side + 13) * s, 176 * s], fill=255)
        d.ellipse([(cx - 16) * s, 80 * s, (cx + 16) * s, 112 * s], fill=255)
    # legs, overlapping the torso so the outline runs on
    d.rounded_rectangle([92 * s, 150 * s, 124 * s, 244 * s], 16 * s, fill=255)
    d.rounded_rectangle([132 * s, 150 * s, 164 * s, 244 * s], 16 * s, fill=255)
    return m


def draw_invisibility():
    """The figure as a dashed outline with a faint fill fading from left to
    right, and two sparkles: someone who is there but can't be seen."""
    n = 256 * SS
    mask = figure_mask(n)
    col = (170, 140, 255)

    # faint fill, fading out toward the right
    fade = Image.linear_gradient("L").rotate(90).resize((n, n)).point(lambda v: round(150 - v * 0.45))
    out = Image.new("RGBA", (n, n), col + (0,))
    out.putalpha(ImageChops.multiply(mask, fade))

    # outline: a thin band along the mask's edge, cut into dashes by a
    # checkerboard of large squares, so the dashes run along it at any angle
    w = 4 * SS
    edge = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(2 * w + 1)), mask)
    cells = Image.new("L", (n, n))
    cd = ImageDraw.Draw(cells)
    step = 20 * SS
    for gy in range(0, n, step):
        for gx in range(0, n, step):
            if (gx // step + gy // step) % 2 == 0:
                cd.rectangle([gx, gy, gx + step - 1, gy + step - 1], fill=255)
    cells = cells.rotate(30, resample=Image.NEAREST)
    dashes = ImageChops.multiply(edge, cells)
    line = Image.new("RGBA", (n, n), (225, 210, 255, 0))
    line.putalpha(dashes)
    out.alpha_composite(line)

    d = ImageDraw.Draw(out)

    def sparkle(cx, cy, r):
        cx, cy, r = cx * SS, cy * SS, r * SS
        k = 0.2
        d.polygon([(cx, cy - r), (cx + r * k, cy - r * k), (cx + r, cy), (cx + r * k, cy + r * k),
                   (cx, cy + r), (cx - r * k, cy + r * k), (cx - r, cy), (cx - r * k, cy - r * k)],
                  fill=(255, 255, 255, 255))

    sparkle(214, 40, 30)
    sparkle(34, 196, 20)
    return out.resize((256, 256), Image.LANCZOS)


def symbol_mask(im, how, ramp=None):
    """The symbol's shape as an L mask: the picture's own alpha, or the
    light (or orange) parts of a symbol drawn on a disc."""
    if how is None:
        return im.getchannel("A")
    m = Image.new("L", im.size)
    cx, cy = im.width / 2, im.height / 2
    ring = min(cx, cy) * 0.84
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = im.getpixel((x, y))
            if a < 128:
                continue
            if how == "light-ring" and math.hypot(x + 0.5 - cx, y + 0.5 - cy) > ring:
                continue                              # the disc's light rim
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if how in ("light", "light-ring"):
                lum = 0.3 * r + 0.59 * g + 0.11 * b
                lo, hi = ramp
                keep = max(0.0, min(1.0, (lum - lo) / (hi - lo)))
            else:  # orange against yellow
                keep = 1.0 if (h * 360 < 44 and s > 0.45) else 0.0
            m.putpixel((x, y), round(keep * a))
    return m


def draw_boot():
    """Movement: a boot seen from the side, toe to the right, with three
    speed lines trailing behind it. Gaps cut across it mark the cuff and
    the sole. Returned as a white picture whose alpha is the shape."""
    n = 256 * SS
    s = SS
    m = Image.new("L", (n, n))
    d = ImageDraw.Draw(m)
    def poly(points):
        d.polygon([(x * s, y * s) for x, y in points], fill=255)

    # the upper: a shaft a little narrower at the ankle, the back curving
    # into the heel, the front sloping down the instep to a round toe
    poly([(100, 30), (172, 30), (170, 96), (174, 128), (190, 146), (214, 156), (236, 164),
          (248, 178), (252, 196), (250, 204), (96, 204), (94, 176), (98, 140), (96, 96)])
    d.ellipse([224 * s, 160 * s, 256 * s, 206 * s], fill=255)        # round toe
    d.rounded_rectangle([92 * s, 14 * s, 180 * s, 42 * s], 9 * s, fill=255)    # folded cuff
    d.rectangle([88 * s, 42 * s, 184 * s, 50 * s], fill=0)                      # gap under it
    # the sole, a gap below the upper, with a raised heel at the back
    d.rounded_rectangle([96 * s, 212 * s, 254 * s, 228 * s], 7 * s, fill=255)
    d.rounded_rectangle([96 * s, 212 * s, 144 * s, 240 * s], 5 * s, fill=255)
    # speed lines behind the heel
    for y0, x0 in ((86, 40), (128, 22), (170, 44)):
        d.rounded_rectangle([x0 * s, (y0 - 7) * s, 82 * s, (y0 + 7) * s], 7 * s, fill=255)
    m = m.resize((256, 256), Image.LANCZOS)
    out = Image.new("RGBA", (256, 256), (255, 255, 255, 0))
    out.putalpha(m)
    return out


def gauge_icon(im, how, color, ramp):
    """The symbol alone, filled with a top-to-bottom gradient of the gauge's
    color, with a thin darker edge, a soft glow and a drop shadow."""
    mask = symbol_mask(im, how, ramp)
    box = mask.point(lambda a: 255 if a > 40 else 0).getbbox()
    mask = mask.crop(box)
    k = GLYPH / max(mask.size)
    size = (max(1, round(mask.width * k)), max(1, round(mask.height * k)))
    mask = mask.resize(size, Image.LANCZOS)
    x, y = (SIZE - size[0]) // 2, (SIZE - size[1]) // 2
    full = Image.new("L", (SIZE, SIZE))
    full.paste(mask, (x, y))

    out = Image.new("RGBA", (SIZE, SIZE))
    glow = Image.new("RGBA", (SIZE, SIZE), color + (0,))
    glow.putalpha(full.point(lambda a: round(a * 0.5)).filter(ImageFilter.GaussianBlur(6)))
    out.alpha_composite(glow)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shadow.putalpha(full.point(lambda a: round(a * 0.65)))
    shadow = shadow.transform(shadow.size, Image.AFFINE, (1, 0, -2, 0, 1, -3)).filter(ImageFilter.GaussianBlur(2))
    out.alpha_composite(shadow)

    edge = Image.new("RGBA", (SIZE, SIZE), recolor(color, 0.35) + (0,))
    edge.putalpha(full.filter(ImageFilter.MaxFilter(5)))
    out.alpha_composite(edge)

    top, bottom = recolor(color, 1.0, 0.55), recolor(color, 0.72)
    grad = Image.new("RGBA", (SIZE, SIZE))
    gd = ImageDraw.Draw(grad)
    for yy in range(SIZE):
        f = min(1.0, max(0.0, (yy - y) / max(1, size[1])))
        gd.line([(0, yy), (SIZE, yy)], fill=tuple(round(a + (b - a) * f) for a, b in zip(top, bottom)) + (255,))
    grad.putalpha(full)
    out.alpha_composite(grad)
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    preview = sys.argv[3] if len(sys.argv) > 3 else None
    os.makedirs(dst, exist_ok=True)
    made = []
    for name, kind in ICONS.items():
        art = Image.open(os.path.join(src, name)).convert("RGBA")
        if name == "breathwater.png":
            art = strip_square_background(art)
        badge(art, kind).save(os.path.join(dst, name), optimize=True)
        made.append((name, True))
    badge(draw_invisibility(), "buff").save(os.path.join(dst, "invisibility.png"), optimize=True)
    made.append(("invisibility.png", False))
    for name, (how, color, ramp) in GAUGES.items():
        drawn = how == "boot"
        if drawn:
            art, how = draw_boot(), None
        else:
            art = Image.open(os.path.join(src, name)).convert("RGBA")
        gauge_icon(art, how, color, ramp).save(os.path.join(dst, name), optimize=True)
        made.append((name, not drawn))

    if preview:
        # each cell: the new icon at 64px and at 30px (about its size in
        # Mudlet), with the original under the small one
        cell, cols = 112, 7
        rows = (len(made) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * cell, rows * (cell + 14)), (40, 40, 46, 255))
        d = ImageDraw.Draw(sheet)
        for i, (name, has_old) in enumerate(made):
            x, y = (i % cols) * cell, (i // cols) * (cell + 14)
            new = Image.open(os.path.join(dst, name)).convert("RGBA")
            sheet.alpha_composite(new.resize((64, 64), Image.LANCZOS), (x + 4, y + 4))
            sheet.alpha_composite(new.resize((30, 30), Image.LANCZOS), (x + 72, y + 4))
            if has_old:
                old = Image.open(os.path.join(src, name)).convert("RGBA")
                sheet.alpha_composite(fit(trim(old), 30), (x + 72, y + 38))
            d.text((x + 4, y + 72), name[:-4][:16], fill=(230, 230, 230, 255))
        sheet.save(preview)


if __name__ == "__main__":
    main()

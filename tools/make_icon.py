"""Generate the MedUI toolbar / Extensions menu icon.

The Medievia dragon head (as on the medievia.com favicon, and at the right of
the small banner tools/medievia.png) on a gold-rimmed heater shield.

The banner's dragon is ~64x60 px, red (121,0,0) on black. It is traced by
taking red coverage, upscaling bicubically, softening slightly and
thresholding, which gives smooth curves while keeping the teeth and horns.

Usage (from the repo root, needs Pillow):
    python -I tools/make_icon.py                 # writes src/resources/icons/medui_toolbar.png
    python -I tools/make_icon.py --field navy    # cream (default), black or navy
    python -I tools/make_icon.py --preview DIR   # also write preview sheets of every field to DIR
"""
import argparse, os
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "medievia.png")
OUT = os.path.join(HERE, "..", "src", "resources", "icons", "medui_toolbar.png")
SIZE = 128
S = 1024
BOX = (172, 0, 240, 60)          # dragon head in medievia.png

CRIMSON_TOP = (190, 30, 40)
CRIMSON_BOT = (110, 0, 18)
GOLD_TOP = (246, 214, 128)
GOLD_BOT = (176, 120, 40)
DARK = (24, 4, 6)
FIELDS = {
    "cream": ((248, 238, 214), (222, 202, 160)),
    "black": ((44, 40, 42), (8, 6, 8)),          # the banner's black disc
    "navy": ((36, 66, 88), (14, 28, 38)),        # medievia.com night sky
}


def coverage():
    im = Image.open(SRC).convert("RGB").crop(BOX)
    r = im.split()[0].point(lambda v: min(255, int(v * 255 / 121)))
    # the banner cuts the neck off at its bottom edge; carry the last row on
    # down so the neck runs off under the shield's rim instead of ending flat
    ext = Image.new("L", (r.size[0], r.size[1] + PAD), 0)
    ext.paste(r, (0, 0))
    last = r.crop((0, r.size[1] - 1, r.size[0], r.size[1]))
    for y in range(r.size[1], r.size[1] + PAD):
        ext.paste(last, (0, y))
    return ext


PAD = 30


def trace(cov, k, blur, cut=128, soft=24):
    big = cov.resize((cov.size[0] * k, cov.size[1] * k), Image.BICUBIC)
    big = big.filter(ImageFilter.GaussianBlur(blur))
    lo, hi = cut - soft // 2, cut + soft // 2
    return big.point(lambda v: 0 if v <= lo else 255 if v >= hi else int((v - lo) * 255 / (hi - lo)))


def place(mask, scale, anchor_src, anchor_dst):
    """Resize the traced mask (made at k px per source px) so a source px is
    `scale` canvas px, and put source point anchor_src at canvas anchor_dst."""
    k = mask.size[0] / (BOX[2] - BOX[0])
    m = mask.resize((int(mask.size[0] * scale / k), int(mask.size[1] * scale / k)), Image.LANCZOS)
    c = Image.new("L", (S, S), 0)
    c.paste(m, (int(anchor_dst[0] - (anchor_src[0] - BOX[0]) * scale),
                int(anchor_dst[1] - (anchor_src[1] - BOX[1]) * scale)))
    return c


def bez(p0, p1, p2, p3, n=40):
    return [((1-t)**3*p0[0] + 3*(1-t)**2*t*p1[0] + 3*(1-t)*t*t*p2[0] + t**3*p3[0],
             (1-t)**3*p0[1] + 3*(1-t)**2*t*p1[1] + 3*(1-t)*t*t*p2[1] + t**3*p3[1])
            for t in [i / n for i in range(n + 1)]]


def shield(inset):
    l, r, top, tip, mid, sh = 96 + inset, S - 96 - inset, 72 + inset, S - 48 - inset * 1.35, S / 2, 470
    pts = bez((l, top), (l + 180, top + 18), (r - 180, top + 18), (r, top), 30) + [(r, sh)]
    pts += bez((r, sh), (r, sh + 230), (mid + 150, tip - 90), (mid, tip))[1:]
    pts += bez((mid, tip), (mid - 150, tip - 90), (l, sh + 230), (l, sh))[1:]
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return m


def vgrad(top, bot, y0=100, y1=S - 100):
    g = Image.new("RGBA", (S, S))
    d = ImageDraw.Draw(g)
    for y in range(S):
        t = min(max((y - y0) / (y1 - y0), 0), 1)
        d.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
    return g


def mul(a, b):
    from PIL import ImageChops
    return ImageChops.multiply(a, b)


def icon(dm, field_cols):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh.putalpha(shield(0).filter(ImageFilter.GaussianBlur(16)).point(lambda a: a // 2))
    img.alpha_composite(sh, (0, 12))
    img.paste(Image.new("RGBA", (S, S), DARK + (255,)), (0, 0), shield(0))
    img.paste(vgrad(GOLD_TOP, GOLD_BOT, 40, S - 40), (0, 0), shield(22))
    img.paste(Image.new("RGBA", (S, S), DARK + (255,)), (0, 0), shield(66))
    field = shield(78)
    img.paste(vgrad(*field_cols), (0, 0), field)
    img.paste(vgrad(CRIMSON_TOP, CRIMSON_BOT), (0, 0), mul(dm, field))
    return img


def preview(icons, path):
    sizes = [16, 24, 32, 48, 96]
    bgs = [(45, 45, 48), (240, 240, 240)]
    pad = 16
    cellw = sum(sizes) + pad * (len(sizes) + 1)
    H = (max(sizes) + pad * 2) * len(icons)
    sheet = Image.new("RGB", (cellw * len(bgs), H))
    for bi, bg in enumerate(bgs):
        ImageDraw.Draw(sheet).rectangle((bi * cellw, 0, (bi + 1) * cellw, H), fill=bg)
    for ri, ic in enumerate(icons):
        for bi in range(len(bgs)):
            x = bi * cellw + pad
            for s in sizes:
                small = ic.resize((s, s), Image.LANCZOS)
                sheet.paste(small, (x, ri * (max(sizes) + pad * 2) + pad + (max(sizes) - s) // 2), small)
                x += s + pad
    sheet.save(path)


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="Generate the MedUI toolbar icon")
    ap.add_argument("--field", choices=sorted(FIELDS), default="cream", help="colour inside the shield")
    ap.add_argument("--out", default=OUT, help="icon file to write")
    ap.add_argument("--preview", metavar="DIR", help="also write preview sheets of every field here")
    args = ap.parse_args()

    traced = trace(coverage(), 16, 7)
    # source px -> canvas px; head centre (~x 207, y 31 in medievia.png) to shield centre
    dm = place(traced, 10.0, (207, 31), (S * 0.49, S * 0.49))

    icon(dm, FIELDS[args.field]).resize((SIZE, SIZE), Image.LANCZOS).save(args.out)
    print("wrote", os.path.normpath(args.out))

    if args.preview:
        os.makedirs(args.preview, exist_ok=True)
        icons = {name: icon(dm, cols) for name, cols in FIELDS.items()}
        preview(list(icons.values()), os.path.join(args.preview, "icon_preview.png"))
        big = Image.new("RGBA", (len(icons) * 330, 330), (60, 60, 64, 255))
        for i, im in enumerate(icons.values()):
            big.alpha_composite(im.resize((320, 320), Image.LANCZOS), (i * 330 + 5, 5))
        big.save(os.path.join(args.preview, "icon_large.png"))
        print("previews in", os.path.normpath(args.preview))

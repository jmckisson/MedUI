"""Icons for the Companion Bar, on the buff icons' badge style.

  meter.png   MedDummyMeter: a sword over three rising damage bars
  trade.png   MedTrade: a stack of gold coins
  mmchat.png  MMChat: two speech bubbles

Each companion package ships its own icon and hands its path to
MedUI.CompanionBar.register, so the files are written wherever asked.

usage (from the repo root, needs Pillow):
    python -I tools/make_companion_icons.py OUT_DIR [preview.png]
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_buff_icons import SS, badge  # noqa: E402

N = 256 * SS


def lerp(a, b, f):
    return tuple(round(x + (y - x) * f) for x, y in zip(a, b))


def vgrad(mask, top, bottom, y0, y1):
    """mask filled with a top-to-bottom gradient between rows y0 and y1."""
    g = Image.new("RGBA", (N, N))
    d = ImageDraw.Draw(g)
    for y in range(N):
        f = min(1.0, max(0.0, (y - y0) / max(1, y1 - y0)))
        d.line([(0, y), (N, y)], fill=lerp(top, bottom, f) + (255,))
    g.putalpha(mask)
    return g


def draw_meter():
    s = SS
    out = Image.new("RGBA", (N, N))

    # three rising bars, each with a dark edge so they stand off the sword
    bars = [(30, 176), (98, 124), (166, 56)]
    for x0, top in bars:
        m = Image.new("L", (N, N))
        ImageDraw.Draw(m).rounded_rectangle([x0 * s, top * s, (x0 + 58) * s, 236 * s], 9 * s, fill=255)
        edge = Image.new("L", (N, N))
        ImageDraw.Draw(edge).rounded_rectangle([(x0 - 7) * s, (top - 7) * s, (x0 + 65) * s, 243 * s], 14 * s, fill=255)
        dark = Image.new("RGBA", (N, N), (40, 16, 8, 0))
        dark.putalpha(edge)
        out.alpha_composite(dark)
        out.alpha_composite(vgrad(m, (255, 214, 90), (226, 92, 36), top * s, 236 * s))
        # a highlight down the bar's left side
        hl = Image.new("L", (N, N))
        ImageDraw.Draw(hl).rounded_rectangle([(x0 + 8) * s, (top + 8) * s, (x0 + 20) * s, 226 * s], 6 * s, fill=110)
        shine = Image.new("RGBA", (N, N), (255, 255, 255, 0))
        shine.putalpha(hl)
        out.alpha_composite(shine)

    # the sword in front, in the empty corner above the short bars, point up
    # and to the left: drawn upright around the middle, then turned
    sword = Image.new("RGBA", (N, N))
    sd = ImageDraw.Draw(sword)
    c = 128

    def box(x0, y0, x1, y1):
        return [(c + x0) * s, (c + y0) * s, (c + x1) * s, (c + y1) * s]

    edge = (30, 30, 40, 255)
    sd.polygon([((c + x) * s, (c + y) * s) for x, y in
                [(0, -118), (17, -92), (17, 52), (-17, 52), (-17, -92)]], fill=edge)
    sd.polygon([((c + x) * s, (c + y) * s) for x, y in
                [(0, -110), (11, -90), (11, 48), (-11, 48), (-11, -90)]], fill=(232, 236, 246, 255))
    sd.line([(c * s, (c - 92) * s), (c * s, (c + 46) * s)], fill=(150, 158, 178, 255), width=4 * s)
    sd.rounded_rectangle(box(-50, 44, 50, 66), 10 * s, fill=edge)
    sd.rounded_rectangle(box(-44, 48, 44, 62), 7 * s, fill=(230, 180, 70, 255))
    sd.rounded_rectangle(box(-12, 62, 12, 106), 6 * s, fill=edge)
    sd.rounded_rectangle(box(-7, 62, 7, 102), 4 * s, fill=(130, 78, 40, 255))
    sd.ellipse(box(-17, 98, 17, 126), fill=edge)
    sd.ellipse(box(-12, 102, 12, 122), fill=(230, 180, 70, 255))
    sword = sword.resize((N, N), Image.LANCZOS)
    sword = sword.rotate(45, resample=Image.BICUBIC, center=(c * s, c * s))
    sword = sword.transform(sword.size, Image.AFFINE, (1, 0, 40 * s, 0, 1, 40 * s), resample=Image.BICUBIC)
    out.alpha_composite(sword)
    return out.resize((256, 256), Image.LANCZOS)


def draw_trade():
    s = SS
    out = Image.new("RGBA", (N, N))
    d = ImageDraw.Draw(out)
    rim, face, side, dark = (150, 96, 22), (255, 214, 92), (214, 150, 40), (92, 56, 12)

    def coin_side(cx, cy, rx, ry, h):
        # the coin's edge: an ellipse pulled down h, with milled lines
        d.ellipse([(cx - rx) * s, (cy - ry + h) * s, (cx + rx) * s, (cy + ry + h) * s], fill=dark + (255,))
        d.rectangle([(cx - rx) * s, cy * s, (cx + rx) * s, (cy + h) * s], fill=side + (255,))
        d.ellipse([(cx - rx) * s, (cy - ry + h - 3) * s, (cx + rx) * s, (cy + ry + h - 3) * s], fill=side + (255,))
        for k in range(-rx + 10, rx - 4, 14):
            d.line([((cx + k) * s, (cy + 4) * s), ((cx + k) * s, (cy + h - 2) * s)], fill=rim + (255,), width=3 * s)

    def coin_top(cx, cy, rx, ry, mark=False):
        d.ellipse([(cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s], fill=rim + (255,))
        d.ellipse([(cx - rx + 7) * s, (cy - ry + 5) * s, (cx + rx - 7) * s, (cy + ry - 5) * s], fill=face + (255,))
        if mark:
            d.ellipse([(cx - rx + 24) * s, (cy - ry + 14) * s, (cx + rx - 24) * s, (cy + ry - 14) * s],
                      outline=(214, 150, 40, 255), width=5 * s)

    # a tall stack on the left, a short one on the right
    for cx, base, count in ((96, 222, 5), (178, 222, 3)):
        rx, ry, h = 64, 26, 24
        for i in range(count):
            cy = base - i * h - h
            coin_side(cx, cy, rx, ry, h)
            coin_top(cx, cy, rx, ry, mark=(i == count - 1))
    # a glint on the tall stack's top coin
    gx, gy = 128 * s, 82 * s
    r, k = 22 * s, 0.22
    d.polygon([(gx, gy - r), (gx + r * k, gy - r * k), (gx + r, gy), (gx + r * k, gy + r * k),
               (gx, gy + r), (gx - r * k, gy + r * k), (gx - r, gy), (gx - r * k, gy - r * k)],
              fill=(255, 255, 240, 255))
    return out.resize((256, 256), Image.LANCZOS)


def bubble_mask(x0, y0, x1, y1, tail):
    """A rounded speech bubble with a tail from its bottom edge; tail is
    (base left x, base right x, tip x, tip y)."""
    s = SS
    m = Image.new("L", (N, N))
    d = ImageDraw.Draw(m)
    d.rounded_rectangle([x0 * s, y0 * s, x1 * s, y1 * s], 34 * s, fill=255)
    bl, br, tx, ty = tail
    d.polygon([(bl * s, (y1 - 10) * s), (br * s, (y1 - 10) * s), (tx * s, ty * s)], fill=255)
    return m


def draw_chat():
    """MMChat: two speech bubbles talking to each other, a gold one behind
    and a blue one in front with three dots."""
    s = SS
    out = Image.new("RGBA", (N, N))

    def bubble(mask, top, bottom, y0, y1):
        edge = Image.new("RGBA", (N, N), (10, 16, 30, 0))
        edge.putalpha(mask.filter(ImageFilter.MaxFilter(4 * s + 1)))
        out.alpha_composite(edge)
        out.alpha_composite(vgrad(mask, top, bottom, y0 * s, y1 * s))
        # a soft shine across the top
        shine = Image.new("L", (N, N))
        sd = ImageDraw.Draw(shine)
        bb = mask.getbbox()
        sd.rounded_rectangle([bb[0] + 18 * s, bb[1] + 10 * s, bb[2] - 18 * s, bb[1] + 30 * s], 10 * s, fill=90)
        sh = Image.new("RGBA", (N, N), (255, 255, 255, 0))
        sh.putalpha(ImageChops.multiply(shine, mask))
        out.alpha_composite(sh)

    # the gold bubble, up and to the left, its tail pointing down-left
    back = bubble_mask(8, 20, 160, 124, (34, 70, 18, 160))
    bubble(back, (255, 222, 110), (214, 140, 34), 20, 124)
    # the blue bubble in front, down and to the right, tail down-right
    front = bubble_mask(84, 98, 248, 210, (196, 232, 244, 248))
    bubble(front, (120, 200, 255), (34, 110, 210), 98, 210)
    d = ImageDraw.Draw(out)
    for cx in (130, 166, 202):
        d.ellipse([(cx - 12) * s, 142 * s, (cx + 12) * s, 166 * s], fill=(245, 250, 255, 255))
    return out.resize((256, 256), Image.LANCZOS)


def main():
    dst = sys.argv[1]
    preview = sys.argv[2] if len(sys.argv) > 2 else None
    os.makedirs(dst, exist_ok=True)
    made = []
    for name, art in (("meter.png", draw_meter()), ("trade.png", draw_trade()), ("mmchat.png", draw_chat())):
        path = os.path.join(dst, name)
        badge(art, "buff").save(path, optimize=True)
        made.append(path)
    if preview:
        sheet = Image.new("RGBA", (len(made) * 220, 140), (40, 40, 46, 255))
        for i, path in enumerate(made):
            im = Image.open(path).convert("RGBA")
            sheet.alpha_composite(im, (i * 220 + 4, 6))
            sheet.alpha_composite(im.resize((28, 28), Image.LANCZOS), (i * 220 + 140, 6))
            sheet.alpha_composite(im.resize((40, 40), Image.LANCZOS), (i * 220 + 140, 44))
        sheet.save(preview)


if __name__ == "__main__":
    main()

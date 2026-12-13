"""Cut the 3x2 icon sheet into transparent PNGs:  python tools/cut_icons.py <sheet>"""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage

SRC = sys.argv[1]
OUT = r"D:\roblox\CLEANTHEBOARD\assets\icons"
os.makedirs(OUT, exist_ok=True)
NAMES = [["Coin", "CoinStack", "CoinShine"], ["InkBucket", "InkBucketFull", "InkTank"]]
XS = [(12, 501), (524, 1012), (1034, 1523)]
YS = [(13, 498), (523, 1009)]
INSET = 22
BG = np.array([160, 253, 230])

sheet = np.asarray(Image.open(SRC).convert("RGB")).astype(int)
for r, (y0, y1) in enumerate(YS):
    for c, (x0, x1) in enumerate(XS):
        a = sheet[y0 + INSET:y1 - INSET, x0 + INSET:x1 - INSET]
        R, G, B = a[..., 0], a[..., 1], a[..., 2]
        near_bg = np.abs(a - BG).sum(2) < 90
        shadow = (G - R > 25) & (B - R > 15) & (G > 60)  # darker teal drop shadow
        cand = near_bg | shadow
        lab, _ = ndimage.label(cand)
        edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
        bg = np.isin(lab, list(edge))
        # soften: pixels next to the background that still look teal-ish get partial alpha
        alpha = np.where(bg, 0, 255).astype(np.uint8)
        ring = ndimage.binary_dilation(bg, iterations=1) & ~bg
        d = np.abs(a - BG).sum(2)
        alpha[ring] = np.clip(d[ring] * 255 // 150, 0, 255).astype(np.uint8)
        rgba = np.dstack([a.astype(np.uint8), alpha])
        im = Image.fromarray(rgba)
        im = im.crop(im.getbbox())
        s = max(im.size) + 16
        sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        sq = sq.resize((512, 512), Image.LANCZOS)
        p = os.path.join(OUT, NAMES[r][c] + ".png")
        sq.save(p)
        print(p, sq.size)

# preview on dark + light backgrounds
prev = Image.new("RGBA", (6 * 260, 520), (0, 0, 0, 0))
for i, n in enumerate(sum(NAMES, [])):
    ic = Image.open(os.path.join(OUT, n + ".png")).resize((240, 240))
    for j, bgc in enumerate([(30, 30, 40, 255), (240, 240, 240, 255)]):
        tile = Image.new("RGBA", (260, 260), bgc)
        tile.alpha_composite(ic, (10, 10))
        prev.paste(tile, (i * 260, j * 260))
prev.save(os.path.join(OUT, "_preview.png"))

"""Prancha de contato dos inimigos (Issue #19): 8 direções + frames de cada animação.

Uso: python tools/art/contact_sheet.py docs/screenshots/enemies_contact_v0.3.png
Lê os renders brutos em tools/art/_work/<inimigo>/raw (gerados por build_assets.py).
"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
WORK = Path("tools/art/_work")
DIRS = ["s","se","e","ne","n","nw","w","sw"]
ANIMS = ["idle","move","windup","attack","hurt","death"]
font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 22)
BG = (38, 54, 52, 255)
def load(name, anim, d, i):
    im = Image.open(WORK/name/"raw"/anim/d/f"{i:02d}.png").convert("RGBA")
    return im.resize((im.width//2, im.height//2), Image.LANCZOS)
blocks = []
for name, title in [("slime","Slime Corrompido — perseguidor"),("beetle","Besouro de Silício — tanque"),("drone","Drone Infectado — atirador")]:
    meta = json.loads((WORK/name/"raw"/"meta.json").read_text())
    fw = meta["frame"]; cell = int(fw*0.75)
    cols = 8; label_w = 120
    rows = [("8 direções", [load(name,"idle",d,0) for d in DIRS])]
    for a in ANIMS:
        n = meta["anims"][a]["frames"]
        idx = [round(k*(n-1)/(cols-1)) for k in range(cols)]
        rows.append((a, [load(name,a,"sw",i) for i in idx]))
    W = label_w + cols*cell; H = 44 + len(rows)*cell
    img = Image.new("RGBA", (W, H), BG)
    dr = ImageDraw.Draw(img)
    dr.text((12, 10), title, font=font, fill=(232,244,255,255))
    for r,(lab, ims) in enumerate(rows):
        y = 44 + r*cell
        dr.text((10, y+cell//2-12), lab, font=font, fill=(200,210,230,255))
        for c, im in enumerate(ims):
            x = label_w + c*cell
            im2 = im.crop(((fw-cell)//2, max(0,meta["anchor"][1]-int(cell*0.8)), (fw-cell)//2+cell, max(0,meta["anchor"][1]-int(cell*0.8))+cell))
            img.alpha_composite(im2, (x, y))
    blocks.append(img)
W = max(b.width for b in blocks); H = sum(b.height for b in blocks)
out = Image.new("RGBA", (W, H), BG); y = 0
for b in blocks: out.alpha_composite(b, (0, y)); y += b.height
out.convert("RGB").save(sys.argv[1], optimize=True)
print(out.size)

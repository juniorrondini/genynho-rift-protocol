#!/usr/bin/env python3
"""Retrato + prancha de turnaround do Genynho.
Uso: python tools/art/process_portrait.py <raw_dir>"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
import process_sprites as ps  # noqa: E402

ROOT = ps.ROOT


def main() -> int:
    raw = Path(sys.argv[1])
    out = ROOT / "assets" / "characters" / "genynho"
    out.mkdir(parents=True, exist_ok=True)
    with Image.open(raw / "portrait.png") as im:
        p = ps.outline(im.convert("RGBA"), 4)
    p = ps.downscale(p, 2)
    ps.cleanup.clean_image(p, erode=0, alpha_cutoff=8).save(out / "genynho_portrait.png")
    turns = sorted(raw.glob("turn_*.png"), key=lambda q: int(q.stem.split("_")[1]))
    frames = [ps.downscale(ps.outline(Image.open(t).convert("RGBA"), 3), 2) for t in turns]
    w = sum(f.width for f in frames)
    sheet = Image.new("RGBA", (w, frames[0].height), (0, 0, 0, 0))
    x = 0
    for f in frames:
        sheet.alpha_composite(f, (x, 0))
        x += f.width
    docs = ROOT / "docs" / "art"
    docs.mkdir(parents=True, exist_ok=True)
    bg = Image.new("RGBA", sheet.size, (36, 65, 63, 255))
    bg.alpha_composite(sheet)
    bg.convert("RGB").save(docs / "genynho_turnaround.png")
    print("retrato e turnaround gerados")
    return 0


if __name__ == "__main__":
    sys.exit(main())

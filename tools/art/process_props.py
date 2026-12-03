#!/usr/bin/env python3
"""Objetos renderizados -> sprites 1x com sombra de contato -> atlas + JSON.

Uso: python tools/art/process_props.py <raw_dir> <saida_rel>
Skills: isometric-object-sprites (âncora no centro-base, sombra de contato suave),
transparent-cutout-cleanup, spritesheet-atlas-packing.
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).parent))
import process_sprites as ps  # noqa: E402

ROOT = ps.ROOT
PX_PER_TILE_W = 128.0  # largura do losango


def contact_shadow(size: tuple[int, int], anchor: tuple[int, int], radius_tiles: float, tall: bool) -> Image.Image:
    """Elipse suave no chão, deslocada para baixo-direita (luz superior-esquerda)."""
    w, h = size
    layer = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(layer)
    rx = radius_tiles * PX_PER_TILE_W * (1.6 if tall else 1.0)
    ry = rx * 0.5
    cx = anchor[0] + rx * (0.25 if tall else 0.12)
    cy = anchor[1] + ry * 0.15
    d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=int(255 * (0.42 if tall else 0.5)))
    layer = layer.filter(ImageFilter.GaussianBlur(rx * 0.22))
    sh = Image.new("RGBA", (w, h), (8, 16, 20, 0))
    sh.putalpha(layer)
    return sh


def main() -> int:
    raw = Path(sys.argv[1])
    out_dir = ROOT / sys.argv[2]
    meta = json.loads((raw / "meta.json").read_text(encoding="utf-8"))
    stage = ROOT / "tools" / "art" / "_work" / "props" / "sprites"
    if stage.exists():
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    anchors: dict[str, dict] = {}
    for name, m in meta.items():
        with Image.open(raw / f"{name}.png") as im:
            im = im.convert("RGBA")
        im = ps.outline(im, 3)
        im = ps.downscale(im, 2)
        im = ps.cleanup.clean_image(im, erode=0, alpha_cutoff=8)
        ax, ay = m["anchor"]
        canvas = contact_shadow(im.size, (ax, ay), m["footprint"], tall=name.startswith("tree"))
        canvas.alpha_composite(im)
        bbox = canvas.getbbox()
        l, t, _r, _b = bbox
        canvas.crop(bbox).save(stage / f"{name}.png")
        anchors[name] = {"anchorX": ax - l, "anchorY": ay - t}
    anchors_path = stage.parent / "anchors.json"
    anchors_path.write_text(json.dumps(anchors), encoding="utf-8")
    out_dir.mkdir(parents=True, exist_ok=True)
    png, js = ps.packer.pack_atlas(stage, out_dir, atlas_name="forest_props", padding=2, max_size=4096,
                                   anchors_path=anchors_path)
    atlas = json.loads(js.read_text(encoding="utf-8"))
    for name, m in meta.items():
        atlas["frames"][name]["footprint"] = m["footprint"]
    js.write_text(json.dumps(atlas, indent=1), encoding="utf-8")
    print(f"atlas {png.name} {atlas['meta']['w']}x{atlas['meta']['h']} com {len(meta)} objetos")
    return 0


if __name__ == "__main__":
    sys.exit(main())

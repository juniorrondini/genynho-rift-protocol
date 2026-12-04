#!/usr/bin/env python3
"""Pós-processa frames renderizados -> atlas + JSON + SpriteFrames (.tres) do Godot.

Uso: python tools/art/process_sprites.py <raw_dir> <nome> <saida_res_dir>
  raw_dir      saída de render_*.py (contém meta.json e <anim>/<dir>/<i>.png em 2x)
  nome         ex.: genynho
  saida        ex.: assets/characters/genynho

Etapas (Skills):
 1. contorno tingido (ART_DIRECTION §3) aplicado em 2x;
 2. redução 2x->1x com Lanczos em alpha pré-multiplicado (sem halo escuro);
 3. recorte (trim) preservando a âncora; `transparent-cutout-cleanup` (clean_image);
 4. `spritesheet-atlas-packing` (pack_atlas) com âncoras por frame;
 5. SpriteFrames com AtlasTexture.margin restaurando o frame lógico (âncora fixa).
"""
from __future__ import annotations

import importlib.util
import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SKILLS = ROOT / ".claude" / "skills"
OUTLINE_RGB = (0x14, 0x13, 0x1F)
MARGIN = 1   # px transparentes em volta de cada quadro recortado (2 estourava o atlas do Genynho para 4096²)


def _load(name: str, rel: str):
    spec = importlib.util.spec_from_file_location(name, SKILLS / rel)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cleanup = _load("cleanup_alpha", "transparent-cutout-cleanup/scripts/cleanup_alpha.py")
packer = _load("pack_atlas", "spritesheet-atlas-packing/scripts/pack_atlas.py")


def outline(im: Image.Image, radius_px: int) -> Image.Image:
    a = im.getchannel("A")
    grown = a.filter(ImageFilter.MaxFilter(radius_px * 2 + 1)).filter(ImageFilter.GaussianBlur(0.6))
    base = Image.new("RGBA", im.size, OUTLINE_RGB + (0,))
    base.putalpha(grown)
    base.alpha_composite(im)
    return base


def downscale(im: Image.Image, factor: int) -> Image.Image:
    pm = im.convert("RGBa")
    pm = pm.resize((im.width // factor, im.height // factor), Image.Resampling.LANCZOS)
    return pm.convert("RGBA")


def tint_blacks(im: Image.Image) -> Image.Image:
    """ART_DIRECTION §3: contorno tingido, nunca preto puro. O Lanczos do downscale pode afundar
    pixels escuros em (0,0,0); eles viram a cor do contorno (auditoria #48)."""
    a = np.asarray(im).copy()
    black = (a[..., 3] > 0) & (a[..., :3].max(axis=-1) < 6)
    a[black, :3] = OUTLINE_RGB
    return Image.fromarray(a, "RGBA")


def margin_bbox(im: Image.Image, m: int = MARGIN) -> tuple[int, int, int, int] | None:
    """bbox do conteúdo; ganha `m` px transparentes em volta só quando o recorte justo deixaria
    um canto com alfa ou conteúdo opaco na borda do quadro (#48). Quadros limpos ficam justos,
    para não inflar o atlas."""
    bb = im.getbbox()
    if bb is None:
        return None
    l, t, r, b = bb
    a = np.asarray(im.getchannel("A"))[t:b, l:r]
    border = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
    if max(a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]) == 0 and int((border > 200).sum()) == 0:
        return bb
    return (max(0, l - m), max(0, t - m), min(im.width, r + m), min(im.height, b + m))


def process_frame(path: Path, supersample: int) -> Image.Image:
    with Image.open(path) as im:
        im = im.convert("RGBA")
    im = outline(im, 2 * supersample // 2 + 1)
    im = downscale(im, supersample)
    return tint_blacks(cleanup.clean_image(im, erode=0, alpha_cutoff=8))


def main() -> int:
    raw = Path(sys.argv[1])
    name = sys.argv[2]
    out_dir = ROOT / sys.argv[3]
    supersample = 2
    meta = json.loads((raw / "meta.json").read_text(encoding="utf-8"))
    frame = meta["frame"]
    ax, ay = meta["anchor"]
    stage = ROOT / "tools" / "art" / "_work" / name / "frames"
    if stage.exists():
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    anchors: dict[str, dict[str, int]] = {}
    trims: dict[str, list[int]] = {}
    for anim, info in meta["anims"].items():
        for ddir in sorted((raw / anim).iterdir()):
            for i in range(info["frames"]):
                key = f"{anim}_{ddir.name}_{i:02d}"
                im = process_frame(ddir / f"{i:02d}.png", supersample)
                bbox = margin_bbox(im) or (ax, ay, ax + 1, ay + 1)
                l, t, r, b = bbox
                im.crop(bbox).save(stage / f"{key}.png")
                anchors[key] = {"anchorX": ax - l, "anchorY": ay - t}
                trims[key] = [l, t, frame - (r - l), frame - (b - t)]
        print(f"processado {anim}", flush=True)
    anchors_path = stage.parent / "anchors.json"
    anchors_path.write_text(json.dumps(anchors), encoding="utf-8")
    out_dir.mkdir(parents=True, exist_ok=True)
    png_path, json_path = packer.pack_atlas(stage, out_dir, atlas_name=f"{name}_atlas", padding=2,
                                            max_size=8192, anchors_path=anchors_path)
    atlas = json.loads(json_path.read_text(encoding="utf-8"))
    frames = atlas.get("frames", atlas)
    for k, v in trims.items():
        frames[k]["trim"] = v
    atlas["meta"]["frame"] = frame
    atlas["meta"]["anchor"] = [ax, ay]
    atlas["meta"]["anims"] = meta["anims"]
    json_path.write_text(json.dumps(atlas, indent=1), encoding="utf-8")
    write_sprite_frames(out_dir / f"{name}_frames.tres", png_path, frames, meta)
    print(f"atlas {png_path} ({atlas['meta']['w']}x{atlas['meta']['h']}), {len(frames)} frames")
    return 0


def write_sprite_frames(path: Path, png: Path, frames: dict, meta: dict) -> None:
    res_png = "res://" + png.relative_to(ROOT).as_posix()
    subs, anims = [], []
    idx = 0
    for anim, info in meta["anims"].items():
        dirs = sorted({k.split("_")[-2] for k in frames if k.startswith(anim + "_")})
        for d in dirs:
            entries = []
            for i in range(info["frames"]):
                key = f"{anim}_{d}_{i:02d}"
                f = frames[key]
                l, t, ew, eh = f["trim"]
                idx += 1
                sid = f"at_{idx}"
                subs.append(
                    f'[sub_resource type="AtlasTexture" id="{sid}"]\natlas = ExtResource("1_atlas")\n'
                    f'region = Rect2({f["x"]}, {f["y"]}, {f["w"]}, {f["h"]})\nmargin = Rect2({l}, {t}, {ew}, {eh})\n'
                )
                entries.append(f'{{"duration": 1.0, "texture": SubResource("{sid}")}}')
            anims.append(
                '{\n"frames": [' + ", ".join(entries) + f'],\n"loop": {"true" if info["loop"] else "false"},\n'
                f'"name": &"{anim}_{d}",\n"speed": {float(info["fps"])}\n}}'
            )
    text = (f'[gd_resource type="SpriteFrames" load_steps={len(subs) + 2} format=3]\n\n'
            f'[ext_resource type="Texture2D" path="{res_png}" id="1_atlas"]\n\n'
            + "\n".join(subs) + "\n[resource]\nanimations = [" + ", ".join(anims) + "]\n")
    path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    sys.exit(main())

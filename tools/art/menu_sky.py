"""Fundo animado do menu principal (executa dentro do Blender).

blender -b --factory-startup -P tools/art/menu_sky.py -- <saida_dir> [quadros]

O mesmo céu da cinemática de abertura (nebulosa ciano e violeta, estrelas por Voronoi) visto por
uma câmera que gira devagar enquanto a nebulosa se transforma. São 12 s a 24 fps em 1920×1080.
`tools/art/intro_post.py --menu` funde os 2 s finais com os iniciais (laço sem emenda de 10 s) e
gera assets/cinematics/menu_sky.ogv.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402

import bpy  # noqa: E402

import blender_common as bc  # noqa: E402
import intro_cinematic as ic  # noqa: E402

FRAMES = 288


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = Path(argv[0])
    count = int(argv[1]) if len(argv) > 1 else FRAMES   # prévia: menos quadros
    out.mkdir(parents=True, exist_ok=True)
    scene = bc.reset_scene()
    sky = ic.build_sky(scene)
    scene.render.film_transparent = False
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.image_settings.color_mode = "RGB"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 4
    cam_data = bpy.data.cameras.new("Sky")
    cam_data.lens = 24
    cam = bpy.data.objects.new("Sky", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for f in range(count):
        t = f / ic.FPS
        cam.rotation_euler = (math.radians(84), 0.0, math.radians(-118 + 0.55 * t))
        sky["neb2"].inputs["W"].default_value = 3.7 + t * 0.012
        bc.render_to(scene, str(out / f"{f:04d}.png"))
        print(f"FRAME_DONE {f}", flush=True)


main()

"""Retrato do Genynho (HUD, seleção de personagem) e prancha de turnaround.
blender -b --factory-startup -P tools/art/render_portrait.py -- <saida_dir>"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402
import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

import blender_common as bc  # noqa: E402
import genynho_model as gm  # noqa: E402

out = Path(sys.argv[sys.argv.index("--") + 1])
scene = bc.reset_scene()
bc.setup_lights(scene)
parts = gm.build(scene)
cam_data = bpy.data.cameras.new("PortraitCam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("PortraitCam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
# retrato = busto (cabeça + peito); turnaround = corpo inteiro
BUST = Vector((0, 0, gm.HEAD_CENTER - 0.09 * gm.S))
FULL = Vector((0, 0, gm.TOTAL * 0.5))


def shoot(name: str, yaw_deg: float, elev_deg: float, size_px: int, ortho: float, target: Vector,
          height_px: int = 0) -> None:
    parts["root"].rotation_euler = (0, 0, math.radians(yaw_deg))
    cam.rotation_euler = Euler((math.radians(90 - elev_deg), 0, 0))
    d = cam.rotation_euler.to_matrix() @ Vector((0, 0, -1))
    cam.location = target - d * 20
    cam_data.ortho_scale = ortho
    scene.render.resolution_x = size_px
    scene.render.resolution_y = height_px or size_px
    bc.render_to(scene, str(out / f"{name}.png"))


shoot("portrait", 18, 14, 512, 0.62 * gm.S * 1.62, BUST)
# herói (#37): corpo inteiro em 3/4, grande, para o menu e a seleção de personagem
shoot("hero", 28, 10, 1024, gm.TOTAL * 1.08, FULL + Vector((0, 0, gm.TOTAL * 0.02)), height_px=1400)
for k, yaw in enumerate((0, 45, 90, 135, 180, 225, 270, 315)):
    shoot(f"turn_{k}_{yaw}", yaw, 8, 384, gm.TOTAL * 1.12, FULL)

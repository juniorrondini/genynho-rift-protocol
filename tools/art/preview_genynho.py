"""Preview do modelo: vista frontal (comparação com a referência) + iso S/SE.
blender -b --factory-startup -P tools/art/preview_genynho.py -- <saida_dir>"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bpy  # noqa: E402
from mathutils import Euler  # noqa: E402

import blender_common as bc  # noqa: E402
import genynho_model as gm  # noqa: E402

out = Path(sys.argv[sys.argv.index("--") + 1])
out.mkdir(parents=True, exist_ok=True)
scene = bc.reset_scene()
bc.setup_lights(scene)
parts = gm.build(scene)
cam = bc.setup_camera(scene, 256, 200, supersample=2)
for d in ("s", "se", "e", "n"):
    parts["root"].rotation_euler = (0, 0, math.radians(bc.DIRECTIONS[d]))
    bc.render_to(scene, str(out / f"iso_{d}.png"))
# vista frontal
parts["root"].rotation_euler = (0, 0, 0)
cam.rotation_euler = Euler((math.radians(90), 0, 0))
cam.location = (0, -10, gm.TOTAL * 0.5)
cam.data.ortho_scale = gm.TOTAL * 1.12
scene.render.resolution_x = scene.render.resolution_y = 640
bc.render_to(scene, str(out / "front.png"))

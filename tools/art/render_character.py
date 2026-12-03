"""Renderizador genérico de personagens em 8 direções (executa dentro do Blender).

blender -b --factory-startup -P tools/art/render_character.py -- <modulo> <saida_raw> [anims] [dirs]

O módulo (ex.: slime_model) expõe:
  ANIMS: dict[nome, (frames, loop, fps)]
  FRAME_1X, ANCHOR_Y_1X: int
  setup(scene) -> rig  (rig.root = objeto raiz que gira para a direção)
  pose_frame(rig, anim, i, n) -> None

Skills: isometric-character-sprites (8 direções, âncora fixa), animated-sprite-generation.
"""
import importlib
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402

import blender_common as bc  # noqa: E402


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    mod = importlib.import_module(argv[0])
    out = Path(argv[1])
    only = argv[2].split(",") if len(argv) > 2 and argv[2] else list(mod.ANIMS)
    dirs = argv[3].split(",") if len(argv) > 3 else list(bc.DIRECTIONS)
    scene = bc.reset_scene()
    bc.setup_lights(scene)
    rig = mod.setup(scene)
    bc.setup_camera(scene, mod.FRAME_1X, mod.ANCHOR_Y_1X, supersample=2)
    meta = {"frame": mod.FRAME_1X, "anchor": [mod.FRAME_1X // 2, mod.ANCHOR_Y_1X], "anims": {}}
    for anim in only:
        n, loop, fps = mod.ANIMS[anim]
        meta["anims"][anim] = {"frames": n, "loop": loop, "fps": fps}
        for d in dirs:
            rig.root.rotation_euler = (0.0, 0.0, math.radians(bc.DIRECTIONS[d]))
            for i in range(n):
                mod.pose_frame(rig, anim, i, n)
                bc.render_to(scene, str(out / anim / d / f"{i:02d}.png"))
        print(f"ANIM_DONE {anim}", flush=True)
    (out / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")


main()

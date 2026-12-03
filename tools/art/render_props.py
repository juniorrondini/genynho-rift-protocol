"""Renderiza os objetos ambientais (executa dentro do Blender).
blender -b --factory-startup -P tools/art/render_props.py -- <saida_raw> [nome1,nome2]"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402  (garante execução dentro do Blender)

import blender_common as bc  # noqa: E402
import props_models as pm  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
out = Path(argv[0])
names = argv[1].split(",") if len(argv) > 1 else list(pm.PROPS)
meta = json.loads((out / "meta.json").read_text(encoding="utf-8")) if (out / "meta.json").exists() else {}
for name in names:
    builder, kw, fw, fh, ay, foot = pm.PROPS[name]
    scene = bc.reset_scene()
    pm._MATS.clear()
    pm._LEAF_OBJ = None
    bc.setup_lights(scene)
    builder(**kw)
    bc.setup_camera(scene, fw, ay, supersample=2, frame_h_1x=fh)
    bc.render_to(scene, str(out / f"{name}.png"))
    meta[name] = {"frame": [fw, fh], "anchor": [fw // 2, ay], "footprint": foot}
    print("PROP_DONE", name, flush=True)
meta = {k: meta[k] for k in pm.PROPS if k in meta}  # ordem estável
(out / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

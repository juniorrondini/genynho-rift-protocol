"""Renderiza os objetos ambientais (executa dentro do Blender).
blender -b --factory-startup -P tools/art/render_props.py -- <saida_raw> [nome1,nome2|all] [modulo]
modulo: props_models (floresta, padrão) ou hub_models (Núcleo Genesys, #36)."""
import importlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402  (garante execução dentro do Blender)

import blender_common as bc  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
out = Path(argv[0])
pm = importlib.import_module(argv[2] if len(argv) > 2 else "props_models")
names = argv[1].split(",") if len(argv) > 1 and argv[1] != "all" else list(pm.PROPS)
meta = json.loads((out / "meta.json").read_text(encoding="utf-8")) if (out / "meta.json").exists() else {}
for name in names:
    builder, kw, fw, fh, ay, foot = pm.PROPS[name]
    scene = bc.reset_scene()
    pm._MATS.clear()
    if hasattr(pm, "_LEAF_OBJ"):
        pm._LEAF_OBJ = None
    bc.setup_lights(scene)
    builder(**kw)
    bc.setup_camera(scene, fw, ay, supersample=2, frame_h_1x=fh)
    bc.render_to(scene, str(out / f"{name}.png"))
    meta[name] = {"frame": [fw, fh], "anchor": [fw // 2, ay], "footprint": foot}
    print("PROP_DONE", name, flush=True)
meta = {k: meta[k] for k in pm.PROPS if k in meta}  # ordem estável
(out / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")

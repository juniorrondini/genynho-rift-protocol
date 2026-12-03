"""Renderiza todas as animações do Genynho em 8 direções (executa dentro do Blender).

blender -b --factory-startup -P tools/art/render_genynho.py -- <saida_raw> [anim1,anim2,...]

Skills: isometric-character-sprites (8 direções, âncora fixa nos pés, proporção fixa),
animated-sprite-generation (loops fecham: o frame N flui para o 1; só a parte móvel muda).
Saída: <saida_raw>/<anim>/<dir>/<frame:02d>.png em 2x (384 px), âncora em (192, 300).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bpy  # noqa: E402

import blender_common as bc  # noqa: E402
import genynho_model as gm  # noqa: E402

FRAME_1X = 192
ANCHOR_Y_1X = 150

# nome: (frames, loop, fps)
ANIMS: dict[str, tuple[int, bool, int]] = {
    "idle": (12, True, 10),
    "walk": (10, True, 14),
    "run": (8, True, 16),
    "dash": (6, False, 24),
    "attack": (8, False, 20),
    "cast": (12, False, 16),
    "hurt": (6, False, 18),
    "death": (16, False, 12),
    "victory": (16, True, 12),
}


def _origin_to_center(ob: bpy.types.Object) -> None:
    me = ob.data
    if not me.vertices:
        return
    xs = [v.co.x for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    c = ((min(xs) + max(xs)) / 2, 0.0, (min(zs) + max(zs)) / 2)
    for v in me.vertices:
        v.co.x -= c[0]
        v.co.z -= c[2]
    ob.location = (ob.location.x + c[0], ob.location.y, ob.location.z + c[2])


class Rig:
    def __init__(self, parts: dict):
        self.p = parts
        for k in ("eyeL", "eyeR", "happyL", "happyR"):
            _origin_to_center(parts[k])
        self.btn_em = None
        mat = parts["button"].data.materials[0]
        for n in mat.node_tree.nodes:
            if n.type == "EMISSION" and n.inputs["Strength"].default_value < 1.0:
                self.btn_em = n

    def pose(self, *, z=0.0, lean=0.0, roll=0.0, spin=0.0, sx=1.0, sz=1.0, eyes=1.0,
             happy=False, glow=0.35, drop=0.0) -> None:
        pv = self.p["pivot"]
        pv.location = (0.0, 0.0, max(0.0, gm.HOVER + z - drop))
        pv.rotation_euler = (math.radians(lean), math.radians(roll), math.radians(spin))
        pv.scale = (sx, sx, sz)
        for k in ("eyeL", "eyeR"):
            self.p[k].scale = (1.0, 1.0, max(0.08, eyes))
            self.p[k].hide_render = happy
        for k in ("happyL", "happyR"):
            self.p[k].hide_render = not happy
        if self.btn_em is not None:
            self.btn_em.inputs["Strength"].default_value = glow


def _ease(t: float) -> float:
    return t * t * (3 - 2 * t)


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n  # loops: t em [0,1) -> último frame flui para o primeiro
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    if anim == "idle":
        blink = 0.15 if i in (8,) else 1.0
        rig.pose(z=0.03 * s, sz=1.0 + 0.025 * c, sx=1.0 - 0.012 * c, eyes=blink, glow=0.35 + 0.15 * (s + 1) / 2)
    elif anim == "walk":
        s2 = math.sin(4 * math.pi * t)
        rig.pose(z=0.035 * abs(s2), lean=9.0, roll=4.0 * s, sz=1.0 + 0.03 * s2, sx=1.0 - 0.015 * s2)
    elif anim == "run":
        s2 = math.sin(4 * math.pi * t)
        rig.pose(z=0.06 * abs(s2), lean=17.0 + 3 * s2, roll=6.0 * s, sz=1.0 + 0.05 * s2, sx=1.0 - 0.025 * s2)
    elif anim == "dash":
        u = i / (n - 1)
        k = math.sin(math.pi * min(1.0, u * 1.4))
        rig.pose(z=-0.04 * k, lean=10 + 22 * k, sz=1.0 - 0.18 * k, sx=1.0 + 0.10 * k, eyes=1.0 - 0.6 * k, glow=0.35 + 1.2 * k)
    elif anim == "attack":
        u = i / (n - 1)
        if u < 0.35:  # antecipação: recua e carrega o botão
            k = _ease(u / 0.35)
            rig.pose(lean=-10 * k, sz=1.0 - 0.10 * k, sx=1.0 + 0.06 * k, glow=0.35 + 2.2 * k, eyes=1.0 - 0.4 * k)
        elif u < 0.55:  # disparo: projeta para frente
            k = _ease((u - 0.35) / 0.2)
            rig.pose(lean=-10 + 26 * k, sz=0.9 + 0.2 * k, sx=1.06 - 0.1 * k, glow=2.6, eyes=1.0)
        else:  # recuperação
            k = _ease((u - 0.55) / 0.45)
            rig.pose(lean=16 * (1 - k), sz=1.1 - 0.1 * k, sx=0.96 + 0.04 * k, glow=2.6 * (1 - k) + 0.35 * k)
    elif anim == "cast":
        u = i / (n - 1)
        if u < 0.3:
            k = _ease(u / 0.3)
            rig.pose(sz=1.0 - 0.2 * k, sx=1.0 + 0.1 * k, eyes=1.0 - 0.7 * k, glow=0.35 + 1.5 * k)
        elif u < 0.7:
            k = (u - 0.3) / 0.4
            rig.pose(z=0.22 * math.sin(math.pi * k), spin=360 * _ease(k), sz=0.8 + 0.35 * math.sin(math.pi * k),
                     sx=1.1 - 0.15 * math.sin(math.pi * k), glow=3.5, eyes=1.0)
        else:
            k = _ease((u - 0.7) / 0.3)
            rig.pose(sz=1.0 - 0.12 * math.sin(math.pi * k), sx=1.0 + 0.06 * math.sin(math.pi * k), glow=3.5 * (1 - k) + 0.35 * k)
    elif anim == "hurt":
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        rig.pose(lean=-16 * k, roll=7 * k, sz=1.0 - 0.15 * k, sx=1.0 + 0.08 * k, eyes=1.0 - 0.85 * k, glow=0.1)
    elif anim == "death":
        u = i / (n - 1)
        if u < 0.25:
            k = u / 0.25
            rig.pose(roll=6 * math.sin(k * 6 * math.pi), lean=-8 * k, eyes=0.3, glow=0.6 * (1 - k))
        else:
            k = _ease((u - 0.25) / 0.75)
            bounce = 0.05 * math.sin(math.pi * min(1.0, k * 2.5)) if k < 0.4 else 0.0
            roll = 82 * k
            lift = (gm.W0 / 2) * 0.92 * math.sin(math.radians(roll))  # a borda não atravessa o chão
            rig.pose(z=bounce + lift, roll=-roll, lean=-8, drop=gm.HOVER * k, eyes=0.12, glow=0.0,
                     sz=1.0 - 0.06 * k)
    elif anim == "victory":
        hop = abs(math.sin(2 * math.pi * t))
        rig.pose(z=0.16 * hop, spin=360 * t, sz=1.0 + 0.1 * hop - 0.08 * (1 - hop), sx=1.0 - 0.04 * hop,
                 happy=True, glow=0.8 + 1.2 * hop)
    else:
        raise ValueError(anim)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = Path(argv[0])
    only = argv[1].split(",") if len(argv) > 1 else list(ANIMS)
    dirs = argv[2].split(",") if len(argv) > 2 else list(bc.DIRECTIONS)
    scene = bc.reset_scene()
    bc.setup_lights(scene)
    parts = gm.build(scene)
    bc.setup_camera(scene, FRAME_1X, ANCHOR_Y_1X, supersample=2)
    rig = Rig(parts)
    meta = {"frame": FRAME_1X, "anchor": [FRAME_1X // 2, ANCHOR_Y_1X], "anims": {}}
    for anim in only:
        n, loop, fps = ANIMS[anim]
        meta["anims"][anim] = {"frames": n, "loop": loop, "fps": fps}
        for d in dirs:
            rot = bc.DIRECTIONS[d]
            parts["root"].rotation_euler = (0.0, 0.0, math.radians(rot))
            for i in range(n):
                pose_frame(rig, anim, i, n)
                bc.render_to(scene, str(out / anim / d / f"{i:02d}.png"))
        print(f"ANIM_DONE {anim}", flush=True)
    (out / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")


main()

"""Renderiza todas as animações do Genynho em 8 direções (executa dentro do Blender).

blender -b --factory-startup -P tools/art/render_genynho.py -- <saida_raw> [anim1,anim2,...] [dir1,...]

Skills: isometric-character-sprites (8 direções, âncora fixa nos pés, proporção fixa),
animated-sprite-generation (loops fecham: o frame N flui para o 1; só a parte móvel muda).
Saída: <saida_raw>/<anim>/<dir>/<frame:02d>.png em 2x, âncora em (FRAME/2, ANCHOR_Y).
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

FRAME_1X = 256
ANCHOR_Y_1X = 200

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

REST = gm.ARM_REST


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
        self.head_rest = tuple(parts["head"].location)
        self.btn_em = None
        mat = parts["button"].data.materials[0]
        for n in mat.node_tree.nodes:
            if n.type == "EMISSION" and n.inputs["Strength"].default_value < 1.0:
                self.btn_em = n
        self.jet_em = None
        for n in bpy.data.materials["GenJet"].node_tree.nodes:
            if n.type == "EMISSION":
                self.jet_em = n
        self.jet_base = self.jet_em.inputs["Strength"].default_value if self.jet_em else 0.0

    def pose(self, *, z=0.0, lean=0.0, roll=0.0, spin=0.0, sx=1.0, sz=1.0, eyes=1.0,
             happy=False, glow=0.35, drop=0.0, head_nod=0.0, head_tilt=0.0, head_turn=0.0,
             arm_p=REST, arm_n=REST, jet_spin=0.0, jet=1.0) -> None:
        """Ângulos em graus. arm_* = (balanço, abertura, flexão, flexão lateral)."""
        pv = self.p["pivot"]
        pv.location = (0.0, 0.0, max(0.0, gm.HOVER_N + z - drop))
        pv.rotation_euler = (math.radians(lean), math.radians(roll), math.radians(spin))
        pv.scale = (sx, sx, sz)
        hd = self.p["head"]
        hd.rotation_euler = (math.radians(head_nod), math.radians(head_tilt), math.radians(head_turn))
        gm.set_arm(self.p["shoulderP"], self.p["elbowP"], "P", *arm_p)
        gm.set_arm(self.p["shoulderN"], self.p["elbowN"], "N", *arm_n)
        jt = self.p["jet"]
        jt.rotation_euler = (0.0, 0.0, math.radians(jet_spin))
        jt.scale = (1.0, 1.0, max(0.05, jet))
        for ch in jt.children:
            ch.hide_render = jet < 0.06
        if self.jet_em is not None:
            self.jet_em.inputs["Strength"].default_value = self.jet_base * max(0.0, min(1.5, jet))
        for k in ("eyeL", "eyeR"):
            self.p[k].scale = (1.0, 1.0, max(0.08, eyes))
            self.p[k].hide_render = happy
        for k in ("happyL", "happyR"):
            self.p[k].hide_render = not happy
        if self.btn_em is not None:
            self.btn_em.inputs["Strength"].default_value = glow


def _ease(t: float) -> float:
    return t * t * (3 - 2 * t)


def _lerp(a: tuple, b: tuple, k: float) -> tuple:
    return tuple(x + (y - x) * k for x, y in zip(a, b))


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n  # loops: t em [0,1) -> último frame flui para o primeiro
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    spin_jet = 360.0 * t  # uma volta por ciclo: fecha o loop
    if anim == "idle":
        blink = 0.15 if i == 8 else 1.0
        sway = (4 * s, REST[1] + 3 * c, REST[2] + 6 * (1 - s) / 2, REST[3])
        sway_n = (-4 * s, REST[1] + 3 * c, REST[2] + 6 * (1 + s) / 2, REST[3])
        rig.pose(z=0.022 * s, sz=1.0 + 0.018 * c, sx=1.0 - 0.008 * c, eyes=blink,
                 glow=0.35 + 0.15 * (s + 1) / 2, head_nod=-2.5 * c, head_tilt=1.5 * s,
                 arm_p=sway, arm_n=sway_n, jet_spin=spin_jet, jet=1.0 + 0.08 * s)
    elif anim == "walk":
        s2 = math.sin(4 * math.pi * t)
        rig.pose(z=0.022 * abs(s2), lean=7.0, roll=3.0 * s, sz=1.0 + 0.02 * s2, sx=1.0 - 0.01 * s2,
                 head_nod=-3.0 + 2.0 * s2, head_tilt=-2.0 * s,
                 arm_p=(26 * s, 18, 22 + 10 * max(0.0, s), -4), arm_n=(-26 * s, 18, 22 + 10 * max(0.0, -s), -4),
                 jet_spin=spin_jet * 2, jet=0.9 + 0.1 * abs(s2))
    elif anim == "run":
        s2 = math.sin(4 * math.pi * t)
        rig.pose(z=0.04 * abs(s2), lean=15.0 + 3 * s2, roll=5.0 * s, sz=1.0 + 0.04 * s2, sx=1.0 - 0.02 * s2,
                 head_nod=-6.0 + 3.0 * s2, head_tilt=-3.0 * s,
                 arm_p=(48 * s, 16, 70, 0), arm_n=(-48 * s, 16, 70, 0),
                 jet_spin=spin_jet * 3, jet=1.15 + 0.15 * abs(s2))
    elif anim == "dash":
        u = i / (n - 1)
        k = math.sin(math.pi * min(1.0, u * 1.4))
        back = (-58 * k, 22 + 10 * k, 8, 0)
        rig.pose(z=-0.03 * k, lean=10 + 22 * k, sz=1.0 - 0.14 * k, sx=1.0 + 0.08 * k, eyes=1.0 - 0.6 * k,
                 glow=0.35 + 1.2 * k, head_nod=-10 * k, arm_p=_lerp(REST, back, k), arm_n=_lerp(REST, back, k),
                 jet_spin=200 * u, jet=1.0 + 0.5 * k)
    elif anim == "attack":
        # soco de energia com o braço P: antecipação -> golpe -> recuperação
        u = i / (n - 1)
        wind = (-45, 30, 95, 0)
        strike = (88, 8, 0, 0)
        if u < 0.35:
            k = _ease(u / 0.35)
            arm = _lerp(REST, wind, k)
            rig.pose(lean=-7 * k, spin=-16 * k, sz=1.0 - 0.07 * k, sx=1.0 + 0.04 * k, glow=0.35 + 2.2 * k,
                     eyes=1.0 - 0.4 * k, head_nod=4 * k, arm_p=arm, arm_n=_lerp(REST, (20, 30, 40, 0), k),
                     jet_spin=40 * k)
        elif u < 0.55:
            k = _ease((u - 0.35) / 0.2)
            rig.pose(lean=-7 + 22 * k, spin=-16 + 30 * k, sz=0.93 + 0.12 * k, sx=1.04 - 0.06 * k, glow=2.6,
                     head_nod=4 - 10 * k, arm_p=_lerp(wind, strike, k), arm_n=_lerp((20, 30, 40, 0), (-30, 26, 30, 0), k),
                     jet_spin=40 + 80 * k, jet=1.0 + 0.3 * k)
        else:
            k = _ease((u - 0.55) / 0.45)
            rig.pose(lean=15 * (1 - k), spin=14 * (1 - k), sz=1.05 - 0.05 * k, sx=0.98 + 0.02 * k,
                     glow=2.6 * (1 - k) + 0.35 * k, head_nod=-6 * (1 - k), arm_p=_lerp(strike, REST, k),
                     arm_n=_lerp((-30, 26, 30, 0), REST, k), jet_spin=120 + 60 * k, jet=1.3 - 0.3 * k)
    elif anim == "cast":
        u = i / (n - 1)
        up = (0, 150, 10, 20)
        if u < 0.3:
            k = _ease(u / 0.3)
            rig.pose(sz=1.0 - 0.15 * k, sx=1.0 + 0.08 * k, eyes=1.0 - 0.7 * k, glow=0.35 + 1.5 * k,
                     head_nod=6 * k, arm_p=_lerp(REST, (30, 40, 100, 0), k), arm_n=_lerp(REST, (30, 40, 100, 0), k))
        elif u < 0.7:
            k = (u - 0.3) / 0.4
            lift = math.sin(math.pi * k)
            rig.pose(z=0.16 * lift, spin=360 * _ease(k), sz=0.85 + 0.25 * lift, sx=1.08 - 0.12 * lift, glow=3.5,
                     head_nod=-8 * lift, arm_p=_lerp((30, 40, 100, 0), up, min(1.0, k * 2.5)),
                     arm_n=_lerp((30, 40, 100, 0), up, min(1.0, k * 2.5)), jet_spin=720 * k, jet=1.0 + 0.6 * lift)
        else:
            k = _ease((u - 0.7) / 0.3)
            rig.pose(sz=1.0 - 0.1 * math.sin(math.pi * k), sx=1.0 + 0.05 * math.sin(math.pi * k),
                     glow=3.5 * (1 - k) + 0.35 * k, arm_p=_lerp(up, REST, k), arm_n=_lerp(up, REST, k))
    elif anim == "hurt":
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        flail = (-25, 55, 35, 25)
        rig.pose(lean=-14 * k, roll=6 * k, sz=1.0 - 0.12 * k, sx=1.0 + 0.06 * k, eyes=1.0 - 0.85 * k, glow=0.1,
                 head_nod=12 * k, head_tilt=-8 * k, arm_p=_lerp(REST, flail, k), arm_n=_lerp(REST, flail, k),
                 jet=1.0 - 0.4 * k)
    elif anim == "death":
        # desliga: tremor, jato apaga, pousa no chão, cabeça tomba, braços caem
        u = i / (n - 1)
        if u < 0.25:
            k = u / 0.25
            rig.pose(roll=5 * math.sin(k * 6 * math.pi), lean=-5 * k, eyes=0.3, glow=0.6 * (1 - k),
                     head_tilt=8 * math.sin(k * 6 * math.pi), arm_p=_lerp(REST, (-20, 45, 30, 20), k),
                     arm_n=_lerp(REST, (-20, 45, 30, 20), k), jet=1.0 - 0.5 * k)
        else:
            k = _ease((u - 0.25) / 0.75)
            bounce = 0.04 * math.sin(math.pi * min(1.0, k * 2.5)) if k < 0.4 else 0.0
            limp = (8, 30, 4, -10)
            rig.pose(z=bounce, drop=gm.HOVER_N * k, roll=-14 * k, lean=-6, eyes=0.12, glow=0.0,
                     sz=1.0 - 0.05 * k, head_nod=34 * k, head_tilt=-16 * k,
                     arm_p=_lerp((-20, 45, 30, 20), limp, k), arm_n=_lerp((-20, 45, 30, 20), limp, k),
                     jet=0.5 * (1 - min(1.0, k * 3)))
    elif anim == "victory":
        # pulinhos acenando com o braço P (pose da referência do mascote)
        hop = abs(math.sin(2 * math.pi * t))
        wave = math.sin(4 * math.pi * t)
        rig.pose(z=0.10 * hop, sz=1.0 + 0.07 * hop - 0.05 * (1 - hop), sx=1.0 - 0.03 * hop,
                 happy=True, glow=0.8 + 1.2 * hop, head_tilt=7 * wave, head_nod=-4,
                 arm_p=(14, 128, 8, 55 + 28 * wave), arm_n=(18, 30, 70, 0), jet_spin=spin_jet * 2, jet=1.0 + 0.3 * hop)
    else:
        raise ValueError(anim)


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = Path(argv[0])
    only = argv[1].split(",") if len(argv) > 1 and argv[1] else list(ANIMS)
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


if __name__ == "__main__":   # importável pela cinemática (intro_cinematic.py)
    main()

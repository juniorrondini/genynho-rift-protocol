"""Besouro de Silício — tanque do bioma 1 (executa dentro do Blender).

Carapaça de quitina violeta-escura com placas de silício corrompido (cristais magenta) nas costas,
costura brilhante entre os élitros, chifre frontal e seis patas em marcha de tripé.
Silhueta: larga, baixa e espinhosa — distinta da gota do slime e do drone flutuante em horda.
Paleta de inimigo (ART_DIRECTION §6): magenta/violeta, nunca azul.
"""
from __future__ import annotations

import math

from mathutils import Euler, Vector

import blender_common as bc
import rig_common as rc

FRAME_1X = 256
ANCHOR_Y_1X = 178

ANIMS = {
    "idle": (10, True, 10),
    "move": (8, True, 14),
    "windup": (6, False, 12),
    "attack": (8, False, 16),
    "hurt": (5, False, 16),
    "death": (12, False, 14),
}

CENTER = Vector((0.0, 0.0, 0.27))  # centro do corpo: eixo das rotações do pivô
# (lado, y do quadril, deslocamento y do pé, grupo do tripé)
LEGS = [(-1, -0.27, -0.12, 0), (1, -0.27, -0.12, 1), (-1, -0.06, 0.0, 1), (1, -0.06, 0.0, 0),
        (-1, 0.15, 0.14, 0), (1, 0.15, 0.14, 1)]


class Rig:
    def __init__(self):
        self.root = None
        self.pivot = None
        self.hips: list = []
        self.mandibles: list = []
        self.glow: list = []  # (nó de emissão, intensidade base)


def setup(scene) -> Rig:
    shell = bc.toon_material("BeetleShell", "#3D1B60", "#14071F", "#9A5CE0", spec=1.0, spec_size=0.1, rim=0.55,
                             paint=0.06)
    belly = bc.toon_material("BeetleBelly", "#2A1240", "#0D0416", "#5E3090", spec=0.5, spec_size=0.2, rim=0.4,
                             paint=0.05)
    crystal = bc.toon_material("BeetleCrystal", "#B23CFF", "#4B1478", "#FF8AF0", spec=0.9, spec_size=0.08, rim=0.5,
                               paint=0.03, emission="#E15BFF", emission_strength=0.9)
    seam = bc.emission_material("BeetleSeam", "#E15BFF", 2.2)
    eye = bc.emission_material("BeetleEye", "#FF3B9D", 3.5)

    rig = Rig()
    rig.root = rc.empty("Beetle")
    rig.root.scale = (1.25, 1.25, 1.25)  # o tanque é visivelmente maior que o slime na horda
    rig.pivot = rc.empty("Pivot", rig.root)
    p = rig.pivot
    # corpo: dois élitros com sulco central (costura brilhante), pronoto com crista, cabeça, ventre
    for sx in (-1, 1):
        el = rc.blob(f"Elytron{sx}", shell, p, (sx * 0.15, 0.09, 0.28), (0.19, 0.45, 0.22))
        el.rotation_euler = (0.0, math.radians(sx * 5), math.radians(sx * 3))
    rc.blob("Pronotum", shell, p, (0, -0.3, 0.29), (0.3, 0.19, 0.18))
    rc.blob("Crest", shell, p, (0, -0.33, 0.43), (0.12, 0.1, 0.07), segments=24, rings=12)
    rc.blob("Head", belly, p, (0, -0.47, 0.22), (0.15, 0.12, 0.11), segments=24, rings=12)
    rc.blob("Belly", belly, p, (0, -0.04, 0.17), (0.33, 0.52, 0.11), segments=24, rings=12)
    rc.blob("Seam", seam, p, (0, 0.1, 0.47), (0.02, 0.4, 0.03), segments=12, rings=6)
    # chifre de rinoceronte: base grossa, curva para cima, ponta de cristal
    rc.bar("HornA", shell, p, (0, -0.43, 0.3), (0, -0.62, 0.4), 0.08, 0.055)
    rc.bar("HornB", shell, p, (0, -0.62, 0.4), (0, -0.72, 0.55), 0.055, 0.035)
    rc.bar("HornC", crystal, p, (0, -0.72, 0.55), (0, -0.74, 0.68), 0.035, 0.0)
    for sx in (-1, 1):
        hinge = rc.empty(f"MandHinge{sx}", p, (sx * 0.07, -0.54, 0.16))
        rc.bar(f"Mand{sx}", belly, hinge, (0, 0, 0), (-sx * 0.04, -0.12, -0.02), 0.025, 0.004, vertices=8)
        rig.mandibles.append((hinge, sx))
        rc.blob(f"Eye{sx}", eye, p, (sx * 0.1, -0.52, 0.25), (0.032, 0.03, 0.032), segments=12, rings=6)
    # placas de silício: cristais nas costas
    for k, (base, d, ln) in enumerate([
        ((-0.14, -0.02, 0.44), (-0.55, 0.1, 1.0), 0.27), ((0.14, -0.02, 0.44), (0.55, 0.1, 1.0), 0.27),
        ((0.0, 0.16, 0.48), (0.0, 0.35, 1.0), 0.33), ((-0.12, 0.3, 0.4), (-0.4, 0.7, 1.0), 0.2),
        ((0.12, 0.3, 0.4), (0.4, 0.7, 1.0), 0.2), ((0.0, -0.18, 0.43), (0.0, -0.2, 1.0), 0.15),
    ]):
        rc.crystal(f"Crystal{k}", crystal, p, base, d, ln, 0.055 if ln > 0.2 else 0.04)
    # patas: fêmur sobe até o joelho, tíbia desce até o chão
    for i, (side, hy, fy, _g) in enumerate(LEGS):
        hip = rc.empty(f"Hip{i}", p, (side * 0.24, hy, 0.2))
        knee = Vector((side * 0.16, fy * 0.5, 0.07))
        foot = Vector((side * 0.28, fy, -0.19))
        rc.bar(f"Femur{i}", belly, hip, (0, 0, 0), knee, 0.055, 0.045, vertices=10)
        rc.blob(f"Knee{i}", shell, hip, tuple(knee), (0.048, 0.048, 0.048), segments=12, rings=6)
        rc.bar(f"Tibia{i}", shell, hip, knee, foot, 0.045, 0.02, vertices=10)
        rig.hips.append(hip)
    rig.glow = [(rc.emission_node(crystal), 0.9), (rc.emission_node(seam), 2.2), (rc.emission_node(eye), 3.5)]
    return rig


def _pose(rig: Rig, fwd=0.0, z=0.0, pitch=0.0, roll=0.0, glow=1.0, gait=None, lift_all=0.0, mand=0.0):
    rot = Euler((math.radians(pitch), math.radians(roll), 0.0))
    rig.pivot.rotation_euler = rot
    # gira em torno do centro do corpo (não da origem no chão)
    rig.pivot.location = Vector((0.0, -fwd, z)) + CENTER - rot.to_matrix() @ CENTER
    for i, (side, _hy, _fy, group) in enumerate(LEGS):
        swing, lift = 0.0, 0.0
        if gait is not None:
            ph = 2 * math.pi * gait + (math.pi if group else 0.0)
            swing = 20.0 * math.sin(ph)
            lift = 16.0 * max(0.0, math.cos(ph))
        lift += lift_all
        rig.hips[i].rotation_euler = (0.0, math.radians(-side * lift), math.radians(-side * swing))
    for hinge, sx in rig.mandibles:
        hinge.rotation_euler = (0.0, 0.0, math.radians(sx * mand))
    for node, base in rig.glow:
        node.inputs["Strength"].default_value = base * glow


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n
    s = math.sin(2 * math.pi * t)
    if anim == "idle":  # respira, mandíbulas tremem, cristais pulsam
        _pose(rig, z=0.008 * s, pitch=1.5 * s, glow=1.0 + 0.25 * s, mand=8 + 8 * max(0.0, math.sin(4 * math.pi * t)))
    elif anim == "move":  # tripé alternado, corpo balança
        _pose(rig, z=0.012 * abs(math.sin(2 * math.pi * t)), roll=3 * s, pitch=-2, gait=t, mand=6)
    elif anim == "windup":  # recua, abaixa a cabeça, cava as patas, cristais carregam
        u = i / (n - 1)
        k = 1 - (1 - u) ** 2
        _pose(rig, fwd=-0.1 * k, z=-0.04 * k, pitch=10 * k, glow=1.0 + 2.2 * k, lift_all=-6 * k, mand=22 * k,
              gait=0.25 * k)
    elif anim == "attack":  # investida: arranca com o chifre à frente, brilho no máximo e decai
        u = i / (n - 1)
        if u < 0.45:
            k = u / 0.45
            _pose(rig, fwd=0.42 * k, z=0.03 * math.sin(math.pi * k), pitch=10 - 22 * k, glow=3.2, gait=u * 2,
                  mand=26)
        else:
            k = (u - 0.45) / 0.55
            _pose(rig, fwd=0.42 * (1 - k), pitch=-12 * (1 - k), glow=3.2 - 2.2 * k, gait=0.9 + k * 0.5,
                  mand=26 * (1 - k))
    elif anim == "hurt":  # tranco para trás, frente sobe
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        _pose(rig, fwd=-0.08 * k, pitch=-12 * k, roll=6 * k, glow=1.0 - 0.6 * k, lift_all=10 * k, mand=30 * k)
    elif anim == "death":  # vira de costas com um pulo, patas encolhem, cristais apagam
        u = i / (n - 1)
        flip = 172 * min(1.0, (u / 0.6) ** 1.4)
        hop = 0.14 * math.sin(math.pi * min(1.0, u / 0.6))
        _pose(rig, z=hop + 0.03 * min(1.0, u / 0.6), roll=flip, glow=max(0.0, 1.0 - u * 1.3), lift_all=45 * u,
              mand=35 * u)
    else:
        raise ValueError(anim)

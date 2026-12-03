"""Drone Infectado — atirador do bioma 1 (executa dentro do Blender).

Sonda de vigilância antiga tomada pela corrupção: casco blindado violeta-escuro, um olho-lente
magenta que carrega antes do disparo (o orbe infectado), quatro rotores em dutos, cristais de
corrupção brotando do casco e tentáculos orgânicos pendentes. Flutua: a sombra do jogo marca o
chão e a âncora é o ponto do chão sob ele.
Silhueta: alta, com braços em X e tentáculos — distinta do slime (gota) e do besouro (baixo, largo).
"""
from __future__ import annotations

import math

from mathutils import Euler, Vector

import blender_common as bc
import rig_common as rc

FRAME_1X = 192
ANCHOR_Y_1X = 156
HOVER = 0.58  # altura do centro do casco (tiles)

ANIMS = {
    "idle": (8, True, 12),
    "move": (8, True, 12),
    "windup": (6, False, 12),
    "attack": (6, False, 16),
    "hurt": (5, False, 16),
    "death": (12, False, 14),
}

ARMS = [(-1, -1), (1, -1), (-1, 1), (1, 1)]  # diagonais (x, y)


class Rig:
    def __init__(self):
        self.root = None
        self.pivot = None
        self.eye = None
        self.rotors: list = []
        self.tendrils: list = []  # (junta, fase)
        self.glow: list = []


def setup(scene) -> Rig:
    hull = bc.toon_material("DroneHull", "#3A2C5A", "#140E24", "#8B78C2", spec=1.0, spec_size=0.12, rim=0.5,
                            paint=0.05)
    plate = bc.toon_material("DronePlate", "#5B3F86", "#21153A", "#B08BE8", spec=0.8, spec_size=0.15, rim=0.45,
                             paint=0.05)
    flesh = bc.toon_material("DroneFlesh", "#7A1F8F", "#2C0838", "#E15BFF", spec=0.7, spec_size=0.2, rim=0.5,
                             paint=0.1, emission="#B23CFF", emission_strength=0.25)
    crystal = bc.toon_material("DroneCrystal", "#B23CFF", "#4B1478", "#FF8AF0", spec=0.9, spec_size=0.08, rim=0.5,
                               paint=0.03, emission="#E15BFF", emission_strength=0.9)
    lens = bc.emission_material("DroneLens", "#FF3B9D", 3.0)
    blade_m = bc.toon_material("DroneBlade", "#2A2140", "#0E0A18", "#6A5A90", spec=0.4, rim=0.3, paint=0.03)

    rig = Rig()
    rig.root = rc.empty("Drone")
    rig.root.scale = (1.15, 1.15, 1.15)
    rig.pivot = rc.empty("Pivot", rig.root, (0, 0, HOVER))
    p = rig.pivot
    # casco: esfera achatada + cinta blindada + tampa superior
    rc.blob("Hull", hull, p, (0, 0, 0), (0.2, 0.2, 0.17))
    rc.blob("Band", plate, p, (0, 0, -0.01), (0.215, 0.215, 0.06), segments=32, rings=10)
    rc.blob("Cap", plate, p, (0, 0.02, 0.13), (0.11, 0.11, 0.05), segments=24, rings=10)
    # olho-lente frontal com moldura
    rc.blob("Socket", plate, p, (0, -0.16, 0.0), (0.105, 0.06, 0.105), segments=24, rings=12)
    rig.eye = rc.blob("Lens", lens, p, (0, -0.2, 0.0), (0.07, 0.04, 0.07), segments=20, rings=10)
    pupil_m = bc.emission_material("DronePupil", "#2A0626", 0.6)
    rc.blob("Pupil", pupil_m, rig.eye, (0, -0.85, 0), (0.28, 0.3, 0.7), segments=12, rings=6)  # fenda vertical
    # braços em X com rotores em dutos
    for k, (ax, ay) in enumerate(ARMS):
        d = Vector((ax, ay, 0)).normalized()
        tip = d * 0.36 + Vector((0, 0, 0.05))
        rc.bar(f"Arm{k}", hull, p, d * 0.12, tip, 0.03, 0.022, vertices=8)
        duct = rc.empty(f"Duct{k}", p, tuple(tip))
        rc.blob(f"Ring{k}", plate, duct, (0, 0, 0), (0.1, 0.1, 0.028), segments=24, rings=8)
        rc.blob(f"Hub{k}", hull, duct, (0, 0, 0.02), (0.025, 0.025, 0.025), segments=12, rings=6)
        rotor = rc.empty(f"Rotor{k}", duct, (0, 0, 0.03))
        for b in (0, 1):
            ang = math.pi * b
            rc.blob(f"Blade{k}{b}", blade_m, rotor, (math.cos(ang) * 0.045, math.sin(ang) * 0.045, 0),
                    (0.045, 0.014, 0.004), segments=12, rings=6).rotation_euler = (0, 0, ang)
        rig.rotors.append(rotor)
    # corrupção: cristais brotando do casco
    for k, (base, dvec, ln) in enumerate([
        ((0.06, 0.05, 0.14), (0.4, 0.3, 1.0), 0.2), ((-0.08, 0.08, 0.12), (-0.5, 0.4, 0.9), 0.15),
        ((0.12, 0.1, 0.05), (0.9, 0.5, 0.4), 0.12),
    ]):
        rc.crystal(f"Crystal{k}", crystal, p, base, dvec, ln, 0.04)
    rc.blob("Growth", flesh, p, (0.05, 0.1, 0.08), (0.09, 0.08, 0.07), segments=16, rings=8)
    # tentáculos pendentes: três segmentos afunilados por junta
    for k, (x, y) in enumerate([(-0.07, 0.03), (0.06, 0.06), (0.0, -0.06)]):
        joint = rc.empty(f"Tendril{k}", p, (x, y, -0.14))
        prev = Vector((0, 0, 0))
        r = 0.026
        for seg in range(3):
            nxt = prev + Vector((0.015 * (k - 1), 0.02, -0.09 + 0.012 * seg))
            rc.bar(f"Tendril{k}_{seg}", flesh, joint, prev, nxt, r, r * 0.65, vertices=8)
            prev, r = nxt, r * 0.65
        rig.tendrils.append((joint, k * 2.1))
    rig.glow = [(rc.emission_node(lens), 3.0), (rc.emission_node(crystal), 0.9), (rc.emission_node(flesh), 0.25)]
    return rig


def _pose(rig: Rig, t: float, z=0.0, fwd=0.0, pitch=0.0, roll=0.0, glow=1.0, eye=1.0, spin=1.0, sway=1.0,
          lens_glow: float | None = None):
    rig.pivot.location = (0, -fwd, HOVER + z)
    rig.pivot.rotation_euler = Euler((math.radians(pitch), math.radians(roll), 0.0))
    rig.eye.scale = (0.07 * eye, 0.04 * eye, 0.07 * eye)
    for k, rotor in enumerate(rig.rotors):
        # 67° por frame (não múltiplo de 180): as pás nunca parecem paradas
        rotor.rotation_euler = (0, 0, math.radians((67.0 * t * 8 + 40 * k) * spin))
    for joint, ph in rig.tendrils:
        a = 2 * math.pi * t + ph
        joint.rotation_euler = (math.radians(12 * math.sin(a) * sway - pitch * 0.6), math.radians(8 * math.cos(a) * sway), 0)
    for idx, (node, base) in enumerate(rig.glow):
        g = glow if idx else (glow if lens_glow is None else lens_glow)
        node.inputs["Strength"].default_value = base * g


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n
    s = math.sin(2 * math.pi * t)
    if anim == "idle":  # paira, tentáculos balançam, lente pisca de leve
        _pose(rig, t, z=0.03 * s, roll=2 * s, glow=1.0 + 0.15 * s)
    elif anim == "move":  # inclina para a frente e acelera os rotores
        _pose(rig, t, z=0.02 * s, pitch=14, roll=3 * s, spin=1.6, sway=1.5)
    elif anim == "windup":  # recua e carrega a lente (cresce e brilha)
        u = i / (n - 1)
        k = 1 - (1 - u) ** 2
        _pose(rig, t, z=0.02 * k, fwd=-0.06 * k, pitch=-10 * k, eye=1.0 + 0.45 * k, lens_glow=1.0 + 2.5 * k,
              glow=1.0 + 0.8 * k, sway=1.0 + k)
    elif anim == "attack":  # disparo: clarão e coice para trás
        u = i / (n - 1)
        k = math.exp(-4 * u)
        _pose(rig, t, fwd=-0.12 * math.sin(math.pi * min(1.0, u * 1.6)), pitch=-10 * k - 8 * (1 - k) * math.sin(math.pi * u),
              eye=1.0 + 0.4 * k, lens_glow=0.6 + 3.0 * k, glow=1.0 + 0.6 * k)
    elif anim == "hurt":  # solavanco lateral, lente falha
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        _pose(rig, t, z=-0.04 * k, roll=-22 * k, pitch=-8 * k, lens_glow=1.0 - 0.8 * k, glow=1.0 - 0.4 * k, sway=2.0)
    elif anim == "death":  # pane: lente apaga, rotores param, cai girando e tomba no chão
        u = i / (n - 1)
        fall = min(1.0, u / 0.7)
        _pose(rig, t, z=-(HOVER - 0.2) * fall ** 2, roll=55 * fall + 8 * math.sin(10 * u) * (1 - fall),
              pitch=20 * fall, lens_glow=max(0.0, 1.0 - 1.6 * u) * (0.5 + 0.5 * math.cos(30 * u)),
              glow=max(0.0, 1.0 - u), spin=1.0 - u, sway=1.0 - u)
    else:
        raise ValueError(anim)

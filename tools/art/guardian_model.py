"""Guardião do Núcleo Corrompido — chefe do bioma 1 (executa dentro do Blender; GDD §9).

Antiga máquina protetora tomada pela corrupção: armadura pesada de metal-canhão, placas peitorais
que deixam ver o núcleo instável (esfera magenta com anel), cristais de corrupção cravados nos
ombros e nas costas, punhos-martelo, cabeça baixa com viseira de fenda.
Silhueta: trapézio largo de ombros altos — lê como "chefe" à distância, distinta da horda.
Paleta de inimigo (ART_DIRECTION §6): metal frio violeta-acinzentado + magenta; sem azul de herói.
"""
from __future__ import annotations

import math

import bpy
from mathutils import Euler, Vector

import blender_common as bc
import rig_common as rc

FRAME_1X = 576
ANCHOR_Y_1X = 460

ANIMS = {
    "idle": (12, True, 10),
    "move": (10, True, 10),
    "stomp": (12, False, 14),
    "laser": (10, False, 12),
    "charge": (8, False, 14),
    "summon": (10, False, 12),
    "hurt": (5, False, 16),
    "death": (16, False, 12),
}

SCALE = 1.55
CENTER = Vector((0.0, 0.0, 1.0))   # eixo do tronco (rotações do pivô)


class Rig:
    def __init__(self):
        self.root = None
        self.pivot = None      # quadril para cima (tronco, braços, cabeça)
        self.legs: list = []   # (quadril, joelho, lado)
        self.arms: list = []   # (ombro, cotovelo, lado)
        self.head = None
        self.plates: list = []  # (placa peitoral, lado)
        self.glow: list = []   # (nó de emissão, intensidade base)
        self.core = None


def _torus(name, mat, parent, location, major, minor, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=40, minor_segments=10,
                                     location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.location = location
    ob.rotation_euler = rot
    ob.data.materials.append(mat)
    rc.smooth(ob)
    ob.parent = parent
    return ob


def _box(name, mat, parent, location, scale, rot=(0.0, 0.0, 0.0), bevel=0.35):
    """Bloco de armadura chanfrado (bisel por modificador)."""
    bpy.ops.mesh.primitive_cube_add(size=2.0, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)   # bisel uniforme
    ob.location = location
    ob.rotation_euler = rot
    ob.data.materials.append(mat)
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = bevel * min(scale)
    m.segments = 4
    m.harden_normals = False
    m.limit_method = "NONE"
    m.use_clamp_overlap = True
    ob.parent = parent
    return ob


def setup(scene) -> Rig:
    armor = bc.toon_material("GuardArmor", "#8E87B0", "#4E4870", "#E2DBFA", spec=0.55, spec_size=0.1, rim=0.5,
                             paint=0.06)
    dark = bc.toon_material("GuardDark", "#575070", "#2A2538", "#A39BC0", spec=0.4, spec_size=0.15, rim=0.4,
                            paint=0.06)
    gold = bc.toon_material("GuardTrim", "#9C7A3C", "#3A2A12", "#F2CF7A", spec=1.0, spec_size=0.08, rim=0.4,
                            paint=0.03)
    crystal = bc.toon_material("GuardCrystal", "#B23CFF", "#4B1478", "#FF8AF0", spec=0.9, spec_size=0.08, rim=0.5,
                               paint=0.03, emission="#E15BFF", emission_strength=0.9)
    core = bc.emission_material("GuardCore", "#FF4FD8", 3.0)
    core_hot = bc.emission_material("GuardCoreHot", "#FFE3FA", 4.0)
    eye = bc.emission_material("GuardEye", "#FF3B9D", 4.0)
    crack = bc.emission_material("GuardCrack", "#E15BFF", 2.4)

    rig = Rig()
    rig.root = rc.empty("Guardian")
    rig.root.scale = (SCALE, SCALE, SCALE)
    rig.pivot = rc.empty("Pivot", rig.root)
    p = rig.pivot

    # pernas: coxa grossa, joelheira, canela blindada, pé largo
    for side in (-1, 1):
        hip = rc.empty(f"Hip{side}", rig.root, (side * 0.3, 0.0, 0.78))
        rc.bar(f"Thigh{side}", dark, hip, (0, 0, 0), (side * 0.04, -0.04, -0.36), 0.15, 0.13)
        knee = rc.empty(f"Knee{side}", hip, (side * 0.04, -0.04, -0.38))
        rc.blob(f"KneeCap{side}", armor, knee, (0, -0.08, 0.02), (0.15, 0.13, 0.14), segments=20, rings=10)
        _box(f"Shin{side}", armor, knee, (0, 0.0, -0.2), (0.15, 0.17, 0.2))
        _box(f"Foot{side}", dark, knee, (0, -0.08, -0.36), (0.19, 0.27, 0.06))
        rig.legs.append((hip, knee, side))

    # quadril e tronco
    _box("Pelvis", dark, p, (0, 0.02, 0.82), (0.36, 0.24, 0.13))
    rc.blob("Waist", dark, p, (0, 0.04, 1.0), (0.3, 0.24, 0.2), segments=24, rings=12)
    _box("Chest", armor, p, (0, 0.06, 1.42), (0.5, 0.33, 0.34), bevel=0.45)
    _box("Back", dark, p, (0, 0.26, 1.48), (0.42, 0.14, 0.3))
    # núcleo instável exposto no peito, dentro de um anel dourado
    rig.core = rc.blob("Core", core, p, (0, -0.31, 1.38), (0.15, 0.1, 0.15), segments=24, rings=12)
    rc.blob("CoreHot", core_hot, p, (0, -0.39, 1.39), (0.07, 0.04, 0.07), segments=16, rings=8)
    _torus("CoreRing", gold, p, (0, -0.31, 1.38), 0.19, 0.035, rot=(math.radians(90), 0.0, 0.0))
    # placas peitorais (abrem um pouco para mostrar o núcleo) com rachaduras brilhando
    for side in (-1, 1):
        hinge = rc.empty(f"PlateHinge{side}", p, (side * 0.5, -0.28, 1.42))
        _box(f"Plate{side}", armor, hinge, (-side * 0.22, -0.04, 0.02), (0.2, 0.06, 0.3), bevel=0.5)
        rc.bar(f"Crack{side}", crack, hinge, (-side * 0.12, -0.11, 0.2), (-side * 0.3, -0.11, -0.12), 0.012, 0.006,
               vertices=6)
        rig.plates.append((hinge, side))
    _box("Collar", gold, p, (0, -0.02, 1.74), (0.3, 0.22, 0.05))

    # cabeça baixa entre os ombros, viseira de fenda
    rig.head = rc.empty("Head", p, (0, -0.1, 1.82))
    _box("Helm", armor, rig.head, (0, 0, 0.08), (0.17, 0.16, 0.14), bevel=0.5)
    rc.bar("Visor", eye, rig.head, (-0.11, -0.16, 0.09), (0.11, -0.16, 0.09), 0.025, 0.025, vertices=8)
    rc.crystal("HelmCrystal", crystal, rig.head, (0.05, 0.02, 0.2), (0.3, 0.2, 1.0), 0.22, 0.05)

    # ombros (ombreiras enormes com cristais cravados), braços e punhos-martelo
    for side in (-1, 1):
        sh = rc.empty(f"Shoulder{side}", p, (side * 0.66, 0.06, 1.64))
        rc.blob(f"Pauldron{side}", armor, sh, (side * 0.06, 0, 0.1), (0.3, 0.3, 0.22), segments=24, rings=12)
        rc.blob(f"PauldronTrim{side}", gold, sh, (side * 0.06, 0, -0.04), (0.29, 0.29, 0.045), segments=24, rings=8)
        for k, (d, ln) in enumerate((((side * 0.5, 0.2, 1.0), 0.42), ((side * 0.9, -0.2, 0.6), 0.3),
                                      ((side * 0.2, 0.6, 0.8), 0.32))):
            rc.crystal(f"ShCrystal{side}{k}", crystal, sh, (side * 0.1, 0.02, 0.22), d, ln, 0.07 if k == 0 else 0.05)
        rc.bar(f"UpperArm{side}", dark, sh, (side * 0.04, 0, -0.05), (side * 0.1, -0.02, -0.42), 0.12, 0.11)
        el = rc.empty(f"Elbow{side}", sh, (side * 0.1, -0.02, -0.44))
        rc.blob(f"ElbowJoint{side}", dark, el, (0, 0, 0), (0.12, 0.12, 0.12), segments=16, rings=8)
        _box(f"Forearm{side}", armor, el, (0, -0.02, -0.22), (0.15, 0.15, 0.2))
        _box(f"Fist{side}", armor, el, (0, -0.04, -0.52), (0.22, 0.2, 0.16), bevel=0.4)
        _box(f"Knuckles{side}", gold, el, (0, -0.2, -0.54), (0.2, 0.04, 0.1))
        rig.arms.append((sh, el, side))

    # cristais grandes cravados nas costas (a corrupção que tomou a máquina)
    for k, (base, d, ln, r) in enumerate([
        ((0.0, 0.36, 1.6), (0.0, 0.5, 1.0), 0.62, 0.11), ((-0.24, 0.34, 1.5), (-0.5, 0.6, 0.8), 0.48, 0.09),
        ((0.24, 0.34, 1.5), (0.5, 0.6, 0.8), 0.5, 0.09), ((-0.1, 0.38, 1.25), (-0.2, 1.0, 0.5), 0.32, 0.07),
        ((0.14, 0.38, 1.28), (0.3, 1.0, 0.6), 0.3, 0.06),
    ]):
        rc.crystal(f"BackCrystal{k}", crystal, p, base, d, ln, r)
    rc.crystal("ChestShard", crystal, p, (-0.32, -0.3, 1.6), (-0.4, -0.6, 0.7), 0.24, 0.05)

    rig.glow = [(rc.emission_node(core), 3.0), (rc.emission_node(core_hot), 4.0), (rc.emission_node(eye), 4.0),
                (rc.emission_node(crack), 2.4), (rc.emission_node(crystal), 0.9)]
    return rig


def _pose(rig: Rig, fwd=0.0, z=0.0, pitch=0.0, roll=0.0, yaw=0.0, glow=1.0, core=1.0, legs=(0.0, 0.0),
          knees=(0.0, 0.0), arms=((0.0, 0.0), (0.0, 0.0)), elbows=(0.0, 0.0), plates=0.0, head=0.0):
    """arms: por lado (frente/trás em graus: negativo = para a frente/cima, abertura lateral em graus)."""
    rot = Euler((math.radians(pitch), math.radians(roll), math.radians(yaw)))
    rig.pivot.rotation_euler = rot
    rig.pivot.location = Vector((0.0, -fwd, z)) + CENTER - rot.to_matrix() @ CENTER
    for i, (hip, knee, side) in enumerate(rig.legs):
        hip.location = Vector((side * 0.3, -fwd, 0.78 + z))
        hip.rotation_euler = (math.radians(legs[i]), 0.0, 0.0)
        knee.rotation_euler = (math.radians(knees[i]), 0.0, 0.0)
    for i, (sh, el, side) in enumerate(rig.arms):
        swing, spread = arms[i]
        sh.rotation_euler = (math.radians(swing), math.radians(side * spread), 0.0)
        el.rotation_euler = (math.radians(elbows[i]), 0.0, 0.0)
    for hinge, side in rig.plates:
        hinge.rotation_euler = (0.0, 0.0, math.radians(side * plates))
    rig.head.rotation_euler = (math.radians(head), 0.0, 0.0)
    for k, (node, base) in enumerate(rig.glow):
        node.inputs["Strength"].default_value = base * (core if k < 2 else glow)


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    if anim == "idle":  # respiração pesada, núcleo pulsa, punhos balançam de leve
        _pose(rig, z=0.012 * s, pitch=1.5 * s, core=1.0 + 0.3 * s, glow=1.0 + 0.15 * s,
              arms=((-4 + 3 * s, 8), (-4 + 3 * s, 8)), elbows=(-12, -12), plates=4 + 2 * s, head=3 * s)
    elif anim == "move":  # passada pesada: pernas alternam, braços em oposição, tronco balança
        legs = (-24 * s, 24 * s)
        knees = (18 * max(0.0, c), 18 * max(0.0, -c))
        _pose(rig, z=-0.03 * abs(s) + 0.01, roll=3 * s, pitch=4, legs=legs, knees=knees,
              arms=((16 * s, 10), (-16 * s, 10)), elbows=(-20, -20), core=1.1, plates=4)
    elif anim == "stomp":  # punhos sobem acima da cabeça, desce num golpe no chão, onda de energia
        u = i / (n - 1)
        if u < 0.5:
            k = math.sin(0.5 * math.pi * u / 0.5)
            _pose(rig, z=0.05 * k, pitch=-8 * k, arms=((-160 * k, 14), (-160 * k, 14)), elbows=(-30 * k, -30 * k),
                  core=1.0 + 1.2 * k, glow=1.0 + 0.8 * k, plates=4 + 6 * k, head=-8 * k)
        elif u < 0.7:
            k = (u - 0.5) / 0.2
            _pose(rig, z=0.05 - 0.17 * k, pitch=-8 + 30 * k, arms=((-160 + 110 * k, 14), (-160 + 110 * k, 14)),
                  elbows=(-30, -30), knees=(30 * k, 30 * k), legs=(-14 * k, -14 * k), core=2.6, glow=2.2, plates=10,
                  head=12 * k)
        else:
            k = (u - 0.7) / 0.3
            _pose(rig, z=-0.12 * (1 - k), pitch=22 * (1 - k), arms=((-50 * (1 - k), 14), (-50 * (1 - k), 14)),
                  elbows=(-30 * (1 - k), -30 * (1 - k)), knees=(30 * (1 - k), 30 * (1 - k)),
                  legs=(-14 * (1 - k), -14 * (1 - k)), core=2.6 - 1.6 * k, glow=2.2 - 1.2 * k, plates=10 - 6 * k)
    elif anim == "laser":  # inclina para trás, placas abrem, núcleo dispara (brilho no máximo)
        u = i / (n - 1)
        k = math.sin(math.pi * min(1.0, u / 0.35) * 0.5) if u < 0.35 else 1.0 - 0.6 * max(0.0, (u - 0.8) / 0.2)
        _pose(rig, pitch=-10 * k, z=-0.02 * k, arms=((10 * k, 40 * k), (10 * k, 40 * k)),
              elbows=(-25 * k, -25 * k), plates=4 + 22 * k, core=1.0 + 3.0 * k, glow=1.0 + 0.6 * k, head=-6 * k,
              knees=(10 * k, 10 * k), legs=(-6 * k, 8 * k))
    elif anim == "charge":  # investida: tronco à frente, ombro primeiro, corrida
        u = i / n
        g = math.sin(2 * math.pi * u * 2)
        _pose(rig, fwd=0.05, pitch=20, z=-0.02, legs=(-30 * g, 30 * g), knees=(25 * max(0.0, g), 25 * max(0.0, -g)),
              arms=((30, 25), (30, 25)), elbows=(-40, -40), core=1.8, glow=1.5, plates=6, head=10)
    elif anim == "summon":  # braços abertos para cima, cristais carregam
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        _pose(rig, pitch=-6 * k, z=0.03 * k, arms=((-70 * k, 55 * k), (-70 * k, 55 * k)), elbows=(-20 * k, -20 * k),
              core=1.0 + 1.0 * k, glow=1.0 + 2.2 * k, plates=4 + 8 * k, head=-14 * k)
    elif anim == "hurt":  # tranco: tronco recua, núcleo falha
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        _pose(rig, fwd=-0.05 * k, pitch=-10 * k, roll=4 * k, arms=((12 * k, 18 * k), (12 * k, 18 * k)),
              elbows=(-20, -20), core=1.0 - 0.5 * k, glow=1.0 - 0.4 * k, plates=4 + 10 * k, head=-10 * k)
    elif anim == "death":  # ajoelha, núcleo pisca e apaga, desaba para a frente
        u = i / (n - 1)
        a = min(1.0, u / 0.45)
        b = max(0.0, (u - 0.45) / 0.55)
        flicker = (0.5 + 0.5 * math.sin(u * 40.0)) * (1 - b)
        _pose(rig, z=-0.3 * a - 0.18 * b, fwd=0.12 * b, pitch=10 * a + 55 * b ** 1.5, legs=(-40 * a, -40 * a),
              knees=(85 * a, 85 * a), arms=((-10 * a - 40 * b, 20), (-10 * a - 40 * b, 20)), elbows=(-30, -30),
              core=2.5 * flicker, glow=max(0.0, 1.0 - u * 1.2), plates=4 + 26 * a, head=20 * a)
    else:
        raise ValueError(anim)

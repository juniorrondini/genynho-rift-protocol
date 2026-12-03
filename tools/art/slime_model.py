"""Slime Corrompido — perseguidor do bioma 1 (executa dentro do Blender).

Gelatina violeta-magenta com núcleo escuro, estilhaços de cristal corrompido no topo e
olhos brilhantes. Linguagem visual de inimigo: magenta/violeta, nunca azul (ART_DIRECTION §6).
"""
from __future__ import annotations

import math
import random

import bpy
from mathutils import Vector

import blender_common as bc

FRAME_1X = 192
ANCHOR_Y_1X = 140
R = 0.36  # raio do corpo (unidades = tiles)

ANIMS = {
    "idle": (10, True, 10),
    "move": (8, True, 12),
    "windup": (6, False, 12),
    "attack": (9, False, 16),
    "hurt": (5, False, 16),
    "death": (10, False, 14),
}


class Rig:
    def __init__(self, root, pivot, body, eyes, shards):
        self.root, self.pivot, self.body, self.eyes, self.shards = root, pivot, body, eyes, shards


def _link(ob, parent=None):
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def setup(scene) -> Rig:
    gel = bc.toon_material("SlimeGel", "#8A2FC9", "#3A0F5C", "#E58BFF", spec=0.9, spec_size=0.15, rim=0.55,
                           paint=0.1, emission="#B23CFF", emission_strength=0.18)
    eye_m = bc.emission_material("SlimeEye", "#FFE3FB", 4.0)
    pupil_m = bc.emission_material("SlimePupil", "#FF3B9D", 3.0)
    crystal = bc.toon_material("SlimeCrystal", "#B23CFF", "#4B1478", "#FF8AF0", spec=0.9, spec_size=0.1, rim=0.5,
                               paint=0.04, emission="#E15BFF", emission_strength=1.0)
    root = _link(bpy.data.objects.new("Slime", None))
    pivot = _link(bpy.data.objects.new("Pivot", None), root)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=R, location=(0, 0, 0))
    body = bpy.context.active_object
    # gota: base larga e achatada, topo levemente pontudo
    for v in body.data.vertices:
        z = v.co.z / R
        if z < -0.35:
            v.co.z = -0.35 * R + (v.co.z + 0.35 * R) * 0.25
            v.co.x *= 1.12
            v.co.y *= 1.12
        if z > 0.6:
            v.co.z += (z - 0.6) * 0.18 * R
    body.location = (0, 0, 0.35 * R * 0.92)
    tex = bpy.data.textures.new("SlimeWobble", "CLOUDS")
    tex.noise_scale = 0.35
    disp = body.modifiers.new("Wobble", "DISPLACE")
    disp.texture = tex
    disp.strength = 0.05
    body.data.materials.append(gel)
    for p in body.data.polygons:
        p.use_smooth = True
    body.parent = pivot

    eyes = []
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.062, location=(sx * 0.12, -R * 0.86, R * 0.78))
        e = bpy.context.active_object
        e.scale = (1.0, 0.6, 1.15)
        e.data.materials.append(eye_m)
        e.parent = pivot
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.03, location=(sx * 0.12, -R * 0.9 - 0.035, R * 0.76))
        pu = bpy.context.active_object
        pu.data.materials.append(pupil_m)
        pu.parent = pivot
        e["bz"] = e.scale.z
        pu["bz"] = pu.scale.z
        eyes += [e, pu]

    shards = []
    rng = random.Random(7)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.6
        base = Vector((math.cos(a) * 0.12, math.sin(a) * 0.12 + 0.05, R * 1.05))
        d = Vector((math.cos(a) * 0.5, math.sin(a) * 0.5 + 0.3, 1.0))
        ln = rng.uniform(0.22, 0.36)
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=ln * 0.25, radius2=0, depth=ln, location=(0, 0, 0))
        s = bpy.context.active_object
        s.location = base + d.normalized() * ln * 0.4
        s.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        s.data.materials.append(crystal)
        s.parent = pivot
        shards.append(s)
    return Rig(root, pivot, body, eyes, shards)


def _pose(rig: Rig, z=0.0, sx=1.0, sz=1.0, lean=0.0, eyes=1.0, alpha=1.0, fwd=0.0):
    rig.pivot.location = (0, -fwd, z)
    rig.pivot.rotation_euler = (math.radians(lean), 0, 0)
    rig.pivot.scale = (sx, sx, sz)
    for e in rig.eyes:
        e.scale.z = float(e["bz"]) * max(0.1, eyes)
    for s in rig.shards:
        s.hide_render = alpha < 0.5


def pose_frame(rig: Rig, anim: str, i: int, n: int) -> None:
    t = i / n
    s = math.sin(2 * math.pi * t)
    if anim == "idle":
        _pose(rig, sx=1.0 + 0.05 * s, sz=1.0 - 0.07 * s, eyes=0.2 if i == 6 else 1.0)
    elif anim == "move":  # pulinhos: agacha, estica no ar, achata ao pousar
        ph = (t * 2) % 1.0
        hop = math.sin(math.pi * ph)
        squash = 1.0 - 0.22 * (1 - hop) ** 3
        _pose(rig, z=0.16 * hop, sx=1.0 + 0.12 * (1 - hop) ** 3 - 0.05 * hop, sz=squash + 0.12 * hop, lean=10 * hop)
    elif anim == "windup":  # preparação do bote (telegraph): achata, recua, olhos se estreitam
        u = i / (n - 1)
        k = 1 - (1 - u) ** 2
        tremor = 0.02 * math.sin(math.pi * 3 * u) * k
        _pose(rig, sx=1.0 + 0.2 * k + tremor, sz=1.0 - 0.3 * k, lean=-12 * k, eyes=1.0 - 0.5 * k)
    elif anim == "attack":  # antecipação longa (telegraph) e bote
        u = i / (n - 1)
        if u < 0.5:
            k = u / 0.5
            _pose(rig, sx=1.0 + 0.2 * k, sz=1.0 - 0.3 * k, lean=-12 * k, eyes=1.0 - 0.5 * k)
        elif u < 0.75:
            k = (u - 0.5) / 0.25
            _pose(rig, z=0.12 * math.sin(math.pi * k), sx=0.85, sz=1.25, lean=28 * k, fwd=0.35 * k)
        else:
            k = (u - 0.75) / 0.25
            _pose(rig, sx=1.15 - 0.15 * k, sz=0.8 + 0.2 * k, lean=28 * (1 - k), fwd=0.35 * (1 - k))
    elif anim == "hurt":
        u = i / (n - 1)
        k = math.sin(math.pi * u)
        _pose(rig, sx=1.0 + 0.25 * k, sz=1.0 - 0.3 * k, lean=-15 * k, eyes=1.0 - 0.8 * k)
    elif anim == "death":  # derrete numa poça
        u = i / (n - 1)
        _pose(rig, sx=1.0 + 0.9 * u, sz=max(0.08, 1.0 - 0.92 * u ** 0.8), eyes=max(0.1, 1 - 2 * u), alpha=1 - u)
    else:
        raise ValueError(anim)

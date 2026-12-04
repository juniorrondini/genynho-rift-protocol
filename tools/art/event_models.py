"""Baús e estruturas de evento da run (Issues #27/#30). Executa dentro do Blender.

Skill isometric-object-sprites: um objeto por imagem, mesma câmera/luz/escala do Genynho, âncora no
centro-base. Baús em 4 aparências (comum, raro, épico, selado — o selado cai de elites) × fechado/aberto.
Paleta: ART_DIRECTION (raridades como nas cartas: cinza-azulado, azul, violeta; selo do Rift magenta).
"""
from __future__ import annotations

import math

import bpy
from mathutils import Vector

import blender_common as bc

_MATS: dict[str, bpy.types.Material] = {}

# aparência por raridade: (corpo, sombra, luz) da madeira-metal, (frisos), emissão
LOOKS = {
    "common": (("#6E6A86", "#34304A", "#A29DBD"), ("#9AA4BE", "#4A5068", "#D6DCEB"), "#46E6FF"),
    "rare": (("#3E5C9A", "#1C2A4E", "#7FA6E8"), ("#B8C6E6", "#56627F", "#EEF3FF"), "#5BA8FF"),
    "epic": (("#5B3A8C", "#24163D", "#9A74D6"), ("#E6B86A", "#7A5427", "#FFE6B0"), "#C77DFF"),
    "sealed": (("#2E2640", "#120E1C", "#5E5280"), ("#8A7FA8", "#3A3350", "#C4B8E6"), "#E15BFF"),
}


def mat(name: str, spec: tuple) -> bpy.types.Material:
    key = name + str(spec)
    if key in _MATS and _MATS[key].name in bpy.data.materials:
        return _MATS[key]
    kind = spec[0]
    if kind == "toon":
        _, base, shadow, light, sp, rim = spec
        m = bc.toon_material(name, base, shadow, light, spec=sp, spec_size=0.25, rim=rim, paint=0.1)
    else:
        _, color, strength = spec
        m = bc.emission_material(name, color, strength)
    _MATS[key] = m
    return m


def _box(size, loc, m, bevel=0.02, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(m)
    if bevel > 0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    return ob


def build_chest(look: str, opened: bool) -> None:
    body_c, trim_c, glow = LOOKS[look]
    body = mat(f"Body_{look}", ("toon", *body_c, 0.15, 0.3))
    trim = mat(f"Trim_{look}", ("toon", *trim_c, 0.7, 0.35))
    em = mat(f"Glow_{look}", ("emit", glow, 3.2))
    face = math.radians(90)   # frente para baixo-direita da tela: mostra frente e lateral (vista iso)
    W, D, H = 0.78, 0.5, 0.36
    rot = (0, 0, face)
    nx, ny = math.cos(face - math.pi / 2), math.sin(face - math.pi / 2)   # frente
    _box((W, D, H), (0, 0, H / 2), body, rot=rot)
    for s in (-1, 1):   # cantoneiras
        ux, uy = math.cos(face) * s * (W / 2 - 0.04), math.sin(face) * s * (W / 2 - 0.04)
        _box((0.09, D + 0.03, H + 0.03), (ux, uy, H / 2), trim, rot=rot)
    _box((W + 0.03, D + 0.03, 0.06), (0, 0, 0.04), trim, rot=rot)   # base
    _box((W * 0.86, 0.02, 0.045), (nx * (D / 2 + 0.005), ny * (D / 2 + 0.005), H * 0.55), em, bevel=0, rot=rot)
    # tampa: semicilindro deitado (eixo = largura x), montado centrado (frente em -y) e depois
    # deslocado para a dobradiça (aresta traseira superior, +y) ficar na origem do objeto
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=D / 2, depth=W, location=(0, 0, 0))
    lid = bpy.context.active_object
    for v in lid.data.vertices:   # metade de baixo achatada: vira semicilindro
        if v.co.x < 0:
            v.co.x = 0.0
    lid.rotation_euler = (0, -math.pi / 2, 0)   # eixo z -> x, cúpula para cima
    bpy.ops.object.transform_apply(rotation=True)
    lid.data.materials.append(body)
    for p in lid.data.polygons:
        p.use_smooth = True
    parts = []
    for s in (-1, 1):   # frisos da tampa
        bpy.ops.mesh.primitive_torus_add(major_radius=D / 2 + 0.005, minor_radius=0.025,
                                         location=(s * (W / 2 - 0.06), 0, 0), rotation=(0, math.pi / 2, 0))
        t = bpy.context.active_object
        t.data.materials.append(trim)
        parts.append(t)
    parts.append(_box((0.12, 0.06, 0.14), (0, -D / 2 - 0.02, -0.02), trim))   # fecho
    parts.append(_box((0.05, 0.03, 0.06), (0, -D / 2 - 0.055, -0.02), em, bevel=0))
    if look == "sealed":   # selos do Rift cruzando a tampa
        for k in (-1, 1):
            parts.append(_box((0.05, D + 0.06, 0.03), (k * 0.16, 0, D / 2 - 0.01), em, bevel=0))
    for v in lid.data.vertices:
        v.co.y -= D / 2
    for ob in parts:
        ob.location.y -= D / 2
        ob.parent = lid   # tampa ainda na identidade: sem inversa a corrigir
    # dobradiça na traseira superior do corpo; tampa girada para a câmera (aberta: para trás)
    lid.location = Vector((0, 0, H)) + Vector((-nx, -ny, 0)) * (D / 2)
    lid.rotation_euler = (math.radians(-105) if opened else 0.0, 0, face)
    if opened:
        # interior aceso (o brilho e as faíscas ficam por conta do jogo)
        _box((W - 0.12, D - 0.1, 0.02), (0, 0, H - 0.03), mat(f"Inner_{look}", ("emit", glow, 2.2)), bevel=0, rot=rot)
        for k, (ox, oy, r) in enumerate(((-0.12, 0.02, 0.07), (0.1, -0.05, 0.06), (0.02, 0.08, 0.05))):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r,
                                                  location=(ox * math.cos(face) - oy * math.sin(face),
                                                            ox * math.sin(face) + oy * math.cos(face), H + 0.02 + k * 0.01))
            bpy.context.active_object.data.materials.append(em)


PROPS = {}
for _look in LOOKS:
    for _state in ("closed", "open"):
        PROPS[f"chest_{_look}_{_state}"] = (build_chest, dict(look=_look, opened=_state == "open"), 160, 176, 140, 0.42)

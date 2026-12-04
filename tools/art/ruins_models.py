"""Ruínas Digitais — objetos do 2º bioma (Issue #49). Executa dentro do Blender.

Mesmas chaves do atlas da floresta (`props_models.PROPS`): o gerador de mapas é o mesmo e só o
atlas troca. Cada chave ganha o equivalente das ruínas:
  tree_ancient_*   -> monólito de servidor (parede das bordas)
  tree_corrupted_* -> monólito rachado pela anomalia (veios magenta)
  bush_*           -> emaranhado de cabos
  mushrooms_*      -> nódulos de circuito luminosos
  crystals_*       -> estilhaços de dados (verde-circuito #3DFFB8); _corrupt = anomalia #FF4FA3
  rock_*           -> blocos de concreto e escombros
  ruin_pillar_*    -> coluna-antena com anéis
  stump_*          -> coluna partida

Skill isometric-object-sprites: um objeto por imagem, mesma câmera/luz/escala do Genynho, seed fixa
por variante, âncora no centro-base. Paleta: docs/ART_DIRECTION.md §4.3 (pedra azul-acinzentada
#4B5470, metal #7A8399, circuito #3DFFB8, anomalia #FF4FA3).
"""
from __future__ import annotations

import math
import random

import bpy
from mathutils import Vector

import blender_common as bc

_MATS: dict[str, bpy.types.Material] = {}


def mat(name: str) -> bpy.types.Material:
    if name in _MATS and _MATS[name].name in bpy.data.materials:
        return _MATS[name]
    m = {
        "stone": lambda: bc.toon_material("RStone", "#4B5470", "#242838", "#7C87A6", spec=0.08, rim=0.25, paint=0.2,
                                          top=("#2E3446", "#4E5A72", "#8592AE"), top_threshold=0.75),
        "concrete": lambda: bc.toon_material("RConcrete", "#5D6680", "#2C3142", "#8E99B5", spec=0.05, rim=0.2, paint=0.24),
        "metal": lambda: bc.toon_material("RMetal", "#7A8399", "#363C4F", "#B4BDD3", spec=0.55, spec_size=0.22, rim=0.35,
                                          paint=0.08),
        "metal_dark": lambda: bc.toon_material("RMetalDark", "#3A4055", "#181B27", "#626B86", spec=0.4, spec_size=0.22,
                                               rim=0.3, paint=0.08),
        "cable": lambda: bc.toon_material("RCable", "#2F3446", "#12141C", "#5A6380", spec=0.35, spec_size=0.15, rim=0.35,
                                          paint=0.05),
        "shard": lambda: bc.toon_material("RShard", "#3DFFB8", "#13866A", "#E6FFF5", spec=0.9, spec_size=0.1, rim=0.5,
                                          paint=0.04, emission="#3DFFB8", emission_strength=0.9),
        "anomaly_shard": lambda: bc.toon_material("RAnomaly", "#FF4FA3", "#7A1650", "#FFC2E0", spec=0.9, spec_size=0.1,
                                                  rim=0.5, paint=0.04, emission="#FF4FA3", emission_strength=1.0),
        "circuit": lambda: bc.emission_material("RCircuit", "#3DFFB8", 3.2),
        "circuit_soft": lambda: bc.emission_material("RCircuitSoft", "#3DFFB8", 1.4),
        "anomaly": lambda: bc.emission_material("RAnomalyGlow", "#FF4FA3", 3.0),
    }[name]()
    _MATS[name] = m
    return m


def _add(ob, material: str, bevel: float = 0.0, smooth: bool = False):
    ob.data.materials.append(mat(material))
    if bevel > 0.0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    if smooth:
        for p in ob.data.polygons:
            p.use_smooth = True
    return ob


def _displace(ob, strength: float, scale: float, seed: int):
    tex = bpy.data.textures.new(f"RN{seed}", "CLOUDS")
    tex.noise_scale = scale
    tex.noise_depth = 2
    mod = ob.modifiers.new("Disp", "DISPLACE")
    mod.texture = tex
    mod.strength = strength
    mod.texture_coords = "GLOBAL"
    mod.mid_level = 0.5
    return mod


def box(size, loc, material: str, bevel: float = 0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return _add(ob, material, bevel)


def cyl(r: float, depth: float, loc, material: str, verts: int = 24, bevel: float = 0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    return _add(bpy.context.active_object, material, bevel)


def ring(major: float, minor: float, loc, material: str, rot=(0, 0, 0), seg: int = 48):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=8)
    return _add(bpy.context.active_object, material, smooth=True)


def _rubble(rng: random.Random, seed: int, size: float, loc: Vector, material: str = "concrete"):
    """Bloco quebrado: cubo chanfrado e deslocado (concreto/pedra lascados)."""
    s = (size * rng.uniform(0.9, 1.4), size * rng.uniform(0.8, 1.2), size * rng.uniform(0.5, 0.9))
    ob = box(s, (loc.x, loc.y, loc.z + s[2] / 2), material, bevel=size * 0.12,
             rot=(rng.gauss(0, 0.12), rng.gauss(0, 0.12), rng.uniform(0, math.pi)))
    bpy.ops.object.modifier_add(type="SUBSURF")
    ob.modifiers[-1].levels = 1
    _displace(ob, size * 0.35, size * 0.6, seed)
    return ob


def _circuit_lines(rng: random.Random, face_x: float, z0: float, z1: float, width: float, material: str = "circuit"):
    """Trilhas de circuito em L numa face (+X) de um bloco: segmentos verticais e horizontais."""
    for _ in range(rng.randint(2, 4)):
        y = rng.uniform(-width * 0.4, width * 0.4)
        za = rng.uniform(z0, (z0 + z1) / 2)
        zb = rng.uniform((z0 + z1) / 2, z1)
        box((0.012, 0.022, zb - za), (face_x, y, (za + zb) / 2), material)
        y2 = max(-width * 0.45, min(width * 0.45, y + rng.uniform(-0.18, 0.18)))
        box((0.012, abs(y2 - y) + 0.022, 0.022), (face_x, (y + y2) / 2, zb), material)
        box((0.02, 0.05, 0.05), (face_x, y2, zb), material)   # nó da trilha


# ------------------------------------------------------------------ monólito (parede das bordas)
def build_monolith(seed: int, height: float = 2.6, anomaly: bool = False) -> None:
    rng = random.Random(seed)
    w, d = rng.uniform(0.62, 0.78), rng.uniform(0.5, 0.62)
    # pedestal largo e degrau
    box((w + 0.4, d + 0.4, 0.18), (0, 0, 0.09), "stone", bevel=0.04)
    box((w + 0.18, d + 0.18, 0.16), (0, 0, 0.26), "stone", bevel=0.03)
    # corpo em 2-3 blocos empilhados, levemente desalinhados (ruína)
    z = 0.34
    segs = 3
    for i in range(segs):
        h = (height - 0.6) / segs * rng.uniform(0.85, 1.12)
        ww, dd = w * (1 - 0.06 * i), d * (1 - 0.06 * i)
        b = box((ww, dd, h), (rng.gauss(0, 0.02), rng.gauss(0, 0.02), z + h / 2), "stone", bevel=0.05,
                rot=(0, 0, rng.gauss(0, 0.05)))
        _displace(b, 0.03, 0.2, seed + i)
        # faixa metálica entre blocos
        box((ww + 0.04, dd + 0.04, 0.06), (0, 0, z + h), "metal_dark", bevel=0.015)
        _circuit_lines(rng, ww / 2 + 0.006, z + 0.08, z + h - 0.08, dd, "anomaly" if anomaly and i == 1 else "circuit")
        z += h
    # topo partido: cunha inclinada
    box((w * 0.8, d * 0.9, 0.22), (0.05, 0, z + 0.1), "stone", bevel=0.04, rot=(0.0, 0.25, 0.1))
    # painel/visor frontal (face -Y, voltada para a câmera em parte)
    box((w * 0.5, 0.03, 0.28), (0, -d / 2 - 0.01, 0.34 + (height - 0.6) * 0.45), "metal_dark", bevel=0.01)
    box((w * 0.4, 0.035, 0.05), (0, -d / 2 - 0.015, 0.34 + (height - 0.6) * 0.45 + 0.06),
        "anomaly" if anomaly else "circuit_soft")
    if anomaly:
        # rachadura com veio magenta atravessando o corpo e estilhaço cravado
        for k in range(4):
            zz = 0.5 + k * (height - 0.9) / 4
            box((0.03, d + 0.06, 0.06), (w * 0.15 * (k % 2 * 2 - 1), 0, zz), "anomaly", rot=(0.5 * (k % 2 * 2 - 1), 0, 0))
        _shard(Vector((w * 0.45, -d * 0.3, z - 0.3)), 0.5, Vector((0.5, -0.3, 0.7)), "anomaly_shard")
    # escombros caídos na base
    for k in range(rng.randint(2, 4)):
        a = rng.uniform(0, 2 * math.pi)
        _rubble(rng, seed * 7 + k, rng.uniform(0.1, 0.18), Vector((math.cos(a) * 0.75, math.sin(a) * 0.65, 0)), "stone")


# ------------------------------------------------------------------ cabos
def build_cables(seed: int) -> None:
    rng = random.Random(seed)
    cd = bpy.data.curves.new("Cables", "CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = 0.035
    cd.bevel_resolution = 3
    cd.use_fill_caps = True
    for k in range(rng.randint(5, 7)):
        sp = cd.splines.new("BEZIER")
        n = 4
        sp.bezier_points.add(n - 1)
        a0 = rng.uniform(0, 2 * math.pi)
        r0 = rng.uniform(0.35, 0.6)
        start = Vector((math.cos(a0) * r0, math.sin(a0) * r0 * 0.8, 0.02))
        end = Vector((-start.x * rng.uniform(0.6, 1.1), -start.y * rng.uniform(0.6, 1.1), 0.02))
        for i, bp in enumerate(sp.bezier_points):
            t = i / (n - 1)
            p = start.lerp(end, t)
            p.z = 0.02 + math.sin(t * math.pi) * rng.uniform(0.1, 0.38)
            p.x += rng.gauss(0, 0.08)
            p.y += rng.gauss(0, 0.08)
            bp.co = p
            bp.handle_left_type = bp.handle_right_type = "AUTO"
        sp.radius_interpolation = "BSPLINE"
        for bp in sp.bezier_points:
            bp.radius = rng.uniform(0.7, 1.3)
    ob = bpy.data.objects.new("Cables", cd)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat("cable"))
    # caixa de junção com led e pontas soltas brilhando
    box((0.26, 0.2, 0.16), (rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 0.08), "metal", bevel=0.02,
        rot=(0, 0, rng.uniform(0, math.pi)))
    for _ in range(2):
        a = rng.uniform(0, 2 * math.pi)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.035,
                                             location=(math.cos(a) * 0.5, math.sin(a) * 0.4, 0.04))
        _add(bpy.context.active_object, "circuit", smooth=True)


# ------------------------------------------------------------------ nódulos de circuito
def build_nodes(seed: int) -> None:
    rng = random.Random(seed)
    for k in range(rng.randint(3, 5)):
        a = rng.uniform(0, 2 * math.pi)
        r = 0.0 if k == 0 else rng.uniform(0.22, 0.45)
        loc = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        h = rng.uniform(0.12, 0.34) * (1.4 if k == 0 else 1.0)
        rad = rng.uniform(0.07, 0.11)
        cyl(rad * 1.3, 0.05, (loc.x, loc.y, 0.025), "metal_dark", verts=6, bevel=0.01)
        cyl(rad * 0.45, h, (loc.x, loc.y, h / 2), "metal", verts=6, bevel=0.008)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=rad, location=(loc.x, loc.y, h + rad * 0.6))
        _add(bpy.context.active_object, "shard", smooth=True)
        ring(rad * 1.25, 0.012, (loc.x, loc.y, h + rad * 0.6), "circuit", rot=(math.pi / 2 * 0.0, 0, 0), seg=24)


# ------------------------------------------------------------------ estilhaços de dados
def _shard(base: Vector, length: float, direction: Vector, material: str):
    direction = direction.normalized()
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=length * 0.2, radius2=0.0, depth=length,
                                    location=base + direction * (length * 0.5))
    ob = bpy.context.active_object
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(direction)
    return _add(ob, material, bevel=0.01)


def build_shards(seed: int, anomaly: bool = False) -> None:
    rng = random.Random(seed)
    material = "anomaly_shard" if anomaly else "shard"
    # base: placa de circuito rachada
    box((0.62, 0.5, 0.08), (0, 0, 0.04), "metal_dark", bevel=0.02, rot=(0, 0, rng.uniform(0, 0.6)))
    box((0.5, 0.025, 0.02), (0, 0.1, 0.085), "anomaly" if anomaly else "circuit")
    box((0.025, 0.36, 0.02), (0.12, 0, 0.085), "anomaly" if anomaly else "circuit")
    _shard(Vector((0, 0, 0.06)), rng.uniform(0.8, 1.0), Vector((rng.gauss(0, 0.1), rng.gauss(0, 0.1), 1)), material)
    for _ in range(rng.randint(3, 5)):
        a = rng.uniform(0, 2 * math.pi)
        base = Vector((math.cos(a) * 0.17, math.sin(a) * 0.14, 0.06))
        _shard(base, rng.uniform(0.3, 0.6), Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 1)), material)


# ------------------------------------------------------------------ escombros
def build_rubble(seed: int) -> None:
    rng = random.Random(seed)
    _rubble(rng, seed, rng.uniform(0.34, 0.42), Vector((0, 0, 0)))
    n = rng.randint(2, 3)
    a0 = rng.uniform(0, 2 * math.pi)
    for k in range(n):
        # satélites distribuídos em volta do bloco: a pilha fica centrada na âncora (auditoria #48)
        a = a0 + k * 2 * math.pi / n + rng.uniform(-0.3, 0.3)
        _rubble(rng, seed + k + 1, rng.uniform(0.12, 0.2), Vector((math.cos(a), math.sin(a), 0)) * rng.uniform(0.4, 0.55),
                "stone" if k % 2 else "concrete")
    # vergalhão/haste metálica saindo do bloco maior
    cyl(0.018, 0.5, (0.05, 0.0, 0.42), "metal", verts=8, rot=(0.5, 0.3, 0))


# ------------------------------------------------------------------ coluna-antena
def build_antenna(seed: int) -> None:
    rng = random.Random(seed)
    box((0.8, 0.8, 0.16), (0, 0, 0.08), "stone", bevel=0.04, rot=(0, 0, math.pi / 4))
    z = 0.16
    for i in range(rng.randint(3, 4)):
        h = rng.uniform(0.32, 0.46)
        r = 0.26 - i * 0.03
        b = cyl(r, h, (rng.gauss(0, 0.015), rng.gauss(0, 0.015), z + h / 2), "stone", verts=8, bevel=0.03,
                rot=(rng.gauss(0, 0.03), rng.gauss(0, 0.03), rng.uniform(0, 0.4)))
        _displace(b, 0.03, 0.15, seed + i)
        ring(r + 0.02, 0.02, (0, 0, z + h), "metal_dark", seg=32)
        if i % 2 == 1:
            ring(r + 0.008, 0.016, (0, 0, z + h * 0.5), "circuit", seg=32)
        z += h
    # mastro e antena no topo
    cyl(0.04, 0.6, (0, 0, z + 0.3), "metal", verts=8)
    for k in range(3):
        box((0.36 - k * 0.08, 0.025, 0.025), (0, 0, z + 0.2 + k * 0.15), "metal", rot=(0, 0, k * 0.6))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.05, location=(0, 0, z + 0.62))
    _add(bpy.context.active_object, "circuit", smooth=True)


# ------------------------------------------------------------------ coluna partida
def build_broken_column(seed: int) -> None:
    rng = random.Random(seed)
    box((0.66, 0.66, 0.14), (0, 0, 0.07), "stone", bevel=0.03, rot=(0, 0, math.pi / 4))
    h = rng.uniform(0.42, 0.55)
    b = cyl(0.27, h, (0, 0, 0.14 + h / 2), "stone", verts=8, bevel=0.03)
    _displace(b, 0.05, 0.12, seed)
    ring(0.278, 0.014, (0, 0, 0.14 + h * 0.6), "circuit", seg=32)
    # tambor caído ao lado
    cyl(0.22, 0.4, (0.5, -0.2, 0.2), "stone", verts=8, bevel=0.03, rot=(math.pi / 2, 0, 0.7))
    _rubble(rng, seed + 3, 0.1, Vector((-0.4, 0.25, 0)), "stone")


# nome -> (builder, kwargs, frame_w_1x, frame_h_1x, anchor_y_1x, footprint_radius_tiles)
# Mesmas chaves, molduras e footprints de props_models.PROPS (o gerador e as colisões são os mesmos).
PROPS = {
    "tree_ancient_a": (build_monolith, dict(seed=11, height=2.6), 448, 544, 500, 0.45),
    "tree_ancient_b": (build_monolith, dict(seed=23, height=2.9), 448, 544, 500, 0.45),
    "tree_ancient_c": (build_monolith, dict(seed=37, height=2.3), 448, 544, 500, 0.45),
    "tree_corrupted_a": (build_monolith, dict(seed=52, height=2.5, anomaly=True), 448, 544, 500, 0.45),
    "tree_corrupted_b": (build_monolith, dict(seed=64, height=2.8, anomaly=True), 448, 544, 500, 0.45),
    "bush_a": (build_cables, dict(seed=3), 192, 160, 130, 0.35),
    "bush_b": (build_cables, dict(seed=9), 192, 160, 130, 0.35),
    "mushrooms_a": (build_nodes, dict(seed=5), 160, 160, 130, 0.25),
    "mushrooms_b": (build_nodes, dict(seed=8), 160, 160, 130, 0.25),
    "crystals_a": (build_shards, dict(seed=4), 160, 224, 190, 0.3),
    "crystals_b": (build_shards, dict(seed=12), 160, 224, 190, 0.3),
    "crystals_corrupt": (build_shards, dict(seed=21, anomaly=True), 160, 224, 190, 0.3),
    "rock_a": (build_rubble, dict(seed=31), 192, 160, 125, 0.45),
    "rock_b": (build_rubble, dict(seed=44), 192, 160, 125, 0.45),
    "ruin_pillar_a": (build_antenna, dict(seed=2), 192, 288, 250, 0.45),
    "ruin_pillar_b": (build_antenna, dict(seed=17), 192, 288, 250, 0.45),
    "stump_a": (build_broken_column, dict(seed=13), 224, 208, 150, 0.35),   # coluna + tambor caído: moldura maior (#48)
}

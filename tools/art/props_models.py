"""Objetos ambientais da Floresta Corrompida (executa dentro do Blender).

Skill isometric-object-sprites: um objeto por imagem, mesma escala/luz/câmera do Genynho,
seed fixa por variante, âncora no centro-base do footprint.
Escalas: docs/ART_DIRECTION.md §5.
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
        "bark": lambda: bc.toon_material("Bark", "#57445C", "#241B2B", "#8A7390", spec=0.05, rim=0.3, paint=0.22,
                                         paint_stretch=(1.0, 1.0, 0.12), paint_scale=14.0,
                                         top=("#2B4A45", "#3F6B5E", "#6FA68C"), top_threshold=0.93),
        "leaf": lambda: bc.toon_material("Leaf", "#2C6470", "#10232F", "#8FE0C8", spec=0.0, rim=0.45, paint=0.18, radial_normal=True),
        "leaf_dark": lambda: bc.toon_material("LeafDark", "#24525E", "#0C1C27", "#6FC4B4", spec=0.0, rim=0.4, paint=0.18, radial_normal=True),
        "leaf_corrupt": lambda: bc.toon_material("LeafCorrupt", "#5B3A78", "#1E1030", "#D59BFF", spec=0.0, rim=0.5, paint=0.18,
                                                 radial_normal=True),
        "bush_leaf": lambda: bc.toon_material("BushLeaf", "#356F62", "#132A2A", "#9BE6B8", spec=0.0, rim=0.45, paint=0.18, radial_normal=True),
        "stone": lambda: bc.toon_material("Stone", "#6E7893", "#3A3F52", "#9AA4BE", spec=0.12, spec_size=0.4, rim=0.25, paint=0.14,
                                          top=("#24413F", "#3F7A6E", "#78B89A"), top_threshold=0.6),
        "ruin": lambda: bc.toon_material("Ruin", "#7A8399", "#3E4458", "#A9B2C8", spec=0.1, rim=0.25, paint=0.15,
                                         top=("#24413F", "#3F7A6E", "#78B89A"), top_threshold=0.75),
        "crystal": lambda: bc.toon_material("Crystal", "#46E6FF", "#1C7FA8", "#E8FDFF", spec=0.9, spec_size=0.1, rim=0.5,
                                            paint=0.04, emission="#46E6FF", emission_strength=0.9),
        "corrupt_crystal": lambda: bc.toon_material("CorruptCrystal", "#B23CFF", "#4B1478", "#FF8AF0", spec=0.9, spec_size=0.1,
                                                    rim=0.5, paint=0.04, emission="#E15BFF", emission_strength=1.0),
        "mush_cap": lambda: bc.toon_material("MushCap", "#2A7A6C", "#12363A", "#6FE3A6", spec=0.3, spec_size=0.3, rim=0.4,
                                             paint=0.14, emission="#7CFFB2", emission_strength=0.18),
        "mush_stem": lambda: bc.toon_material("MushStem", "#9FB3AA", "#4A5A58", "#D2E2D8", spec=0.05, rim=0.25, paint=0.14),
        "glow_spot": lambda: bc.emission_material("GlowSpot", "#D6FF7A", 3.0),
        "rune": lambda: bc.emission_material("Rune", "#46E6FF", 3.5),
        "vein": lambda: bc.emission_material("Vein", "#E15BFF", 3.0),
    }[name]()
    _MATS[name] = m
    return m


def _smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True


def _displace(ob, strength: float, scale: float, seed: int):
    tex = bpy.data.textures.new(f"N{seed}", "CLOUDS")
    tex.noise_scale = scale
    tex.noise_depth = 2
    mod = ob.modifiers.new("Disp", "DISPLACE")
    mod.texture = tex
    mod.strength = strength
    mod.texture_coords = "GLOBAL"
    # ruído diferente por variante: desloca o espaço da textura
    ob.location.x += 0.0
    mod.mid_level = 0.5
    return mod



# ------------------------------------------------------------------ folhagem (Geometry Nodes)
_LEAF_OBJ = None


def _leaf_object() -> bpy.types.Object:
    """Folha-modelo: losango levemente dobrado (instanciado milhares de vezes)."""
    global _LEAF_OBJ
    if _LEAF_OBJ is not None and _LEAF_OBJ.name in bpy.data.objects:
        return _LEAF_OBJ
    import bmesh
    bm = bmesh.new()
    v = [bm.verts.new(c) for c in ((0, -0.5, 0), (0.28, 0, 0.06), (0, 0.5, 0), (-0.28, 0, 0.06))]
    bm.faces.new(v)
    me = bpy.data.meshes.new("LeafCard")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("LeafCard", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.hide_render = True
    _LEAF_OBJ = ob
    return ob


def _leafify(blob: bpy.types.Object, density: float, leaf_size: float, seed: int) -> None:
    """Espalha folhas sobre a superfície da bolha; mantém a bolha (encolhida) como miolo."""
    ng = bpy.data.node_groups.new(f"Leaves{seed}", "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N = ng.nodes.new
    L = ng.links.new
    gi, go = N("NodeGroupInput"), N("NodeGroupOutput")
    dist = N("GeometryNodeDistributePointsOnFaces")
    dist.inputs["Density"].default_value = density
    dist.inputs["Seed"].default_value = seed
    L(gi.outputs[0], dist.inputs["Mesh"])
    info = N("GeometryNodeObjectInfo")
    info.inputs["Object"].default_value = _leaf_object()
    rot = N("FunctionNodeRandomValue")
    rot.data_type = "FLOAT_VECTOR"
    rot.inputs["Max"].default_value = (6.283, 6.283, 6.283)
    rot.inputs["Seed"].default_value = seed
    scl = N("FunctionNodeRandomValue")
    scl.data_type = "FLOAT"
    fl = [i for i in scl.inputs if i.type == "VALUE" and i.name in ("Min", "Max")]
    fl[0].default_value = leaf_size * 0.7
    fl[1].default_value = leaf_size * 1.3
    scl_out = next(o for o in scl.outputs if o.type == "VALUE")
    inst = N("GeometryNodeInstanceOnPoints")
    L(dist.outputs["Points"], inst.inputs["Points"])
    L(info.outputs["Geometry"], inst.inputs["Instance"])
    L(next(o for o in rot.outputs if o.type == "VECTOR"), inst.inputs["Rotation"])
    L(scl_out, inst.inputs["Scale"])
    real = N("GeometryNodeRealizeInstances")
    L(inst.outputs[0], real.inputs[0])
    setm = N("GeometryNodeSetMaterial")
    setm.inputs["Material"].default_value = blob.data.materials[0]
    L(real.outputs[0], setm.inputs["Geometry"])
    shrink = N("GeometryNodeTransform")
    shrink.inputs["Scale"].default_value = (0.9, 0.9, 0.9)
    L(gi.outputs[0], shrink.inputs[0])
    join = N("GeometryNodeJoinGeometry")
    L(setm.outputs[0], join.inputs[0])
    L(shrink.outputs[0], join.inputs[0])
    L(join.outputs[0], go.inputs[0])
    mod = blob.modifiers.new("Leaves", "NODES")
    mod.node_group = ng


# ------------------------------------------------------------------ árvore antiga
def _branch_spline(curve, pts: list[Vector], r0: float, r1: float):
    sp = curve.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, p.z, 1.0)
        sp.points[i].radius = r0 + (r1 - r0) * (i / (len(pts) - 1))
    sp.use_endpoint_u = True
    sp.order_u = 3


def _grow(rng, start: Vector, direction: Vector, length: float, steps: int, wobble: float) -> list[Vector]:
    pts = [start.copy()]
    d = direction.normalized()
    for _ in range(steps):
        d = (d + Vector((rng.gauss(0, wobble), rng.gauss(0, wobble), rng.gauss(0, wobble * 0.4)))).normalized()
        pts.append(pts[-1] + d * (length / steps))
    return pts


def build_tree(seed: int, height: float = 2.6, corrupted: bool = False) -> None:
    rng = random.Random(seed)
    cd = bpy.data.curves.new("Tree", "CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = 1.0
    cd.bevel_resolution = 4
    cd.resolution_u = 6
    cd.use_fill_caps = True
    # tronco retorcido
    trunk = _grow(rng, Vector((0, 0, -0.05)), Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 1)), height, 7, 0.18)
    _branch_spline(cd, trunk, 0.42, 0.13)
    tips = []
    # galhos principais saindo do terço superior
    for k in range(rng.randint(3, 5)):
        i = rng.randint(len(trunk) - 3, len(trunk) - 2)
        ang = 2 * math.pi * k / 4 + rng.uniform(-0.5, 0.5)
        d = Vector((math.cos(ang), math.sin(ang), rng.uniform(0.35, 0.8)))
        br = _grow(rng, trunk[i], d, rng.uniform(0.7, 1.05), 4, 0.2)
        _branch_spline(cd, br, 0.15, 0.04)
        tips.append(br[-1])
        tips.append(br[-2])
    tips.append(trunk[-1])
    # raízes que abraçam o chão
    for k in range(rng.randint(4, 6)):
        ang = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(ang), math.sin(ang), -0.25))
        rt = _grow(rng, Vector((0, 0, 0.5)), d, rng.uniform(0.75, 1.05), 6, 0.32)
        for p in rt:
            p.z = max(0.0, p.z)
        _branch_spline(cd, rt, 0.2, 0.04)
    tree = bpy.data.objects.new("Tree", cd)
    bpy.context.scene.collection.objects.link(tree)
    tree.data.materials.append(mat("bark"))
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = tree
    tree.select_set(True)
    bpy.ops.object.convert(target="MESH")
    tree = bpy.context.active_object
    _displace(tree, 0.11, 0.22, seed)  # tronco nodoso
    _smooth(tree)
    # copa: tufos de folhagem deslocados por ruído
    for j, t in enumerate(tips):
        for _ in range(2):
            r = rng.uniform(0.34, 0.5) * (1.15 if j == len(tips) - 1 else 1.0)
            loc = t + Vector((rng.gauss(0, 0.18), rng.gauss(0, 0.18), rng.uniform(0.1, 0.3)))
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=r, location=loc)
            leaf = bpy.context.active_object
            leaf.scale = (1.0, 1.0, 0.72)
            leaf.data.materials.append(mat("leaf_corrupt" if corrupted and rng.random() > 0.3 else
                                           ("leaf" if rng.random() > 0.35 else "leaf_dark")))
            _displace(leaf, 0.22 * r / 0.5, 0.35, seed + j)
            _smooth(leaf)
            _leafify(leaf, 260.0, 0.17, seed * 7 + j)
    if corrupted:
        for _ in range(rng.randint(3, 5)):
            i = rng.randint(1, 4)
            base = trunk[i] + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0))
            _shard(base, rng.uniform(0.25, 0.5), Vector((rng.gauss(0, 0.6), rng.gauss(0, 0.6), 0.7)), "corrupt_crystal")
        # veia brilhante subindo o tronco
        vd = bpy.data.curves.new("Vein", "CURVE")
        vd.dimensions = "3D"
        vd.bevel_depth = 0.022
        sp = vd.splines.new("NURBS")
        n = len(trunk) - 2
        sp.points.add(n - 1)
        for i in range(n):
            p = trunk[i]
            a = i * 0.9
            sp.points[i].co = (p.x + math.cos(a) * 0.2, p.y + math.sin(a) * 0.2, p.z, 1)
        sp.use_endpoint_u = True
        vo = bpy.data.objects.new("Vein", vd)
        bpy.context.scene.collection.objects.link(vo)
        vo.data.materials.append(mat("vein"))


# ------------------------------------------------------------------ cristais
def _shard(base: Vector, length: float, direction: Vector, material: str) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=length * 0.22, radius2=length * 0.16, depth=length, location=(0, 0, 0))
    body = bpy.context.active_object
    # ponta piramidal: segundo cone curto
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=length * 0.16, radius2=0.0, depth=length * 0.35,
                                    location=(0, 0, length * 0.675))
    tip = bpy.context.active_object
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    tip.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.location = base + direction.normalized() * (length * 0.5)
    body.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
    body.data.materials.append(mat(material))
    bev = body.modifiers.new("Bevel", "BEVEL")
    bev.width = 0.012
    bev.segments = 2
    return body


def build_crystals(seed: int, corrupted: bool = False) -> None:
    rng = random.Random(seed)
    m = "corrupt_crystal" if corrupted else "crystal"
    _shard(Vector((0, 0, -0.05)), rng.uniform(0.7, 0.95), Vector((rng.gauss(0, 0.1), rng.gauss(0, 0.1), 1)), m)
    for _ in range(rng.randint(4, 6)):
        ang = rng.uniform(0, 2 * math.pi)
        off = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0.08, 0.22)
        _shard(off + Vector((0, 0, -0.05)), rng.uniform(0.25, 0.55), off + Vector((0, 0, rng.uniform(0.25, 0.5))), m)
    _rock(seed + 1, 0.28, Vector((0, 0, 0)), flat=0.45)


# ------------------------------------------------------------------ rochas
def _rock(seed: int, size: float, loc: Vector, flat: float = 0.6) -> bpy.types.Object:
    rng = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=size, location=loc)
    rock = bpy.context.active_object
    rock.scale = (rng.uniform(0.9, 1.3), rng.uniform(0.8, 1.1), flat)
    rock.rotation_euler.z = rng.uniform(0, math.pi)
    rock.data.materials.append(mat("stone"))
    _displace(rock, size * 0.45, 0.45 * size, seed)
    rock.location.z = loc.z + size * flat * 0.35
    _smooth(rock)
    return rock


def build_rocks(seed: int) -> None:
    rng = random.Random(seed)
    _rock(seed, rng.uniform(0.38, 0.5), Vector((0, 0, 0)), flat=0.7)
    for _ in range(rng.randint(1, 3)):
        ang = rng.uniform(0, 2 * math.pi)
        _rock(seed + rng.randint(1, 99), rng.uniform(0.12, 0.22),
              Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0.4, 0.55), flat=0.6)


# ------------------------------------------------------------------ fungos luminosos
def build_mushrooms(seed: int) -> None:
    rng = random.Random(seed)
    for k in range(rng.randint(3, 5)):
        ang = rng.uniform(0, 2 * math.pi)
        off = Vector((math.cos(ang), math.sin(ang), 0)) * (0 if k == 0 else rng.uniform(0.12, 0.3))
        h = rng.uniform(0.4, 0.7) * (1.35 if k == 0 else 1.0)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=h * 0.12, depth=h, location=off + Vector((0, 0, h / 2)))
        stem = bpy.context.active_object
        stem.rotation_euler = (rng.gauss(0, 0.12), rng.gauss(0, 0.12), 0)
        stem.data.materials.append(mat("mush_stem"))
        _smooth(stem)
        cap_r = h * rng.uniform(0.38, 0.5)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=cap_r, location=off + Vector((0, 0, h)))
        cap = bpy.context.active_object
        cap.scale = (1, 1, 0.55)
        cap.data.materials.append(mat("mush_cap"))
        _smooth(cap)
        for _s in range(5):
            a = rng.uniform(0, 2 * math.pi)
            rr = cap_r * rng.uniform(0.3, 0.75)
            z = h + cap_r * 0.55 * math.sqrt(max(0.0, 1 - (rr / cap_r) ** 2))
            bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=cap_r * 0.12,
                                                 location=off + Vector((math.cos(a) * rr, math.sin(a) * rr, z)))
            bpy.context.active_object.data.materials.append(mat("glow_spot"))


# ------------------------------------------------------------------ arbusto
def build_bush(seed: int) -> None:
    rng = random.Random(seed)
    for k in range(rng.randint(4, 6)):
        ang = rng.uniform(0, 2 * math.pi)
        off = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0.0, 0.3)
        r = rng.uniform(0.22, 0.36)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=r, location=off + Vector((0, 0, r * 0.7)))
        b = bpy.context.active_object
        b.scale = (1, 1, 0.8)
        b.data.materials.append(mat("bush_leaf"))
        _displace(b, r * 0.35, 0.2, seed + k)
        _smooth(b)
        _leafify(b, 420.0, 0.11, seed * 5 + k)


# ------------------------------------------------------------------ pilar de ruína
def build_ruin_pillar(seed: int) -> None:
    rng = random.Random(seed)
    z = 0.0
    segs = rng.randint(2, 4)
    for i in range(segs):
        h = rng.uniform(0.35, 0.55)
        r = 0.34 - i * 0.02
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=r, depth=h, location=(rng.gauss(0, 0.02), rng.gauss(0, 0.02), z + h / 2))
        s = bpy.context.active_object
        s.rotation_euler = (rng.gauss(0, 0.04), rng.gauss(0, 0.04), rng.uniform(0, 0.4))
        s.data.materials.append(mat("ruin"))
        bev = s.modifiers.new("Bevel", "BEVEL")
        bev.width = 0.03
        bev.segments = 2
        _displace(s, 0.05, 0.15, seed + i)
        if i == 1:  # faixa de runas luminosas
            bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.005, minor_radius=0.018, location=(0, 0, z + h * 0.5))
            bpy.context.active_object.data.materials.append(mat("rune"))
        z += h
    # base larga
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.48, depth=0.14, location=(0, 0, 0.0))
    b = bpy.context.active_object
    b.data.materials.append(mat("ruin"))
    b.modifiers.new("Bevel", "BEVEL").width = 0.03
    # escombros
    for _ in range(3):
        a = rng.uniform(0, 2 * math.pi)
        _rock(seed + rng.randint(100, 200), 0.1, Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 0)), flat=0.7).data.materials[0] = mat("ruin")


# ------------------------------------------------------------------ toco
def build_stump(seed: int) -> None:
    rng = random.Random(seed)
    cd = bpy.data.curves.new("Stump", "CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = 1.0
    cd.bevel_resolution = 4
    cd.use_fill_caps = True
    _branch_spline(cd, [Vector((0, 0, -0.05)), Vector((0.02, 0, 0.25)), Vector((0, 0.02, 0.5))], 0.3, 0.26)
    for k in range(5):
        ang = 2 * math.pi * k / 5 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(ang), math.sin(ang), -0.3))
        rt = _grow(rng, Vector((0, 0, 0.2)), d, rng.uniform(0.45, 0.7), 3, 0.12)
        for p in rt:
            p.z = max(0.0, p.z)
        _branch_spline(cd, rt, 0.12, 0.03)
    ob = bpy.data.objects.new("Stump", cd)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat("bark"))
    _mushroom_small(rng, Vector((0.2, -0.15, 0.42)))


def _mushroom_small(rng, loc: Vector) -> None:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.09, location=loc)
    c = bpy.context.active_object
    c.scale = (1, 1, 0.5)
    c.data.materials.append(mat("mush_cap"))


# nome -> (builder, kwargs, frame_w_1x, frame_h_1x, anchor_y_1x, footprint_radius_tiles)
PROPS = {
    "tree_ancient_a": (build_tree, dict(seed=11, height=2.6), 448, 544, 500, 0.45),
    "tree_ancient_b": (build_tree, dict(seed=23, height=2.9), 448, 544, 500, 0.45),
    "tree_ancient_c": (build_tree, dict(seed=37, height=2.3), 448, 544, 500, 0.45),
    "tree_corrupted_a": (build_tree, dict(seed=52, height=2.5, corrupted=True), 448, 544, 500, 0.45),
    "tree_corrupted_b": (build_tree, dict(seed=64, height=2.8, corrupted=True), 448, 544, 500, 0.45),
    "bush_a": (build_bush, dict(seed=3), 192, 160, 130, 0.35),
    "bush_b": (build_bush, dict(seed=9), 192, 160, 130, 0.35),
    "mushrooms_a": (build_mushrooms, dict(seed=5), 160, 160, 130, 0.25),
    "mushrooms_b": (build_mushrooms, dict(seed=8), 160, 160, 130, 0.25),
    "crystals_a": (build_crystals, dict(seed=4), 160, 224, 190, 0.3),
    "crystals_b": (build_crystals, dict(seed=12), 160, 224, 190, 0.3),
    "crystals_corrupt": (build_crystals, dict(seed=21, corrupted=True), 160, 224, 190, 0.3),
    "rock_a": (build_rocks, dict(seed=31), 192, 160, 125, 0.45),
    "rock_b": (build_rocks, dict(seed=44), 192, 160, 125, 0.45),
    "ruin_pillar_a": (build_ruin_pillar, dict(seed=2), 192, 288, 250, 0.45),
    "ruin_pillar_b": (build_ruin_pillar, dict(seed=17), 192, 288, 250, 0.45),
    "stump_a": (build_stump, dict(seed=13), 192, 160, 130, 0.35),
}

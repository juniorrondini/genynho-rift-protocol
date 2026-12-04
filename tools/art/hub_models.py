"""Núcleo Genesys — HUB entre runs (Issue #36). Executa dentro do Blender.

Skills isometric-building-sprites (cada estação num footprint definido, âncora no centro-base,
mesma câmera/luz/escala do Genynho) e depth-sorting-occlusion (o chão é uma peça separada,
desenhada abaixo do Y-sort; as estações têm origem nos pés).
Paleta: docs/ART_DIRECTION.md (ciano do Rift #46E6FF, âmbar dos Fragmentos #FFB066, metais frios).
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
        "floor": lambda: bc.toon_material("Floor", "#58627F", "#2C3247", "#8B96B5", spec=0.15, spec_size=0.35, rim=0.2,
                                          paint=0.12),
        "floor_inlay": lambda: bc.toon_material("FloorInlay", "#3D4560", "#1E2233", "#6A7596", spec=0.3, spec_size=0.25,
                                                rim=0.2, paint=0.08),
        "metal": lambda: bc.toon_material("Metal", "#6C7899", "#333A52", "#A9B5D6", spec=0.55, spec_size=0.22, rim=0.35,
                                          paint=0.08),
        "metal_dark": lambda: bc.toon_material("MetalDark", "#3B4259", "#1A1D2B", "#68728F", spec=0.4, spec_size=0.22,
                                               rim=0.3, paint=0.08),
        "brass": lambda: bc.toon_material("Brass", "#C98A4B", "#6B3F22", "#FFD29A", spec=0.7, spec_size=0.18, rim=0.3,
                                          paint=0.06),
        "rock": lambda: bc.toon_material("Rock", "#5E5880", "#2A2640", "#958FB8", spec=0.05, rim=0.12, paint=0.25),
        "crystal": lambda: bc.toon_material("Crystal", "#46E6FF", "#1C7FA8", "#E8FDFF", spec=0.9, spec_size=0.1, rim=0.5,
                                            paint=0.04, emission="#46E6FF", emission_strength=0.9),
        "core": lambda: bc.toon_material("Core", "#7FF3FF", "#2A9CC4", "#F2FFFF", spec=0.9, spec_size=0.12, rim=0.6,
                                         paint=0.03, emission="#5CEBFF", emission_strength=1.6),
        "glow": lambda: bc.emission_material("Glow", "#46E6FF", 3.5),
        "glow_soft": lambda: bc.emission_material("GlowSoft", "#46E6FF", 1.6),
        "amber": lambda: bc.emission_material("Amber", "#FFB066", 3.0),
        "screen": lambda: bc.emission_material("Screen", "#2FB8D9", 1.4),
        "magenta": lambda: bc.emission_material("Magenta", "#E15BFF", 2.6),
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


def cyl(r: float, depth: float, loc, material: str, verts: int = 32, bevel: float = 0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    return _add(bpy.context.active_object, material, bevel)


def box(size, loc, material: str, bevel: float = 0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return _add(ob, material, bevel)


def ring(major: float, minor: float, loc, material: str, rot=(0, 0, 0), seg: int = 64):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=10)
    return _add(bpy.context.active_object, material, smooth=True)


def crystal(loc, h: float, r: float, material: str = "crystal", tilt=(0.0, 0.0)):
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, radius2=0.0, depth=h * 0.55,
                                    location=Vector(loc) + Vector((0, 0, h * 0.725)), rotation=(tilt[0], tilt[1], 0))
    _add(bpy.context.active_object, material)
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=h * 0.45, location=Vector(loc) + Vector((0, 0, h * 0.225)),
                                        rotation=(tilt[0], tilt[1], 0))
    _add(bpy.context.active_object, material)


# ------------------------------------------------------------------ plataforma (chão do HUB)
PLATFORM_R = 6.6   # raio do topo (unidades de mundo) — scripts/world/hub_world.gd usa o mesmo valor


def build_platform(seed: int = 7) -> None:
    rng = random.Random(seed)
    top = 0.0
    # laje principal octogonal, borda metálica e friso luminoso
    cyl(PLATFORM_R, 0.36, (0, 0, top - 0.18), "floor", verts=8, bevel=0.05, rot=(0, 0, math.pi / 8))
    cyl(PLATFORM_R + 0.16, 0.3, (0, 0, top - 0.42), "metal_dark", verts=8, bevel=0.04, rot=(0, 0, math.pi / 8))
    for k in range(8):   # friso na borda: um segmento por face do octógono
        a0 = math.pi / 8 + k * math.pi / 4
        a1 = a0 + math.pi / 4
        rr = (PLATFORM_R + 0.16) * math.cos(math.pi / 8) + 0.004
        mid = (a0 + a1) / 2
        L = 2 * (PLATFORM_R + 0.17) * math.sin(math.pi / 8) * 0.86
        box((L, 0.05, 0.06), (math.cos(mid) * rr, math.sin(mid) * rr, top - 0.44), "glow", rot=(0, 0, mid + math.pi / 2))
    # piso em placas: anéis concêntricos (sulcos escuros) e raios
    for rr in (1.55, 3.2, 4.9):
        ring(rr, 0.035, (0, 0, top + 0.002), "floor_inlay", seg=96).scale = (1, 1, 0.25)
    for k in range(16):
        a = k * math.pi / 8 + (math.pi / 16 if k % 2 else 0)
        r0 = 1.6 if k % 2 == 0 else 3.25
        L = PLATFORM_R * math.cos(math.pi / 8) - r0 - 0.1
        c = r0 + L / 2
        box((L, 0.06, 0.02), (math.cos(a) * c, math.sin(a) * c, top + 0.002), "floor_inlay", rot=(0, 0, a))
    # círculo central do Núcleo: disco escuro com anel luminoso e runas
    cyl(1.45, 0.04, (0, 0, top + 0.01), "floor_inlay", verts=64)
    ring(1.38, 0.03, (0, 0, top + 0.03), "glow", seg=96).scale = (1, 1, 0.3)
    ring(0.95, 0.02, (0, 0, top + 0.03), "glow_soft", seg=96).scale = (1, 1, 0.3)
    for k in range(12):
        a = k * math.tau / 12
        box((0.16, 0.05, 0.01), (math.cos(a) * 1.17, math.sin(a) * 1.17, top + 0.035), "glow", rot=(0, 0, a))
    # caminhos luminosos até cada estação (portal ao norte da tela = -X+Y no mundo? ver HUB_LAYOUT)
    for a in (math.radians(135), math.radians(225), math.radians(315), math.radians(45)):
        for i in range(5):
            d = 1.75 + i * 0.62
            box((0.28, 0.1, 0.012), (math.cos(a) * d, math.sin(a) * d, top + 0.004), "glow_soft", rot=(0, 0, a))
    # placas soltas com leve variação (painel de manutenção)
    for k in range(6):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(3.4, 4.6)
        box((0.5, 0.5, 0.02), (math.cos(a) * d, math.sin(a) * d, top + 0.003), "floor_inlay", rot=(0, 0, a))
    # rocha flutuante por baixo, com cristais pendurados
    # funda o bastante para aparecer abaixo da borda na vista 2:1 (elevação de 30°)
    r_top, r_bot, depth = PLATFORM_R * 0.92, 1.1, 5.0
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=r_bot, radius2=r_top, depth=depth,
                                    location=(0, 0, top - 0.56 - depth / 2))
    under = bpy.context.active_object
    tex = bpy.data.textures.new("UnderN", "CLOUDS")
    tex.noise_scale = 1.3
    tex.noise_depth = 3
    mod = under.modifiers.new("Disp", "DISPLACE")
    mod.texture = tex
    mod.strength = 1.1
    mod.texture_coords = "GLOBAL"
    sub = under.modifiers.new("Sub", "SUBSURF")
    sub.levels = 3
    sub.render_levels = 3
    under.modifiers.move(1, 0)
    _add(under, "rock")
    for k in range(7):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(1.6, 4.6)
        z = -0.56 - (r_top - d) / (r_top - r_bot) * depth + 0.25   # na face inferior da rocha
        h = rng.uniform(0.5, 1.0)
        bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.14 * h + 0.05, radius2=0.0, depth=h,
                                        location=(math.cos(a) * d, math.sin(a) * d, z - h / 2), rotation=(math.pi, 0, 0))
        _add(bpy.context.active_object, "crystal")


# ------------------------------------------------------------------ portal do Rift
def build_portal(seed: int = 3) -> None:
    rng = random.Random(seed)
    # estrado em degraus
    cyl(1.05, 0.14, (0, 0, 0.07), "metal_dark", verts=8, bevel=0.03, rot=(0, 0, math.pi / 8))
    cyl(0.86, 0.12, (0, 0, 0.2), "metal", verts=8, bevel=0.03, rot=(0, 0, math.pi / 8))
    ring(0.8, 0.025, (0, 0, 0.27), "glow").scale = (1, 1, 0.4)
    # arco: anel vertical voltado para a câmera (plano ⟂ à direção de visão no chão)
    face = math.radians(45)
    R = 1.0
    zc = 0.27 + R + 0.12
    ring(R, 0.13, (0, 0, zc), "metal", rot=(math.pi / 2, 0, face), seg=72)
    ring(R - 0.14, 0.035, (0, 0, zc), "glow", rot=(math.pi / 2, 0, face), seg=72)
    ring(R + 0.13, 0.03, (0, 0, zc), "metal_dark", rot=(math.pi / 2, 0, face), seg=72)
    # garras/suportes nas laterais e no topo
    for ang in (math.radians(0), math.radians(180), math.radians(90), math.radians(35), math.radians(145)):
        lx = math.cos(ang) * (R + 0.08)
        lz = math.sin(ang) * (R + 0.08)
        p = Vector((lx * math.cos(face), lx * math.sin(face), zc + lz))
        b = box((0.22, 0.34, 0.3), p, "metal_dark", bevel=0.04, rot=(0, -ang, face))
        box((0.06, 0.36, 0.06), p + Vector((0, 0, 0.0)), "amber" if ang == math.radians(90) else "glow",
            rot=(0, -ang, face))
    # pés que ligam o arco ao estrado
    for s in (-1, 1):
        p = Vector((s * 0.82 * math.cos(face), s * 0.82 * math.sin(face), 0.55))
        box((0.2, 0.3, 0.62), p, "metal", bevel=0.04, rot=(0, 0, face))
    # cristais em volta
    for k in range(4):
        a = face + math.pi / 2 + (k - 1.5) * 0.5 + rng.uniform(-0.1, 0.1)
        d = rng.uniform(0.9, 1.05)
        if k in (1, 2):
            a += math.pi
        crystal((math.cos(a) * d, math.sin(a) * d, 0.12), rng.uniform(0.35, 0.55), 0.07, tilt=(rng.gauss(0, 0.2), rng.gauss(0, 0.2)))


# ------------------------------------------------------------------ terminal de talentos
def build_terminal(seed: int = 5) -> None:
    face = math.radians(45)   # tela virada para o sudeste da tela (para o jogador)
    cyl(0.62, 0.1, (0, 0, 0.05), "metal_dark", verts=8, bevel=0.03, rot=(0, 0, math.pi / 8))
    # coluna
    box((0.5, 0.42, 0.78), (0, 0, 0.49), "metal", bevel=0.05, rot=(0, 0, face))
    box((0.52, 0.06, 0.5), (0.2 * math.cos(face), 0.2 * math.sin(face), 0.5), "metal_dark", bevel=0.02, rot=(0, 0, face))
    for i in range(3):
        box((0.36, 0.07, 0.04), (0.215 * math.cos(face), 0.215 * math.sin(face), 0.34 + i * 0.12), "glow_soft", rot=(0, 0, face))
    # mesa inclinada com o painel
    top = box((0.9, 0.62, 0.08), (0.08 * math.cos(face), 0.08 * math.sin(face), 0.92), "metal", bevel=0.03,
              rot=(0, 0, face))
    top.rotation_euler = (math.radians(-22) * -math.sin(face), math.radians(-22) * math.cos(face), face)
    scr = box((0.78, 0.5, 0.02), (0.1 * math.cos(face), 0.1 * math.sin(face), 0.97), "screen", rot=(0, 0, face))
    scr.rotation_euler = top.rotation_euler
    # holograma da árvore de talentos acima: anéis e nós
    zc = 1.55
    ring(0.36, 0.012, (0, 0, zc), "glow", seg=48).scale = (1, 1, 1)
    ring(0.22, 0.01, (0, 0, zc), "glow_soft", seg=48)
    cyl(0.08, 0.08, (0, 0, zc), "amber", verts=12)
    for k in range(7):
        a = k * math.tau / 7
        for rr, m in ((0.22, "glow"), (0.36, "glow" if k % 2 else "amber")):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.035,
                                                 location=(math.cos(a) * rr, math.sin(a) * rr, zc))
            _add(bpy.context.active_object, m)
        box((0.14, 0.008, 0.008), (math.cos(a) * 0.29, math.sin(a) * 0.29, zc), "glow_soft", rot=(0, 0, a))
    # emissor do holograma
    cyl(0.07, 0.42, (0, 0, 1.2), "metal_dark", verts=8)
    bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.04, radius2=0.34, depth=0.3, location=(0, 0, 1.38))
    _add(bpy.context.active_object, "glow_soft")


# ------------------------------------------------------------------ registro (histórico de runs)
def build_records(seed: int = 9) -> None:
    rng = random.Random(seed)
    cyl(0.55, 0.12, (0, 0, 0.06), "metal_dark", verts=6, bevel=0.03)
    cyl(0.32, 1.7, (0, 0, 0.97), "metal", verts=6, bevel=0.03)
    for i in range(5):   # discos de dados
        z = 0.45 + i * 0.3
        ring(0.38, 0.03, (0, 0, z), "glow" if i % 2 == 0 else "glow_soft", seg=6 * 8)
        cyl(0.36, 0.05, (0, 0, z), "metal_dark", verts=6)
    # lâminas de dados flutuantes
    for k in range(5):
        a = k * math.tau / 5 + rng.uniform(-0.2, 0.2)
        z = rng.uniform(0.6, 1.6)
        box((0.04, 0.24, 0.32), (math.cos(a) * 0.62, math.sin(a) * 0.62, z), "screen", rot=(0, 0, a))
    cyl(0.36, 0.08, (0, 0, 1.86), "metal_dark", verts=6, bevel=0.02)
    crystal((0, 0, 1.9), 0.55, 0.12, "amber")


# ------------------------------------------------------------------ arsenal (armas desbloqueadas)
def build_arsenal(seed: int = 11) -> None:
    # o eixo longo do rack fica perpendicular à direção de visão (câmera olha ao longo de (-1, 1))
    face = math.radians(45)
    ux, uy = math.cos(face), math.sin(face)
    nx, ny = math.cos(face - math.pi / 2), math.sin(face - math.pi / 2)   # frente, para a câmera
    box((1.6, 0.6, 0.12), (0, 0, 0.06), "metal_dark", bevel=0.03, rot=(0, 0, face))
    for s in (-1, 1):
        box((0.12, 0.3, 1.3), (s * 0.7 * ux, s * 0.7 * uy, 0.7), "metal", bevel=0.03, rot=(0, 0, face))
    box((1.55, 0.2, 0.12), (0, 0, 1.36), "metal", bevel=0.03, rot=(0, 0, face))
    box((1.4, 0.04, 0.05), (0.11 * nx, 0.11 * ny, 1.36), "amber", rot=(0, 0, face))
    box((1.5, 0.08, 1.2), (-0.16 * nx, -0.16 * ny, 0.72), "metal_dark", bevel=0.02, rot=(0, 0, face))   # painel de fundo
    # três núcleos de arma em berços
    for i, (m, shape) in enumerate((("glow", "orb"), ("amber", "pulse"), ("magenta", "chain"))):
        off = (i - 1) * 0.45
        p = Vector((off * ux, off * uy, 0.0))
        cyl(0.16, 0.36, p + Vector((0, 0, 0.3)), "metal", verts=8, bevel=0.02)
        ring(0.15, 0.02, p + Vector((0, 0, 0.5)), m, seg=24)
        if shape == "orb":
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.13, location=p + Vector((0, 0, 0.78)))
            _add(bpy.context.active_object, "core", smooth=True)
        elif shape == "pulse":
            crystal(p + Vector((0, 0, 0.6)), 0.42, 0.1, "crystal")
        else:
            ring(0.11, 0.03, p + Vector((0, 0, 0.78)), m, rot=(math.pi / 2, 0, face), seg=24)
            ring(0.11, 0.03, p + Vector((0, 0, 0.78)), m, rot=(math.pi / 2, 0, face + math.pi / 2), seg=24)


# ------------------------------------------------------------------ Núcleo Genesys (centro)
def build_core(seed: int = 13) -> None:
    rng = random.Random(seed)
    cyl(0.62, 0.16, (0, 0, 0.08), "metal_dark", verts=8, bevel=0.03, rot=(0, 0, math.pi / 8))
    cyl(0.45, 0.3, (0, 0, 0.31), "metal", verts=8, bevel=0.03, rot=(0, 0, math.pi / 8))
    ring(0.46, 0.025, (0, 0, 0.4), "glow")
    # garras que seguram o cristal
    for k in range(3):
        a = k * math.tau / 3 + 0.3
        cd = bpy.data.curves.new("Claw", "CURVE")
        cd.dimensions = "3D"
        cd.bevel_depth = 0.05
        cd.bevel_resolution = 3
        cd.use_fill_caps = True
        sp = cd.splines.new("BEZIER")
        sp.bezier_points.add(2)
        pts = [Vector((math.cos(a) * 0.36, math.sin(a) * 0.36, 0.42)),
               Vector((math.cos(a) * 0.62, math.sin(a) * 0.62, 0.95)),
               Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 1.55))]
        for bp, p in zip(sp.bezier_points, pts):
            bp.co = p
            bp.handle_left_type = bp.handle_right_type = "AUTO"
        ob = bpy.data.objects.new("Claw", cd)
        bpy.context.scene.collection.objects.link(ob)
        ob.data.materials.append(mat("metal"))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.06, location=pts[2])
        _add(bpy.context.active_object, "amber")
    # cristal-núcleo: bipirâmide alongada
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.34, radius2=0.0, depth=0.75, location=(0, 0, 1.42 + 0.375))
    _add(bpy.context.active_object, "core", smooth=False)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.34, radius2=0.0, depth=0.55, location=(0, 0, 1.42 - 0.275),
                                    rotation=(math.pi, 0, 0))
    _add(bpy.context.active_object, "core", smooth=False)
    # anéis orbitais inclinados
    ring(0.62, 0.018, (0, 0, 1.42), "glow", rot=(math.radians(70), 0, 0.4), seg=72)
    ring(0.74, 0.014, (0, 0, 1.42), "glow_soft", rot=(math.radians(62), 0, 2.1), seg=72)
    for k in range(5):
        a = rng.uniform(0, math.tau)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.05,
                                              location=(math.cos(a) * 0.9, math.sin(a) * 0.9, rng.uniform(0.9, 1.9)))
        _add(bpy.context.active_object, "crystal")


def build_core_large(seed: int = 13, factor: float = 1.55) -> None:
    """O Núcleo é o centro do HUB: mesmo modelo, em escala maior."""
    build_core(seed)
    for ob in bpy.context.scene.objects:
        if ob.type in ("MESH", "CURVE"):
            ob.location *= factor
            ob.scale = tuple(s * factor for s in ob.scale)


# ------------------------------------------------------------------ decoração
def build_pylon(seed: int = 17) -> None:
    cyl(0.26, 0.1, (0, 0, 0.05), "metal_dark", verts=6, bevel=0.02)
    cyl(0.1, 1.5, (0, 0, 0.8), "metal", verts=6, bevel=0.02)
    for z in (0.5, 0.95):
        ring(0.13, 0.02, (0, 0, z), "glow_soft", seg=24)
    cyl(0.2, 0.08, (0, 0, 1.56), "metal_dark", verts=6, bevel=0.02)
    crystal((0, 0, 1.58), 0.5, 0.11)


def build_crates(seed: int = 19) -> None:
    rng = random.Random(seed)
    spots = [((0, 0, 0.22), 0.44, 0.3), ((0.5, -0.12, 0.17), 0.34, -0.2), ((0.12, 0.05, 0.62), 0.34, 0.5)]
    for loc, s, rot in spots:
        b = box((s, s, s), loc, "metal", bevel=0.03, rot=(0, 0, rot))
        box((s * 1.02, s * 0.2, s * 0.08), loc, "metal_dark", rot=(0, 0, rot))
        box((s * 0.5, s * 0.06, s * 0.06), Vector(loc) + Vector((0, 0, s * 0.51)),
            "amber" if rng.random() < 0.5 else "glow", rot=(0, 0, rot))


# nome -> (builder, kwargs, frame_w_1x, frame_h_1x, anchor_y_1x, footprint_radius_tiles)
# O chão (floor_*) não ganha sombra de contato: é a base de tudo.
PROPS = {
    "floor_platform": (build_platform, dict(), 1344, 1024, 420, 0.0),
    "station_portal": (build_portal, dict(), 288, 416, 360, 0.95),
    "station_terminal": (build_terminal, dict(), 224, 288, 236, 0.55),
    "station_records": (build_records, dict(), 192, 320, 270, 0.5),
    "station_arsenal": (build_arsenal, dict(), 288, 256, 206, 0.75),
    "core_genesys": (build_core_large, dict(), 320, 448, 400, 0.9),
    "deco_pylon": (build_pylon, dict(), 96, 256, 226, 0.25),
    "deco_crates": (build_crates, dict(), 160, 160, 126, 0.45),
}

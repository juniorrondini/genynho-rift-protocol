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


# ================================================================== estruturas de evento (#30)
# Mesma pedra em ruínas da floresta (musgo no topo), runas ciano; cada estrutura tem o estado
# ativo e o gasto (sem emissão), trocado pelo jogo quando o evento termina.
import random  # noqa: E402

import props_models as pm  # noqa: E402

SPENT = ("toon", "#5A5F78", "#2A2D3D", "#8A90A8", 0.3, 0.2)   # cristal apagado


def _box_raw(size, loc, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return ob


def _ruin(ob, bevel=0.03):
    ob.data.materials.append(pm.mat("ruin"))
    if bevel > 0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    return ob


def _bipyramid(loc, h: float, r: float, m, rot=(0.0, 0.0, 0.0)):
    """Cristal flutuante: duas pirâmides hexagonais unidas pela base."""
    up = h * 0.62
    down = h * 0.38
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, radius2=0.0, depth=up,
                                    location=Vector(loc) + Vector((0, 0, up / 2)), rotation=rot)
    a = bpy.context.active_object
    a.data.materials.append(m)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, radius2=0.0, depth=down,
                                    location=Vector(loc) - Vector((0, 0, down / 2)),
                                    rotation=(rot[0] + math.pi, rot[1], rot[2]))
    bpy.context.active_object.data.materials.append(m)


def build_shrine(used: bool = False, seed: int = 31) -> None:
    """Santuário de cristal: estrado octogonal de ruína, quatro pilaretes com runas e um cristal
    grande flutuando sobre o altar (troca vida por uma escolha extra)."""
    pm._MATS.clear()   # cache do outro módulo não sobrevive ao reset da cena
    rng = random.Random(seed)
    rune = mat("ShrineRune", ("emit", "#46E6FF", 3.2)) if not used else pm.mat("ruin")
    gem = pm.mat("crystal") if not used else mat("Spent", SPENT)
    for k, (r, h, z) in enumerate(((1.0, 0.16, 0.08), (0.78, 0.14, 0.23))):
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=r, depth=h, location=(0, 0, z), rotation=(0, 0, math.pi / 8))
        s = _ruin(bpy.context.active_object)
        pm._displace(s, 0.02, 0.2, seed + k)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.7, minor_radius=0.018, location=(0, 0, 0.305), major_segments=8,
                                     minor_segments=6, rotation=(0, 0, math.pi / 8))
    bpy.context.active_object.data.materials.append(rune)
    # altar
    _ruin(_box_raw((0.42, 0.42, 0.34), (0, 0, 0.47), rot=(0, 0, math.radians(45))))
    _ruin(_box_raw((0.52, 0.52, 0.07), (0, 0, 0.66), rot=(0, 0, math.radians(45))))
    # pilaretes nos cantos (um quebrado)
    for k in range(4):
        a = math.radians(45) + k * math.pi / 2
        p = Vector((math.cos(a), math.sin(a), 0)) * 0.84
        h = 0.55 + rng.uniform(-0.06, 0.08) - (0.2 if k == 3 else 0.0)
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.11, depth=h, location=(p.x, p.y, 0.16 + h / 2))
        pl = _ruin(bpy.context.active_object, 0.02)
        pl.rotation_euler = (rng.gauss(0, 0.04), rng.gauss(0, 0.04), rng.uniform(0, 1))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.115, minor_radius=0.014, location=(p.x, p.y, 0.16 + h * 0.62))
        bpy.context.active_object.data.materials.append(rune)
        if k != 3:
            pm._shard(Vector((p.x, p.y, 0.16 + h)), 0.18, Vector((0, 0, 1)), "crystal" if not used else "ruin")
    # cristal grande flutuante e lascas em órbita
    zc = 1.25 if not used else 0.95
    tilt = (0.0, 0.0, 0.3) if not used else (0.35, 0.2, 0.3)
    _bipyramid((0, 0, zc), 0.8, 0.2, gem, rot=tilt)
    for k in range(5):
        a = k * math.tau / 5 + 0.3
        _bipyramid((math.cos(a) * 0.42, math.sin(a) * 0.42, zc - 0.05 + 0.1 * math.sin(k * 2.1)), 0.18, 0.05, gem,
                   rot=(rng.gauss(0, 0.3), rng.gauss(0, 0.3), a))
    if used:   # lascas caídas em volta do altar
        for k in range(3):
            a = rng.uniform(0, math.tau)
            _bipyramid((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.36), 0.16, 0.05, gem, rot=(math.pi / 2, 0, a))


def build_rift(closed: bool = False, seed: int = 37) -> None:
    """Fenda instável: rachadura no chão com veias do Rift, cercada de lascas corrompidas e pedras
    tombadas. O vórtice animado fica por conta do jogo; fechada, as veias apagam."""
    pm._MATS.clear()   # cache do outro módulo não sobrevive ao reset da cena
    rng = random.Random(seed)
    vein = pm.mat("vein") if not closed else mat("VeinDead", ("toon", "#3A2E4E", "#1A1426", "#5E4F7A", 0.1, 0.2))
    shard_m = "corrupt_crystal" if not closed else "ruin"
    for k in range(9):   # placas de pedra afundadas em volta da fenda
        a = k * math.tau / 9 + rng.uniform(-0.12, 0.12)
        d = rng.uniform(0.62, 0.9)
        s = pm._rock(seed + k, rng.uniform(0.16, 0.24), Vector((math.cos(a) * d, math.sin(a) * d, -0.02)), flat=0.35)
        s.data.materials[0] = pm.mat("ruin")
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.55, depth=0.02, location=(0, 0, 0.005))
    pit = bpy.context.active_object
    pit.scale = (1.0, 0.55, 1)
    pit.rotation_euler.z = math.radians(45)
    pit.data.materials.append(mat("Pit", ("toon", "#120C1C", "#06040A", "#2A1E3A", 0.0, 0.1)))
    for k in range(7):   # veias em zigue-zague
        a = k * math.tau / 7 + rng.uniform(-0.2, 0.2)
        p = Vector((0, 0, 0.02))
        for j in range(3):
            step = rng.uniform(0.16, 0.24)
            a2 = a + rng.uniform(-0.5, 0.5)
            q = p + Vector((math.cos(a2), math.sin(a2), 0)) * step
            _box_raw((step, 0.035 - j * 0.008, 0.02), (p + q) / 2, rot=(0, 0, a2)).data.materials.append(vein)
            p = q
    bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.02, location=(0, 0, 0.02), major_segments=48)
    t = bpy.context.active_object
    t.scale = (1.0, 0.55, 1)
    t.rotation_euler.z = math.radians(45)
    t.data.materials.append(vein)
    for k in range(6):   # lascas corrompidas e obeliscos tombados
        a = k * math.tau / 6 + 0.4 + rng.uniform(-0.15, 0.15)
        d = rng.uniform(0.95, 1.15)
        base = Vector((math.cos(a) * d, math.sin(a) * d, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        if k % 2 == 0:
            pm._shard(base, rng.uniform(0.35, 0.6), out * 0.45 + Vector((0, 0, 1)), shard_m)
            pm._shard(base + out * 0.12, rng.uniform(0.18, 0.3), out + Vector((0, 0, 0.8)), shard_m)
        else:
            h = rng.uniform(0.45, 0.7)
            bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.1, depth=h, location=base + Vector((0, 0, h * 0.42)))
            ob = _ruin(bpy.context.active_object, 0.02)
            ob.rotation_euler = (out.y * 0.35, -out.x * 0.35, a)
    if not closed:   # lascas suspensas sobre a fenda (instabilidade)
        for k in range(4):
            a = k * math.tau / 4 + 0.7
            _bipyramid((math.cos(a) * 0.3, math.sin(a) * 0.3, 0.55 + 0.15 * (k % 2)), 0.2, 0.05,
                       pm.mat("corrupt_crystal"), rot=(rng.gauss(0, 0.5), rng.gauss(0, 0.5), a))


def build_ancient_terminal(used: bool = False, seed: int = 41) -> None:
    """Terminal antigo: monólito de ruína com moldura de latão e tela inclinada (bênção à escolha);
    raízes e lascas no pé. Gasto, a tela apaga."""
    pm._MATS.clear()   # cache do outro módulo não sobrevive ao reset da cena
    rng = random.Random(seed)
    face = math.radians(68)   # girado: mostra a lateral do monólito (volume na vista iso)
    brass = mat("Brass", ("toon", "#C98A4B", "#6B3F22", "#FFD29A", 0.7, 0.3))
    screen = mat("OldScreen", ("emit", "#FFB066", 2.4)) if not used else \
        mat("DeadScreen", ("toon", "#2A2433", "#100C16", "#4A4258", 0.4, 0.2))
    glyph = mat("Glyph", ("emit", "#46E6FF", 3.0)) if not used else pm.mat("ruin")
    s = _ruin(_box_raw((0.95, 0.75, 0.14), (0, 0, 0.07), rot=(0, 0, face)))
    pm._displace(s, 0.02, 0.25, seed)
    _ruin(_box_raw((0.7, 0.55, 0.1), (0, 0, 0.19), rot=(0, 0, face)))
    # frente voltada para a câmera (que olha ao longo de (-1, 1) no chão)
    front = Vector((math.cos(face - math.pi / 2), math.sin(face - math.pi / 2), 0))
    mono = _ruin(_box_raw((0.5, 0.34, 1.2), (0, 0, 0.84), rot=(0, 0, face)), 0.04)
    pm._displace(mono, 0.03, 0.3, seed + 1)
    cap = _ruin(_box_raw((0.66, 0.46, 0.12), (0, 0, 1.5), rot=(0.06, -0.04, face)), 0.03)   # capitel inclinado
    pm._displace(cap, 0.02, 0.25, seed + 2)
    for s in (-1, 1):   # cantoneiras de latão nas quinas da frente
        side = Vector((math.cos(face), math.sin(face), 0)) * s * 0.255 + front * 0.165
        _box_raw((0.06, 0.06, 1.12), side + Vector((0, 0, 0.84)), rot=(0, 0, face)).data.materials.append(brass)
    tilt = (math.radians(-18), 0, face)
    _box_raw((0.46, 0.05, 0.4), front * 0.16 + Vector((0, 0, 0.98)), rot=tilt).data.materials.append(brass)
    _box_raw((0.38, 0.02, 0.32), front * 0.19 + Vector((0, 0, 0.98)), rot=tilt).data.materials.append(screen)
    for k in range(3):
        _box_raw((0.06, 0.02, 0.05), front * 0.16 + Vector((0, 0, 0.42 + k * 0.1)), rot=(0, 0, face)).data.materials.append(glyph)
    pm._shard(Vector((0, 0, 1.55)), 0.3, Vector((0.1, 0, 1)), "crystal" if not used else "ruin")
    for k in range(4):   # raízes no pé
        a = face + math.pi + (k - 1.5) * 0.6
        p = Vector((math.cos(a), math.sin(a), 0)) * 0.42
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.035, depth=0.5, location=p + Vector((0, 0, 0.12)),
                                            rotation=(math.sin(a) * 1.2, -math.cos(a) * 1.2, 0))
        bpy.context.active_object.data.materials.append(pm.mat("bark"))
    for k in range(2):
        a = rng.uniform(0, math.tau)
        pm._shard(Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.05)), 0.2, Vector((math.cos(a), math.sin(a), 1.2)),
                  "crystal" if not used else "ruin")


for _st in ("active", "used"):
    PROPS[f"shrine_{_st}"] = (build_shrine, dict(used=_st == "used"), 256, 320, 266, 0.85)
    PROPS[f"terminal_{_st}"] = (build_ancient_terminal, dict(used=_st == "used"), 192, 288, 246, 0.5)
PROPS["rift_active"] = (build_rift, dict(closed=False), 320, 256, 176, 0.0)
PROPS["rift_closed"] = (build_rift, dict(closed=True), 320, 256, 176, 0.0)

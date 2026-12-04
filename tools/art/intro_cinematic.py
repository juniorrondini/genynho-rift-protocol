"""Cinemática de abertura (executa dentro do Blender).

blender -b --factory-startup -P tools/art/intro_cinematic.py -- <saida_dir> [inicio-fim] [escala]

Usa os modelos reais do jogo (Genynho, Núcleo Genesys, Floresta Corrompida, Guardião) numa câmera
de perspectiva animada, em vez de primitivas soltas. Renderiza quadro a quadro em PNG
(1280×720, 24 fps). Bloom, flashes e fades ficam no pós-processamento
(`tools/art/intro_post.py`), que também gera o `.ogv`.

Roteiro (segundos):
  0,0–5,5    O Vazio: a plataforma do Núcleo Genesys surge entre nebulosas; o cristal pulsa.
  5,5–10,5   O Rift se rasga sobre o portal; a luz vira magenta; o Genynho olha para cima.
  10,5–15,5  Close no Genynho: vira para o Rift, os olhos se firmam, o jato acende e ele mergulha.
  15,5–20,5  Floresta Corrompida: a câmera desliza entre as árvores; o Guardião desperta; o Genynho
             pousa diante dele.
  20,5–22,0  Encara o Guardião (o título entra por cima, no Godot).
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import bblender_guard  # noqa: F401,E402

import bpy  # noqa: E402
from mathutils import Euler, Vector  # noqa: E402

import blender_common as bc  # noqa: E402
import genynho_model as gm  # noqa: E402
import guardian_model as gdm  # noqa: E402
import hub_models as hm  # noqa: E402
import props_models as pm  # noqa: E402
import render_genynho as rg  # noqa: E402

FPS = 24
W, H = 1280, 720
N_FRAMES = 528                     # 22 s
FOREST = Vector((90.0, 0.0, 0.0))  # o cenário da floresta fica longe do HUB
PORTAL = Vector((-1.0, 4.6, 0.0))
RIFT = PORTAL + Vector((0.0, 0.0, 5.0))   # acima da altura do Núcleo
BASE = Vector((2.6, -2.2, 0.0))           # onde o Genynho está no HUB


# ------------------------------------------------------------------ util
def ease(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def ease_in(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * t


def seg(f: float, a: float, b: float) -> float:
    """Progresso 0..1 do quadro f no trecho [a, b] (em segundos)."""
    return min(1.0, max(0.0, (f / FPS - a) / (b - a)))


def lerp(a, b, k: float):
    if isinstance(a, (int, float)):
        return a + (b - a) * k
    return a.lerp(b, k)


def group(name: str, builder, loc=(0, 0, 0), rot_z: float = 0.0, scale: float = 1.0, **kw) -> bpy.types.Object:
    """Roda um construtor dos modelos do jogo e prende tudo o que ele criou a um Empty."""
    before = set(bpy.data.objects)
    builder(**kw)
    new = [o for o in bpy.data.objects if o not in before]
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in new:
        if o.parent is None:
            o.parent = root
    root.location = loc
    root.rotation_euler = (0, 0, rot_z)
    root.scale = (scale, scale, scale)
    return root


# ------------------------------------------------------------------ céu: nebulosa e estrelas por shader
def build_sky(scene) -> dict:
    world = scene.world
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    L = nt.links.new
    out = N("ShaderNodeOutputWorld")
    bg = N("ShaderNodeBackground")
    tc = N("ShaderNodeTexCoord")
    # nebulosa: dois ruídos fractais em direções do céu, rampa azul-noite -> ciano -> violeta
    n1 = N("ShaderNodeTexNoise")
    n1.inputs["Scale"].default_value = 1.6
    n1.inputs["Detail"].default_value = 10.0
    n1.inputs["Roughness"].default_value = 0.62
    n1.inputs["Distortion"].default_value = 0.6
    r1 = N("ShaderNodeValToRGB")
    cr = r1.color_ramp
    cr.elements[0].position = 0.38
    cr.elements[0].color = bc.hex_rgb("#05070F")
    cr.elements[1].position = 0.72
    cr.elements[1].color = bc.hex_rgb("#1D6F8C")
    mid = cr.elements.new(0.55)
    mid.color = bc.hex_rgb("#0C1E33")
    n2 = N("ShaderNodeTexNoise")
    n2.inputs["Scale"].default_value = 2.4
    n2.inputs["Detail"].default_value = 8.0
    n2.inputs["Roughness"].default_value = 0.6
    n2.noise_dimensions = "4D"
    n2.inputs["W"].default_value = 3.7
    r2 = N("ShaderNodeValToRGB")
    c2 = r2.color_ramp
    c2.elements[0].position = 0.52
    c2.elements[0].color = (0, 0, 0, 1)
    c2.elements[1].position = 0.8
    c2.elements[1].color = bc.hex_rgb("#5B2A86")
    add1 = N("ShaderNodeMix")
    add1.data_type = "RGBA"
    add1.blend_type = "ADD"
    add1.inputs["Factor"].default_value = 1.0
    # estrelas: Voronoi fino -> pontos minúsculos com brilho variado
    vor = N("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 260.0
    vor.inputs["Randomness"].default_value = 1.0
    st = N("ShaderNodeMapRange")
    st.inputs["From Min"].default_value = 0.0
    st.inputs["From Max"].default_value = 0.09
    st.inputs["To Min"].default_value = 1.0
    st.inputs["To Max"].default_value = 0.0
    st.clamp = True
    pw = N("ShaderNodeMath")
    pw.operation = "POWER"
    pw.inputs[1].default_value = 4.0
    mulc = N("ShaderNodeMath")
    mulc.operation = "MULTIPLY"
    star_col = N("ShaderNodeMix")
    star_col.data_type = "RGBA"
    star_col.blend_type = "ADD"
    star_col.inputs["Factor"].default_value = 1.0
    sc = N("ShaderNodeCombineColor")
    L(tc.outputs["Generated"], n1.inputs["Vector"])
    L(tc.outputs["Generated"], n2.inputs["Vector"])
    L(tc.outputs["Generated"], vor.inputs["Vector"])
    L(n1.outputs["Fac"], r1.inputs["Fac"])
    L(n2.outputs["Fac"], r2.inputs["Fac"])
    L(r1.outputs["Color"], add1.inputs["A"])
    L(r2.outputs["Color"], add1.inputs["B"])
    L(vor.outputs["Distance"], st.inputs["Value"])
    L(st.outputs["Result"], pw.inputs[0])
    L(pw.outputs["Value"], mulc.inputs[0])
    L(vor.outputs["Color"], mulc.inputs[1])     # brilho aleatório por estrela
    for ch in ("Red", "Green", "Blue"):
        L(mulc.outputs["Value"], sc.inputs[ch])
    L(add1.outputs["Result"], star_col.inputs["A"])
    L(sc.outputs["Color"], star_col.inputs["B"])
    L(star_col.outputs["Result"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    L(bg.outputs["Background"], out.inputs["Surface"])
    return {"bg": bg, "neb2": n2}


# ------------------------------------------------------------------ o Rift: rasgo de energia por shader
def build_rift() -> dict:
    me = bpy.data.meshes.new("RiftMesh")
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=96, radius=1.0)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Rift", me)
    bpy.context.scene.collection.objects.link(ob)
    m = bpy.data.materials.new("RiftMat")
    m.use_nodes = True
    if hasattr(m, "surface_render_method"):
        m.surface_render_method = "BLENDED"
    else:
        m.blend_method = "BLEND"
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    L = nt.links.new
    out = N("ShaderNodeOutputMaterial")
    tc = N("ShaderNodeTexCoord")
    # rotação em espiral: o ângulo cresce para o centro e com o tempo
    sep = N("ShaderNodeSeparateXYZ")
    length = N("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    rot_amt = N("ShaderNodeMath")
    rot_amt.operation = "MULTIPLY_ADD"
    rot_amt.inputs[1].default_value = -4.0
    time = N("ShaderNodeValue")
    time.name = "Time"
    vrot = N("ShaderNodeVectorRotate")
    vrot.rotation_type = "Z_AXIS"
    noise = N("ShaderNodeTexNoise")
    noise.noise_dimensions = "4D"
    noise.inputs["Scale"].default_value = 3.2
    noise.inputs["Detail"].default_value = 12.0
    noise.inputs["Roughness"].default_value = 0.7
    noise.inputs["Distortion"].default_value = 1.4
    tmul = N("ShaderNodeMath")
    tmul.operation = "MULTIPLY"
    tmul.inputs[1].default_value = 0.6
    ramp = N("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.3
    cr.elements[0].color = bc.hex_rgb("#2A0B4A")
    cr.elements[1].position = 0.78
    cr.elements[1].color = bc.hex_rgb("#FF8AF0")
    e = cr.elements.new(0.5)
    e.color = bc.hex_rgb("#8A2BFF")
    e2 = cr.elements.new(0.64)
    e2.color = bc.hex_rgb("#FF2BD6")
    # borda irregular: raio + ruído comparado com a abertura
    edge_n = N("ShaderNodeMath")
    edge_n.operation = "MULTIPLY_ADD"
    edge_n.inputs[1].default_value = 0.46
    rad = N("ShaderNodeMath")
    rad.operation = "ADD"
    mask = N("ShaderNodeMapRange")
    mask.inputs["From Min"].default_value = 0.62
    mask.inputs["From Max"].default_value = 1.0
    mask.inputs["To Min"].default_value = 1.0
    mask.inputs["To Max"].default_value = 0.0
    mask.clamp = True
    # núcleo branco-quente
    core = N("ShaderNodeMapRange")
    core.inputs["From Min"].default_value = 0.0
    core.inputs["From Max"].default_value = 0.55
    core.inputs["To Min"].default_value = 0.92
    core.inputs["To Max"].default_value = 0.0
    core.clamp = True
    core_sq = N("ShaderNodeMath")
    core_sq.operation = "POWER"
    core_sq.inputs[1].default_value = 2.0
    col_mix = N("ShaderNodeMix")
    col_mix.data_type = "RGBA"
    col_mix.inputs["B"].default_value = bc.hex_rgb("#140F1F")   # o vazio do outro lado
    emis = N("ShaderNodeEmission")
    strength = N("ShaderNodeValue")
    strength.name = "Strength"
    strength.outputs[0].default_value = 6.0
    transp = N("ShaderNodeBsdfTransparent")
    mixs = N("ShaderNodeMixShader")
    L(tc.outputs["Object"], length.inputs[0])
    L(tc.outputs["Object"], vrot.inputs["Vector"])
    L(length.outputs["Value"], rot_amt.inputs[0])
    L(time.outputs["Value"], rot_amt.inputs[2])
    L(rot_amt.outputs["Value"], vrot.inputs["Angle"])
    L(vrot.outputs["Vector"], noise.inputs["Vector"])
    L(time.outputs["Value"], tmul.inputs[0])
    L(tmul.outputs["Value"], noise.inputs["W"])
    L(noise.outputs["Fac"], ramp.inputs["Fac"])
    L(noise.outputs["Fac"], edge_n.inputs[0])
    edge_n.inputs[2].default_value = -0.23
    L(length.outputs["Value"], rad.inputs[0])
    L(edge_n.outputs["Value"], rad.inputs[1])
    L(rad.outputs["Value"], mask.inputs["Value"])
    L(length.outputs["Value"], core.inputs["Value"])
    L(core.outputs["Result"], core_sq.inputs[0])
    L(core_sq.outputs["Value"], col_mix.inputs["Factor"])
    L(ramp.outputs["Color"], col_mix.inputs["A"])
    L(col_mix.outputs["Result"], emis.inputs["Color"])
    L(strength.outputs["Value"], emis.inputs["Strength"])
    L(mask.outputs["Result"], mixs.inputs["Fac"])
    L(transp.outputs["BSDF"], mixs.inputs[1])
    L(emis.outputs["Emission"], mixs.inputs[2])
    L(mixs.outputs["Shader"], out.inputs["Surface"])
    me.materials.append(m)
    light = bpy.data.lights.new("RiftLight", "POINT")
    light.color = bc.hex_rgb("#FF4FD8")[:3]
    light.shadow_soft_size = 1.5
    lo = bpy.data.objects.new("RiftLight", light)
    bpy.context.scene.collection.objects.link(lo)
    lo.location = RIFT + Vector((0.6, -0.6, 0))
    return {"ob": ob, "time": time, "strength": strength, "light": light}


# ------------------------------------------------------------------ chão da floresta por shader
def build_forest_ground() -> None:
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=120, y_subdivisions=120, size=44, location=FOREST)
    g = bpy.context.active_object
    tex = bpy.data.textures.new("GroundN", "CLOUDS")
    tex.noise_scale = 2.2
    mod = g.modifiers.new("Disp", "DISPLACE")
    mod.texture = tex
    mod.strength = 0.35
    mod.texture_coords = "GLOBAL"
    for p in g.data.polygons:
        p.use_smooth = True
    m = bpy.data.materials.new("ForestGround")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    N = nt.nodes.new
    L = nt.links.new
    tc = N("ShaderNodeTexCoord")
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.9
    nz.inputs["Detail"].default_value = 9.0
    ramp = N("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].color = bc.hex_rgb("#1B302F")
    cr.elements[1].color = bc.hex_rgb("#4C7D6B")
    e = cr.elements.new(0.5)
    e.color = bc.hex_rgb("#2F5650")
    e2 = cr.elements.new(0.32)
    e2.color = bc.hex_rgb("#4A3A33")
    # veias de corrupção: rachaduras de Voronoi (distância à aresta) que emitem magenta
    vor = N("ShaderNodeTexVoronoi")
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = 0.55
    warp = N("ShaderNodeTexNoise")
    warp.inputs["Scale"].default_value = 1.4
    mixv = N("ShaderNodeMix")
    mixv.data_type = "VECTOR"
    mixv.inputs["Factor"].default_value = 0.35
    vein = N("ShaderNodeMapRange")
    vein.inputs["From Min"].default_value = 0.0
    vein.inputs["From Max"].default_value = 0.035
    vein.inputs["To Min"].default_value = 1.0
    vein.inputs["To Max"].default_value = 0.0
    vein.clamp = True
    patch = N("ShaderNodeTexNoise")
    patch.inputs["Scale"].default_value = 0.25
    pm_r = N("ShaderNodeMapRange")
    pm_r.inputs["From Min"].default_value = 0.5
    pm_r.inputs["From Max"].default_value = 0.62
    mulv = N("ShaderNodeMath")
    mulv.operation = "MULTIPLY"
    emv = N("ShaderNodeMath")
    emv.operation = "MULTIPLY"
    emv.inputs[1].default_value = 4.0
    L(tc.outputs["Object"], nz.inputs["Vector"])
    L(nz.outputs["Fac"], ramp.inputs["Fac"])
    L(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    L(tc.outputs["Object"], warp.inputs["Vector"])
    L(tc.outputs["Object"], mixv.inputs["A"])
    L(warp.outputs["Color"], mixv.inputs["B"])
    L(mixv.outputs["Result"], vor.inputs["Vector"])
    L(vor.outputs["Distance"], vein.inputs["Value"])
    L(tc.outputs["Object"], patch.inputs["Vector"])
    L(patch.outputs["Fac"], pm_r.inputs["Value"])
    L(vein.outputs["Result"], mulv.inputs[0])
    L(pm_r.outputs["Result"], mulv.inputs[1])
    L(mulv.outputs["Value"], emv.inputs[0])
    bsdf.inputs["Emission Color"].default_value = bc.hex_rgb("#E15BFF")
    L(emv.outputs["Value"], bsdf.inputs["Emission Strength"])
    bsdf.inputs["Roughness"].default_value = 0.9
    g.data.materials.append(m)


# ------------------------------------------------------------------ montagem
def build_world(scene) -> dict:
    sky = build_sky(scene)
    mark = set(bpy.data.objects)
    # HUB: o Núcleo primeiro (build_core_large escala o que já existe na cena)
    core = group("Core", hm.build_core_large)
    hub = group("Platform", hm.build_platform)
    group("Portal", hm.build_portal, loc=PORTAL, rot_z=math.radians(0))
    group("Terminal", hm.build_terminal, loc=(-4.6, -1.2, 0), rot_z=math.radians(-30))
    group("Records", hm.build_records, loc=(4.4, 1.0, 0), rot_z=math.radians(150))
    group("Arsenal", hm.build_arsenal, loc=(4.6, 1.6, 0), rot_z=math.radians(160))
    for k, a in enumerate((60, 150, 240, 345)):
        r = math.radians(a)
        group(f"Pylon{k}", hm.build_pylon, loc=(math.cos(r) * 5.6, math.sin(r) * 5.6, 0))
    hub_objs = [o for o in bpy.data.objects if o not in mark]
    # Genynho
    parts = gm.build(scene)
    rig = rg.Rig(parts)
    # Floresta Corrompida: chão, árvores, cristais e fungos dos props reais, e o Guardião
    mark = set(bpy.data.objects)
    build_forest_ground()
    rng = random.Random(11)
    spots = []
    for i in range(16):
        side = -1 if i % 2 == 0 else 1
        y = -14 + i * 1.9 + rng.uniform(-0.6, 0.6)
        x = side * rng.uniform(2.6, 5.5)
        spots.append((x, y))
    for i, (x, y) in enumerate(spots):
        pm._LEAF_OBJ = None
        group(f"Tree{i}", pm.build_tree, loc=FOREST + Vector((x, y, 0)), rot_z=rng.uniform(0, 6.28),
              scale=rng.uniform(1.0, 1.35), seed=31 + i * 7, height=rng.uniform(2.4, 3.2), corrupted=i % 3 == 0)
    for i in range(7):
        x, y = rng.uniform(-2.5, 2.5), rng.uniform(-10, 8)
        group(f"Crystal{i}", pm.build_crystals, loc=FOREST + Vector((x, y, 0)), rot_z=rng.uniform(0, 6.28),
              seed=5 + i, corrupted=i % 2 == 0)
    for i in range(6):
        x, y = rng.choice((-1, 1)) * rng.uniform(1.6, 3.0), rng.uniform(-12, 8)
        group(f"Mush{i}", pm.build_mushrooms, loc=FOREST + Vector((x, y, 0)), seed=3 + i)
    grig = gdm.setup(scene)
    grig.root.location = FOREST + Vector((0.0, 8.0, 0.0))
    grig.root.rotation_euler = (0, 0, math.radians(180))   # de frente para a câmera (-Y)
    glight = bpy.data.lights.new("GuardLight", "POINT")
    glight.color = bc.hex_rgb("#FF3B9D")[:3]
    glight.shadow_soft_size = 1.0
    glo = bpy.data.objects.new("GuardLight", glight)
    scene.collection.objects.link(glo)
    glo.location = FOREST + Vector((0.0, 6.6, 2.6))
    for i, (x, y) in enumerate(((-2, -6), (2.4, 0), (-1.6, 6))):   # brilho dos cristais corrompidos no chão
        lt = bpy.data.lights.new(f"Corrupt{i}", "POINT")
        lt.color = bc.hex_rgb("#E15BFF")[:3]
        lt.energy = 260.0
        lt.shadow_soft_size = 2.0
        o = bpy.data.objects.new(f"Corrupt{i}", lt)
        scene.collection.objects.link(o)
        o.location = FOREST + Vector((x, y, 1.2))
    forest_objs = [o for o in bpy.data.objects if o not in mark]
    core_light = bpy.data.lights.new("CoreLight", "POINT")
    core_light.color = bc.hex_rgb("#5CEBFF")[:3]
    core_light.shadow_soft_size = 1.2
    clo = bpy.data.objects.new("CoreLight", core_light)
    scene.collection.objects.link(clo)
    clo.location = (0, 0, 2.6)
    rift = build_rift()
    core_em = [n for n in hm.mat("core").node_tree.nodes if n.type == "EMISSION"]
    return {"hub_objs": hub_objs, "forest_objs": forest_objs, "sky": sky, "rig": rig, "parts": parts, "grig": grig, "glight": glight, "rift": rift,
            "core_light": core_light, "core_em": core_em, "core_base": [n.inputs["Strength"].default_value for n in core_em]}


def setup_render(scene) -> bpy.types.Object:
    scene.render.film_transparent = False
    scene.render.resolution_x = W
    scene.render.resolution_y = H
    scene.render.fps = FPS
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Standard"
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 8
    if hasattr(scene.eevee, "use_shadows"):
        scene.eevee.use_shadows = True
    cam_data = bpy.data.cameras.new("Cine")
    cam_data.lens = 35
    cam_data.clip_start = 0.05
    cam_data.clip_end = 400
    cam = bpy.data.objects.new("Cine", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def look(cam, pos: Vector, target: Vector, roll: float = 0.0) -> None:
    cam.location = pos
    d = (target - pos).normalized()
    q = d.to_track_quat("-Z", "Y")
    cam.rotation_euler = q.to_euler()
    if roll:
        cam.rotation_euler.rotate(Euler((0, 0, roll)))


# ------------------------------------------------------------------ animação, quadro a quadro
def apply(f: int, cam, w: dict, key, rim) -> None:
    t = f / FPS
    in_forest = t >= 15.5
    for o in w["hub_objs"]:
        o.hide_render = in_forest
    for o in w["forest_objs"]:
        o.hide_render = not in_forest
    rig = w["rig"]
    root = w["parts"]["root"]
    rift = w["rift"]
    # cristal do Núcleo pulsando
    pulse = 0.5 + 0.5 * math.sin(t * 2.2)
    for n, b in zip(w["core_em"], w["core_base"]):
        n.inputs["Strength"].default_value = b * (0.85 + 0.5 * pulse)
    w["core_light"].energy = 380 + 220 * pulse
    w["sky"]["neb2"].inputs["W"].default_value = 3.7 + t * 0.02
    # o Rift: fechado até 5,8 s, rasga até 8 s, respira depois
    open_k = ease(seg(f, 5.8, 8.2))
    breath = 1.0 + 0.04 * math.sin(t * 3.1)
    rs = max(0.001, 2.3 * open_k * breath)
    rift["ob"].scale = (rs * 0.78, rs * 1.55, rs)   # rasgo vertical
    rift["ob"].location = RIFT
    rift["ob"].hide_render = open_k <= 0.0 or t >= 15.5
    rift["time"].outputs[0].default_value = t * 0.9
    rift["strength"].outputs[0].default_value = 5.0 + 3.0 * (1 - open_k) + 1.5 * math.sin(t * 7.0) ** 2
    rift["light"].energy = 2600 * open_k if t < 15.5 else 0.0
    # luz: fria no HUB; puxa para o magenta com o Rift; na floresta, lua fria + rim magenta
    if t < 15.5:
        key.color = lerp(Vector(bc.hex_rgb("#C9D8FF")[:3]), Vector(bc.hex_rgb("#E6B8FF")[:3]), 0.6 * open_k)
        rim.color = lerp(Vector(bc.hex_rgb("#7FF3FF")[:3]), Vector(bc.hex_rgb("#FF4FD8")[:3]), open_k)
        key.energy = 4.2
    else:
        key.color = bc.hex_rgb("#9FB6E8")[:3]
        rim.color = bc.hex_rgb("#FF4FD8")[:3]
        key.energy = 2.6
        rim.energy = 2.2

    # ---- Genynho
    idle = (f % 12) / 12.0
    s = math.sin(2 * math.pi * idle)
    if t < 15.5:
        base = BASE
        # olha para o Rift (rotação do corpo em Z: o modelo olha para -Y em repouso)
        to_rift = (RIFT - base).to_2d()
        face_rift = math.atan2(to_rift.y, to_rift.x) + math.pi / 2
        face_cam = math.radians(-20)
        k_turn = ease(seg(f, 6.2, 8.0))
        k_back = ease(seg(f, 11.0, 12.2))        # vira para a câmera no close…
        k_go = ease(seg(f, 12.8, 13.4))          # …e de volta para o Rift antes de partir
        yaw = lerp(lerp(face_cam, face_rift, k_turn), face_cam + 0.25, k_back * (1 - k_go))
        yaw = lerp(yaw, face_rift, k_go)
        launch = ease_in(seg(f, 13.4, 15.3))
        pos = lerp(base, RIFT + Vector((0, 0, -0.4)), launch)
        root.location = pos
        root.rotation_euler = (0, 0, yaw)
        look_up = -14.0 * k_turn * (1 - k_back) - 6.0 * k_go
        blink = 0.15 if (abs(t - 3.1) < 0.05 or abs(t - 11.9) < 0.05) else 1.0
        resolve = ease(seg(f, 12.2, 12.8))       # olhos firmes, botão acende
        jet = 1.0 + 0.6 * resolve + 1.2 * launch
        arms_ready = ease(seg(f, 12.4, 13.2))
        arm_p = (lerp(rg.REST[0] + 4 * s, 30, arms_ready), rg.REST[1] + 3, rg.REST[2] + 6, rg.REST[3])
        arm_n = (lerp(-4 * s, 30, arms_ready), rg.REST[1] + 3, rg.REST[2] + 6, rg.REST[3])
        rig.pose(z=0.025 * s * (1 - launch), lean=lerp(0, 24, launch) + 6 * arms_ready, eyes=blink * (1 - 0.25 * resolve),
                 glow=0.35 + 1.6 * resolve, head_nod=look_up, arm_p=arm_p, arm_n=arm_n,
                 jet_spin=360.0 * idle * (1 + 2 * resolve), jet=jet)
        sc = lerp(1.0, 0.25, ease_in(seg(f, 14.6, 15.4)))   # some no Rift
        w["parts"]["model"].scale = (gm.S * sc, gm.S * sc, gm.S * sc)
    else:
        # pousa na floresta, de costas para a câmera, encarando o Guardião
        land = ease(seg(f, 17.6, 18.6))
        start = FOREST + Vector((-1.5, -3.0, 7.0))
        end = FOREST + Vector((0.5, 1.2, 0.0))
        # antes de entrar em cena fica estacionado fora do quadro (esconder por flag deixaria os olhos)
        root.location = lerp(start, end, land) if t >= 17.4 else Vector((0.0, 0.0, -500.0))
        root.rotation_euler = (0, 0, math.radians(180) + 0.15)
        w["parts"]["model"].scale = (gm.S, gm.S, gm.S)
        settle = ease(seg(f, 18.6, 19.2))
        rig.pose(z=0.025 * s * settle + 0.3 * (1 - land), lean=lerp(-10, 6, settle), glow=1.6,
                 arm_p=(20, rg.REST[1] + 10, rg.REST[2] + 10, rg.REST[3]),
                 arm_n=(20, rg.REST[1] + 10, rg.REST[2] + 10, rg.REST[3]),
                 jet_spin=720.0 * idle, jet=lerp(2.4, 1.2, settle))

    # ---- Guardião desperta
    g = w["grig"]
    wake = ease(seg(f, 16.4, 19.0))
    rise = ease(seg(f, 17.0, 19.4))
    gdm._pose(g, z=lerp(-0.25, 0.0, rise), pitch=lerp(24, 0, rise), head=lerp(28, -6, rise),
              glow=0.05 + 1.2 * wake, core=0.05 + 1.6 * wake,
              arms=((lerp(10, -35, rise), lerp(5, 30, rise)), (lerp(10, -35, rise), lerp(5, 30, rise))),
              elbows=(lerp(0, -40, rise), lerp(0, -40, rise)), plates=lerp(0, 18, rise),
              knees=(lerp(25, 0, rise), lerp(25, 0, rise)), legs=(lerp(-20, 0, rise), lerp(-20, 0, rise)))
    w["glight"].energy = 40 + 1600 * wake

    # ---- câmera
    if t < 5.5:                       # o Vazio: aproximação em arco, de baixo para cima
        k = ease(seg(f, 0.0, 5.5))
        ang = math.radians(lerp(-150, -112, k))
        rad = lerp(30, 15.5, k)
        pos = Vector((math.cos(ang) * rad, math.sin(ang) * rad, lerp(-3.0, 5.0, k)))
        look(cam, pos, Vector((0, 0, lerp(-1.0, 1.0, k))))
        cam.data.lens = 35
    elif t < 10.5:                    # o Rift se abre: plano sobre o ombro do Genynho
        k = ease(seg(f, 5.5, 10.5))
        shake = 0.04 * math.sin(t * 37) * open_k * (1 - k * 0.5)
        pos = Vector((lerp(6.8, 5.6, k), lerp(-8.6, -7.4, k), lerp(1.6, 2.0, k) + shake))
        tgt = lerp(Vector((0.5, 0.5, 1.6)), RIFT + Vector((0, 0, -1.2)), ease(seg(f, 6.0, 8.5)))
        look(cam, pos, tgt, roll=shake * 0.5)
        cam.data.lens = 32
    elif t < 15.5:                    # close no Genynho, depois segue o mergulho
        k = ease(seg(f, 10.5, 13.4))
        head = Vector(root.location) + Vector((0, 0, 1.5))
        pos = BASE + Vector((0.7, -3.4, 1.35)) * lerp(1.0, 0.72, k)
        launch_cam = ease(seg(f, 13.4, 15.5))
        pos = lerp(pos, BASE + Vector((1.2, -4.6, 2.2)), launch_cam)
        tgt = lerp(BASE + Vector((0, 0, 1.25)), head, 0.5 + 0.5 * launch_cam)
        look(cam, pos, tgt)
        cam.data.lens = lerp(50, 30, launch_cam)
    else:                             # floresta: travelling baixo entre as árvores
        k = ease(seg(f, 15.5, 22.0))
        pos = FOREST + Vector((lerp(-0.6, -1.1, k), lerp(-15.0, -4.4, k), lerp(1.1, 1.5, k)))
        tgt = FOREST + Vector((0.0, 8.0, lerp(1.0, 2.4, ease(seg(f, 16.5, 19.5)))))
        look(cam, pos, tgt)
        cam.data.lens = lerp(28, 34, k)
    # o rasgo é um disco: sempre de frente para a câmera
    rift["ob"].rotation_euler = (cam.location - RIFT).to_track_quat("Z", "Y").to_euler()


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:]
    out = Path(argv[0])
    spec = argv[1] if len(argv) > 1 else f"0-{N_FRAMES - 1}"
    if "," in spec:                      # lista de quadros (prévia)
        frames = [int(x) for x in spec.split(",")]
    else:
        a, b = (int(x) for x in spec.split("-"))
        frames = list(range(a, b + 1))
    scene = bc.reset_scene()
    bc.setup_lights(scene)
    key = bpy.data.lights["Key"]
    rim = bpy.data.lights["Rim"]
    w = build_world(scene)
    cam = setup_render(scene)
    out.mkdir(parents=True, exist_ok=True)
    for f in frames:
        apply(f, cam, w, key, rim)
        bc.render_to(scene, str(out / f"{f:04d}.png"))
        print(f"FRAME_DONE {f}", flush=True)


if __name__ == "__main__":   # importável por tools/art/menu_sky.py
    main()

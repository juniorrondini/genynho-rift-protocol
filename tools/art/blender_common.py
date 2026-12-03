"""Utilitários compartilhados do pipeline de pré-render (executa DENTRO do Blender).

Implementa as regras travadas em docs/ART_DIRECTION.md:
- câmera ortográfica 2:1 (rotação X=60°, Z=45°), 1 unidade = 1 tile = 128 px de largura;
- âncora (origem do mundo) em posição de pixel fixa em todo frame;
- luz-chave do canto superior-esquerdo da tela, preenchimento frio, rim ciano;
- material toon "pintado" (rampa de bandas suaves + variação por ruído + especular + rim).
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy
from mathutils import Euler, Vector

TILE_PX = 128.0
PX_PER_UNIT_1X = TILE_PX / math.sqrt(2.0)  # 90.51 px por unidade no eixo horizontal da tela
CAM_ROT = Euler((math.radians(60.0), 0.0, math.radians(45.0)), "XYZ")

# Direções de tela -> rotação Z do personagem (modelo olha para -Y em repouso).
DIRECTIONS: dict[str, float] = {
    "s": 45.0, "se": 90.0, "e": 135.0, "ne": 180.0,
    "n": 225.0, "nw": 270.0, "w": 315.0, "sw": 0.0,
}


def hex_rgb(h: str, alpha: float = 1.0) -> tuple[float, float, float, float]:
    """#RRGGBB (sRGB) -> RGBA linear para nós do Blender."""
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (out[0], out[1], out[2], alpha)


def reset_scene() -> bpy.types.Scene:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "Standard"  # cores da paleta sem tone mapping
    scene.view_settings.look = "None"
    ee = scene.eevee
    if hasattr(ee, "taa_render_samples"):
        ee.taa_render_samples = 24
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = hex_rgb("#1E3A4A")
    bg.inputs[1].default_value = 0.9
    return scene


def setup_camera(scene: bpy.types.Scene, frame_px_1x: int, anchor_y_px_1x: int, supersample: int = 2,
                 frame_h_1x: int | None = None) -> bpy.types.Object:
    """Câmera 2:1. A origem do mundo cai em (frame_w/2, anchor_y) no frame 1x."""
    fh = frame_h_1x or frame_px_1x
    scene.render.resolution_x = frame_px_1x * supersample
    scene.render.resolution_y = fh * supersample
    scene.render.resolution_percentage = 100
    cam_data = bpy.data.cameras.new("IsoCam")
    cam_data.type = "ORTHO"
    cam_data.sensor_fit = "AUTO"
    cam_data.ortho_scale = max(frame_px_1x, fh) / PX_PER_UNIT_1X
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100.0
    cam = bpy.data.objects.new("IsoCam", cam_data)
    scene.collection.objects.link(cam)
    cam.rotation_euler = CAM_ROT
    rot = CAM_ROT.to_matrix()
    view_dir = rot @ Vector((0.0, 0.0, -1.0))
    up_dir = rot @ Vector((0.0, 1.0, 0.0))
    # deslocamento vertical (em unidades) entre o centro do frame e a âncora
    offset_units = (anchor_y_px_1x - fh / 2.0) / PX_PER_UNIT_1X
    target = up_dir * offset_units
    cam.location = target - view_dir * 30.0
    scene.camera = cam
    return cam


def setup_lights(scene: bpy.types.Scene, key_strength: float = 4.2) -> None:
    """Luz-chave do canto superior-esquerdo da tela (vem do -X do mundo, de cima)."""
    key = bpy.data.lights.new("Key", "SUN")
    key.energy = key_strength
    key.color = hex_rgb("#C9D8FF")[:3]
    key.angle = math.radians(8)
    ko = bpy.data.objects.new("Key", key)
    scene.collection.objects.link(ko)
    # direção da luz: de (-1, -0.25, +1.3) para a origem
    d = Vector((1.0, 0.25, -1.3)).normalized()
    ko.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

    rim = bpy.data.lights.new("Rim", "SUN")
    rim.energy = 1.4
    rim.color = hex_rgb("#7FF3FF")[:3]
    ro = bpy.data.objects.new("Rim", rim)
    scene.collection.objects.link(ro)
    d2 = Vector((-0.4, -1.0, -0.35)).normalized()  # contraluz vindo de trás (norte da tela)
    ro.rotation_euler = d2.to_track_quat("-Z", "Y").to_euler()


def toon_material(name: str, base: str, shadow: str, light: str, spec: float = 0.6,
                  spec_size: float = 0.25, rim: float = 0.35, paint: float = 0.07,
                  emission: str | None = None, emission_strength: float = 0.0,
                  top: tuple[str, str, str] | None = None, top_threshold: float = 0.55,
                  radial_normal: bool = False, paint_stretch: tuple[float, float, float] = (1.0, 1.0, 1.0),
                  paint_scale: float = 9.0) -> bpy.types.Material:
    """Material toon pintado: rampa (sombra→base→luz) sobre a luz recebida + especular + rim."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N = nt.nodes.new
    L = nt.links.new
    out = N("ShaderNodeOutputMaterial")

    diff = N("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1, 1, 1, 1)
    if radial_normal:
        # folhagem: normal radial a partir da origem do objeto (copa lê como volume pintado)
        tc = N("ShaderNodeTexCoord")
        vt = N("ShaderNodeVectorTransform")
        vt.vector_type = "NORMAL"
        vt.convert_from = "OBJECT"
        vt.convert_to = "WORLD"
        L(tc.outputs["Object"], vt.inputs[0])
        nrm = N("ShaderNodeVectorMath")
        nrm.operation = "NORMALIZE"
        L(vt.outputs[0], nrm.inputs[0])
        L(nrm.outputs[0], diff.inputs["Normal"])
    radial = nrm.outputs[0] if radial_normal else None
    s2r = N("ShaderNodeShaderToRGB")
    L(diff.outputs[0], s2r.inputs[0])
    bw = N("ShaderNodeRGBToBW")
    L(s2r.outputs[0], bw.inputs[0])

    # variação de pincelada: ruído desloca o limiar das bandas
    tex = N("ShaderNodeTexCoord")
    noise = N("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = paint_scale
    noise.inputs["Detail"].default_value = 3.0
    stretch = N("ShaderNodeVectorMath")
    stretch.operation = "MULTIPLY"
    stretch.inputs[1].default_value = paint_stretch
    L(tex.outputs["Object"], stretch.inputs[0])
    L(stretch.outputs[0], noise.inputs["Vector"])
    nmap = N("ShaderNodeMapRange")
    nmap.inputs["To Min"].default_value = -paint
    nmap.inputs["To Max"].default_value = paint
    L(noise.outputs["Fac"], nmap.inputs["Value"])
    add = N("ShaderNodeMath")
    add.operation = "ADD"
    L(bw.outputs[0], add.inputs[0])
    L(nmap.outputs[0], add.inputs[1])

    ramp = N("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "EASE"
    els = ramp.color_ramp.elements
    els[0].position = 0.08
    els[0].color = hex_rgb(shadow)
    els[1].position = 0.42
    els[1].color = hex_rgb(base)
    e3 = els.new(0.9)
    e3.color = hex_rgb(light)
    L(add.outputs[0], ramp.inputs[0])

    # especular estilizado
    gl = N("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = spec_size
    if radial is not None:
        L(radial, gl.inputs["Normal"])
    s2r2 = N("ShaderNodeShaderToRGB")
    L(gl.outputs[0], s2r2.inputs[0])
    bw2 = N("ShaderNodeRGBToBW")
    L(s2r2.outputs[0], bw2.inputs[0])
    sramp = N("ShaderNodeMapRange")
    sramp.inputs["From Min"].default_value = 0.55
    sramp.inputs["From Max"].default_value = 0.75
    sramp.inputs["To Max"].default_value = spec
    L(bw2.outputs[0], sramp.inputs["Value"])

    # rim (fresnel) — leve, frio
    lw = N("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    if radial is not None:
        L(radial, lw.inputs["Normal"])
    rramp = N("ShaderNodeMapRange")
    rramp.inputs["From Min"].default_value = 0.55
    rramp.inputs["From Max"].default_value = 0.8
    rramp.inputs["To Max"].default_value = rim
    L(lw.outputs["Facing"], rramp.inputs["Value"])

    color_src = ramp.outputs["Color"]
    if top:
        # superfícies voltadas para cima recebem outra rampa (musgo sobre pedra, neve etc.)
        tramp = N("ShaderNodeValToRGB")
        tramp.color_ramp.interpolation = "EASE"
        te = tramp.color_ramp.elements
        te[0].position, te[0].color = 0.08, hex_rgb(top[0])
        te[1].position, te[1].color = 0.42, hex_rgb(top[1])
        te.new(0.9).color = hex_rgb(top[2])
        L(add.outputs[0], tramp.inputs[0])
        geo = N("ShaderNodeNewGeometry")
        sep = N("ShaderNodeSeparateXYZ")
        L(geo.outputs["Normal"], sep.inputs[0])
        jit = N("ShaderNodeMath")
        jit.operation = "ADD"
        L(sep.outputs["Z"], jit.inputs[0])
        L(nmap.outputs[0], jit.inputs[1])
        tm = N("ShaderNodeMapRange")
        tm.inputs["From Min"].default_value = top_threshold
        tm.inputs["From Max"].default_value = top_threshold + 0.08
        L(jit.outputs[0], tm.inputs["Value"])
        tmix = N("ShaderNodeMix")
        tmix.data_type = "RGBA"
        L(tm.outputs[0], tmix.inputs["Factor"])
        L(ramp.outputs["Color"], tmix.inputs[6])
        L(tramp.outputs["Color"], tmix.inputs[7])
        color_src = tmix.outputs[2]

    mix_spec = N("ShaderNodeMix")
    mix_spec.data_type = "RGBA"
    mix_spec.blend_type = "ADD"
    L(sramp.outputs[0], mix_spec.inputs["Factor"])
    L(color_src, mix_spec.inputs[6])
    mix_spec.inputs[7].default_value = (1, 1, 1, 1)

    mix_rim = N("ShaderNodeMix")
    mix_rim.data_type = "RGBA"
    mix_rim.blend_type = "ADD"
    L(rramp.outputs[0], mix_rim.inputs["Factor"])
    L(mix_spec.outputs[2], mix_rim.inputs[6])
    mix_rim.inputs[7].default_value = hex_rgb("#7FF3FF")

    em = N("ShaderNodeEmission")
    L(mix_rim.outputs[2], em.inputs["Color"])
    em.inputs["Strength"].default_value = 1.0
    final = em
    if emission:
        em2 = N("ShaderNodeEmission")
        em2.inputs["Color"].default_value = hex_rgb(emission)
        em2.inputs["Strength"].default_value = emission_strength
        addsh = N("ShaderNodeAddShader")
        L(em.outputs[0], addsh.inputs[0])
        L(em2.outputs[0], addsh.inputs[1])
        final = addsh
    L(final.outputs[0], out.inputs["Surface"])
    return mat


def emission_material(name: str, color: str, strength: float = 2.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = hex_rgb(color)
    em.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def render_to(scene: bpy.types.Scene, path: str) -> None:
    # caminho absoluto: o Blender resolve caminhos relativos a partir da raiz do disco
    scene.render.filepath = str(Path(path).resolve())
    bpy.ops.render.render(write_still=True)

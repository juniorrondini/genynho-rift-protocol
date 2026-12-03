"""Modelo procedural do Genynho de corpo inteiro (executa dentro do Blender).

Cabeça: proporções medidas em docs/reference/genynho-reference.png (H = altura da cabeça de
referência; frações de H). Corpo: referência de corpo inteiro do mascote (docs/ART_DIRECTION.md §4).

Hierarquia:
  Genynho (empty raiz: posição no chão + rotação de direção)
   └─ Model (escala S)
       └─ Pivot (flutuação, inclinação, squash & stretch; origem na base do tronco)
           ├─ Torso (ovo azul + faixas), BadgeHex/BadgeG, Neck, Jet (espirais)
           ├─ ShoulderP/N → Elbow → Wrist (braços articulados, luvas, punhos)
           └─ Head (escala HEAD_SCALE) → Body (casca), Frame, Eyes, EyesHappy, Smile, Button
"""
from __future__ import annotations

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import blender_common as bc

H = 0.78           # altura de referência da cabeça (construída nesta escala e reduzida)
W0 = 1.48 * H      # largura na base
W1 = 0.84 * H      # largura no topo
DEPTH_RATIO = 0.74  # profundidade / largura (vista lateral não existe na referência: escolha de design)


def _superellipse(a: float, b: float, n: float, count: int) -> list[tuple[float, float]]:
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        c, s = math.cos(t), math.sin(t)
        x = a * math.copysign(abs(c) ** (2 / n), c)
        y = b * math.copysign(abs(s) ** (2 / n), s)
        pts.append((x, y))
    return pts


def _link(obj: bpy.types.Object, parent: bpy.types.Object | None) -> bpy.types.Object:
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _mesh_obj(name: str, bm: bmesh.types.BMesh, parent, mat) -> bpy.types.Object:
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    return _link(ob, parent)


def build_body(parent, mat) -> bpy.types.Object:
    """Gaiola de anéis (superelipse) + subdivisão = corpo trapezoidal macio."""
    n_ring = 48
    rings = [  # (fração da largura de base->topo, z, encolhimento)
        (0.0, 0.0, 0.80),
        (0.0, 0.05 * H, 0.97),
        (0.06, 0.14 * H, 1.0),
        (0.94, 0.90 * H, 1.0),
        (1.0, 0.985 * H, 0.90),
        (1.0, 1.0 * H, 0.55),
    ]
    bm = bmesh.new()
    loops = []
    for frac, z, shrink in rings:
        w = (W0 + (W1 - W0) * frac) * 0.5 * shrink
        d = w * DEPTH_RATIO
        loops.append([bm.verts.new((x, y, z)) for x, y in _superellipse(w, d, 3.4, n_ring)])
    for a, b in zip(loops, loops[1:]):
        for i in range(n_ring):
            j = (i + 1) % n_ring
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bot = bm.verts.new((0, 0, 0))
    top = bm.verts.new((0, 0, H))
    for i in range(n_ring):
        j = (i + 1) % n_ring
        bm.faces.new((loops[0][j], loops[0][i], bot))
        bm.faces.new((loops[-1][i], loops[-1][j], top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = _mesh_obj("Body", bm, parent, mat)
    sub = ob.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 3
    return ob


def _rounded_polygon(pts: list[tuple[float, float]], r: float, segs: int = 10) -> list[tuple[float, float]]:
    out = []
    n = len(pts)
    for i in range(n):
        p = Vector(pts[i])
        a = Vector(pts[i - 1])
        b = Vector(pts[(i + 1) % n])
        u = (a - p).normalized()
        v = (b - p).normalized()
        ang = math.acos(max(-1.0, min(1.0, u.dot(v))))
        half = ang / 2
        d = r / math.tan(half)
        t1 = p + u * d
        bis = (u + v).normalized()
        c = p + bis * (r / math.sin(half))
        a1 = math.atan2(t1.y - c.y, t1.x - c.x)
        t2 = p + v * d
        a2 = math.atan2(t2.y - c.y, t2.x - c.x)
        da = a2 - a1
        while da > math.pi:
            da -= 2 * math.pi
        while da < -math.pi:
            da += 2 * math.pi
        for k in range(segs + 1):
            ang_k = a1 + da * k / segs
            out.append((c.x + r * math.cos(ang_k), c.y + r * math.sin(ang_k)))
    return out


def _resample(pts: list[tuple[float, float]], count: int) -> list[Vector]:
    vs = [Vector(p) for p in pts] + [Vector(pts[0])]
    seg = [(vs[i + 1] - vs[i]).length for i in range(len(vs) - 1)]
    total = sum(seg)
    out = []
    acc_i, acc_len = 0, 0.0
    for k in range(count):
        target = total * k / count
        while acc_len + seg[acc_i] < target:
            acc_len += seg[acc_i]
            acc_i += 1
        t = (target - acc_len) / seg[acc_i] if seg[acc_i] > 0 else 0
        out.append(vs[acc_i].lerp(vs[acc_i + 1], t))
    return out


def _frame_outline(hw_bot: float, hw_top: float, z_bot: float, z_top: float, r: float,
                   notch_d: float, notch_w: float) -> list[tuple[float, float]]:
    """Trapézio arredondado (x, z) com entalhes no centro das bordas superior e inferior."""
    poly = [(-hw_bot, z_bot), (hw_bot, z_bot), (hw_top, z_top), (-hw_top, z_top)]
    pts = _resample(_rounded_polygon(poly, r), 220)
    mid = (z_bot + z_top) / 2
    out = []
    for p in pts:
        x, z = p.x, p.y
        if abs(x) < notch_w:
            bump = 0.5 * (1 + math.cos(math.pi * x / notch_w))
            if z > mid and z > z_top - r * 1.2:
                z -= notch_d * bump
            elif z < mid and z < z_bot + r * 1.2:
                z += notch_d * bump
        out.append((x, z))
    return out


def _flat_ring(name, outer, inner, parent, mat, y=-2.0) -> bpy.types.Object:
    bm = bmesh.new()
    o = [bm.verts.new((p[0], y, p[1])) for p in outer]
    i_ = [bm.verts.new((p[0], y, p[1])) for p in inner]
    n = len(o)
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((o[k], o[j], i_[j], i_[k]))
    return _mesh_obj(name, bm, parent, mat)


def _flat_shape(name, outline, parent, mat, y=-2.0) -> bpy.types.Object:
    bm = bmesh.new()
    vs = [bm.verts.new((p[0], y, p[1])) for p in outline]
    bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    return _mesh_obj(name, bm, parent, mat)


def _stroke_obj(name, center, width, parent, mat, y=-2.0) -> bpy.types.Object:
    """Traço como faixa de quads + tampas em leque (sem n-gonos côncavos)."""
    pts = [Vector(p) for p in center]
    bm = bmesh.new()
    left, right = [], []
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        t = (b - a).normalized()
        nrm = Vector((-t.y, t.x)) * (width / 2)
        left.append(bm.verts.new(((p + nrm).x, y, (p + nrm).y)))
        right.append(bm.verts.new(((p - nrm).x, y, (p - nrm).y)))
    for i in range(len(pts) - 1):
        bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))
    for end, sign, idx in ((pts[-1], 1, -1), (pts[0], -1, 0)):
        t = (pts[-1] - pts[-2]).normalized() if sign > 0 else (pts[1] - pts[0]).normalized()
        nrm = Vector((-t.y, t.x))
        c = bm.verts.new((end.x, y, end.y))
        prev = left[idx] if sign > 0 else right[idx]
        for k in range(1, 9):
            ang = math.pi * k / 8
            if sign > 0:
                q = end + (nrm * math.cos(ang) + t * math.sin(ang)) * (width / 2)
            else:
                q = end + (-nrm * math.cos(ang) - t * math.sin(ang)) * (width / 2)
            v = right[idx] if (k == 8 and sign > 0) else (left[idx] if (k == 8 and sign < 0) else bm.verts.new((q.x, y, q.y)))
            bm.faces.new((c, prev, v) if sign > 0 else (c, prev, v))
            prev = v
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return _mesh_obj(name, bm, parent, mat)


def _project_onto(ob, target, offset: float, thickness: float) -> None:
    """Projeta a peça plana (no plano y=-2) sobre a frente do corpo e dá espessura."""
    sw = ob.modifiers.new("Wrap", "SHRINKWRAP")
    sw.wrap_method = "PROJECT"
    sw.use_project_y = True
    sw.use_negative_direction = True
    sw.use_positive_direction = True
    sw.target = target
    sw.offset = offset
    so = ob.modifiers.new("Thick", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1.0
    sub = ob.modifiers.new("Smooth", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 2


def _ensure_face_normals_front(ob) -> None:
    me = ob.data
    if me.polygons and me.polygons[0].normal.y > 0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(me)
        bm.free()


# ================================================================ corpo inteiro (mascote de corpo)
# Referência de corpo inteiro enviada pelo usuário (2026-12-03): cabeça trapezoidal com o rosto,
# pescoço metálico, tronco em ovo azul com faixas brancas em V e emblema "G" hexagonal,
# braços cinza articulados com luvas brancas e punhos laranja, flutuação por jato espiral azul.
# Medidas "nominais" abaixo; o empty Model aplica a escala S para o tamanho de jogo.
S = 1.5                  # escala nominal -> tiles (personagem ~1,6 tile de altura)
HEAD_H = 0.36            # altura nominal da cabeça (a cabeça é construída em H e reduzida)
HEAD_SCALE = HEAD_H / H
BODY_H = 0.50            # altura do tronco em ovo
BODY_R = 0.22            # raio do tronco (meia-largura)
BODY_DEPTH = 0.90        # profundidade/largura do tronco
NECK = 0.035
HOVER_N = 0.13           # altura de flutuação nominal (o jato ocupa esse vão)
SHOULDER_H = 0.74        # ombro, fração de BODY_H
HEAD_Z = BODY_H + NECK
TOTAL_N = HOVER_N + HEAD_Z + HEAD_H + 0.04   # altura nominal total (com botão)
TOTAL = TOTAL_N * S       # altura total em tiles
HEAD_CENTER = (HOVER_N + HEAD_Z + HEAD_H * 0.5) * S


def egg_radius(h: float) -> float:
    """Raio do tronco na altura relativa h (0 = base, 1 = topo)."""
    phi = math.acos(max(-1.0, min(1.0, 1.0 - 2.0 * h)))
    return math.sin(phi) * BODY_R * (1.0 + 0.10 * math.cos(phi))


def _chevron(theta: float) -> float:
    """Queda da faixa em V: máxima na frente (theta=0), nula nas costas."""
    return 0.13 * max(0.0, 1.0 - abs(theta) / (math.pi * 0.55))


# faixas brancas: (h_baixo(theta), h_cima(theta)) em fração de BODY_H
BANDS = (
    (lambda th: 0.87, lambda th: 0.995),                                   # colarinho
    (lambda th: 0.56 - _chevron(th), lambda th: 0.68 - _chevron(th)),      # faixa larga em V
    (lambda th: 0.44 - 0.8 * _chevron(th), lambda th: 0.48 - 0.8 * _chevron(th)),  # filete
    (lambda th: 0.17, lambda th: 0.20),                                    # filete inferior
)


def _band_strip(name: str, parent, mat, lo_fn, hi_fn, cols: int = 256, rows: int = 6) -> bpy.types.Object:
    """Faixa como superfície própria colada ao ovo: bordas lisas (sem degraus de faces)."""
    bm = bmesh.new()
    grid = []
    for i in range(cols):
        a = 2 * math.pi * i / cols
        cx, cy = math.cos(a), BODY_DEPTH * math.sin(a)
        theta = math.atan2(cx, -cy)
        lo, hi = lo_fn(theta), hi_fn(theta)
        col = []
        for j in range(rows + 1):
            h = lo + (hi - lo) * j / rows
            r = egg_radius(h) * 1.004 + 0.0012
            col.append(bm.verts.new((r * cx, r * cy, h * BODY_H)))
        grid.append(col)
    for i in range(cols):
        i2 = (i + 1) % cols
        for j in range(rows):
            bm.faces.new((grid[i][j], grid[i2][j], grid[i2][j + 1], grid[i][j + 1]))
    for f in bm.faces:
        c = f.calc_center_median()
        if f.normal.dot(Vector((c.x, c.y, 0.0))) < 0:
            f.normal_flip()
    return _mesh_obj(name, bm, parent, mat)


def build_torso(parent, blue, white) -> bpy.types.Object:
    seg_u, seg_v = 128, 96
    bm = bmesh.new()
    rings = []
    for k in range(1, seg_v):
        h = k / seg_v
        phi = math.pi * h
        z = BODY_H * (1 - math.cos(phi)) / 2
        r = math.sin(phi) * BODY_R * (1.0 + 0.10 * math.cos(phi))
        rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / seg_u),
                                    r * BODY_DEPTH * math.sin(2 * math.pi * i / seg_u), z)) for i in range(seg_u)])
    for a, b in zip(rings, rings[1:]):
        for i in range(seg_u):
            j = (i + 1) % seg_u
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bot = bm.verts.new((0, 0, 0))
    top = bm.verts.new((0, 0, BODY_H))
    for i in range(seg_u):
        j = (i + 1) % seg_u
        bm.faces.new((rings[0][j], rings[0][i], bot))
        bm.faces.new((rings[-1][i], rings[-1][j], top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = _mesh_obj("Torso", bm, parent, blue)
    for k, (lo, hi) in enumerate(BANDS):
        _band_strip(f"Band{k}", parent, white, lo, hi)
    return ob


def _prim(name: str, kind: str, parent, mat, size, loc=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0),
          subsurf: int = 0) -> bpy.types.Object:
    """Esfera (size=raio) ou cilindro (size=(raio, comprimento), descendo de z=0 a -comprimento)."""
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=size)
    else:
        r, length = size
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=24, radius1=r, radius2=r,
                              depth=length, matrix=Matrix.Translation((0, 0, -length / 2)))
    ob = _mesh_obj(name, bm, parent, mat)
    ob.location = loc
    ob.scale = scale
    if subsurf:
        sub = ob.modifiers.new("Subsurf", "SUBSURF")
        sub.levels = subsurf
        sub.render_levels = subsurf
    return ob


def _empty(name: str, parent, loc=(0.0, 0.0, 0.0)) -> bpy.types.Object:
    e = _link(bpy.data.objects.new(name, None), parent)
    e.location = loc
    return e


def build_arm(pivot, side: str, grey, white, orange) -> dict:
    sx = 1.0 if side == "P" else -1.0
    zs = SHOULDER_H * BODY_H
    sh = _empty(f"Shoulder{side}", pivot, (sx * (egg_radius(SHOULDER_H) + 0.004), 0.0, zs))
    _prim(f"ShoulderBall{side}", "sphere", sh, grey, 0.046)
    _prim(f"UpperArm{side}", "cyl", sh, grey, (0.024, 0.10))
    el = _empty(f"Elbow{side}", sh, (0, 0, -0.10))
    _prim(f"ElbowBall{side}", "sphere", el, grey, 0.030)
    _prim(f"Forearm{side}", "cyl", el, grey, (0.022, 0.085))
    wr = _empty(f"Wrist{side}", el, (0, 0, -0.085))
    _prim(f"Cuff{side}", "cyl", wr, orange, (0.036, 0.030), loc=(0, 0, 0.010), subsurf=1)
    _prim(f"Hand{side}", "sphere", wr, white, 0.050, loc=(0, 0, -0.050), scale=(0.82, 0.68, 1.05))
    _prim(f"Thumb{side}", "sphere", wr, white, 0.021, loc=(-sx * 0.004, -0.032, -0.034), scale=(1.0, 1.0, 1.4))
    set_arm(sh, el, side, *ARM_REST)
    return {f"shoulder{side}": sh, f"elbow{side}": el, f"wrist{side}": wr}


# pose de descanso do braço: (balanço p/ frente, abertura lateral, flexão p/ frente, flexão lateral) em graus
ARM_REST = (0.0, 24.0, 14.0, -6.0)


def set_arm(sh, el, side: str, swing: float, out: float, bend: float, bend_side: float = 0.0) -> None:
    """Ombro: swing>0 leva a mão para a frente (-Y); out>0 abre para fora do corpo.
    Cotovelo: bend>0 dobra o antebraço para a frente; bend_side>0 dobra para cima/fora."""
    sx = 1.0 if side == "P" else -1.0
    sh.rotation_euler = (math.radians(-swing), math.radians(-sx * out), 0.0)
    el.rotation_euler = (math.radians(-bend), math.radians(-sx * bend_side), 0.0)


def build_jet(pivot, mat) -> bpy.types.Object:
    """Jato de flutuação: duas espirais emissivas afinando até o chão (giram na animação)."""
    jet = _empty("Jet", pivot)
    for k, phase in enumerate((0.0, math.pi)):
        cu = bpy.data.curves.new(f"JetCurve{k}", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 0.011
        cu.bevel_resolution = 3
        sp = cu.splines.new("POLY")
        n = 64
        sp.points.add(n - 1)
        for i in range(n):
            t = i / (n - 1)
            ang = phase + 2 * math.pi * 1.6 * t
            rad = 0.105 * (1 - t) + 0.025 * t
            sp.points[i].co = (rad * math.cos(ang), rad * math.sin(ang) * BODY_DEPTH, 0.01 - (HOVER_N - 0.02) * t, 1.0)
            sp.points[i].radius = 1.0 - 0.65 * t
        ob = bpy.data.objects.new(f"JetSpiral{k}", cu)
        ob.data.materials.append(mat)
        _link(ob, jet)
    return jet


def build_badge(torso, pivot, white) -> None:
    """Emblema hexagonal com "G" no peito (lado direito de quem olha)."""
    cx, cz, r = 0.075, 0.74 * BODY_H, 0.047
    hexo = [(cx + r * math.sin(math.pi / 3 * k), cz + r * math.cos(math.pi / 3 * k)) for k in range(6)]
    hexi = [(cx + (r - 0.009) * math.sin(math.pi / 3 * k), cz + (r - 0.009) * math.cos(math.pi / 3 * k)) for k in range(6)]
    ring = _flat_ring("BadgeHex", _resample(_rounded_polygon(hexo, 0.006, 4), 72),
                      _resample(_rounded_polygon(hexi, 0.004, 4), 72), pivot, white)
    _ensure_face_normals_front(ring)
    _project_onto(ring, torso, 0.002, 0.006)
    g_r = 0.019
    arc = [(cx + g_r * math.cos(a), cz + g_r * math.sin(a))
           for a in [math.radians(40 + (360 - 40 - 20) * k / 20) for k in range(21)]]
    arc.append((cx + g_r * 0.25, cz + g_r * math.sin(math.radians(-20))))
    g = _stroke_obj("BadgeG", arc, 0.008, pivot, white)
    _ensure_face_normals_front(g)
    _project_onto(g, torso, 0.002, 0.006)


def build(scene) -> dict[str, bpy.types.Object]:
    white = bc.toon_material("GenWhite", "#F4F6FA", "#AEB9CF", "#FFFFFF", spec=0.55, spec_size=0.22, rim=0.28)
    orange = bc.toon_material("GenOrange", "#FF7A1A", "#C9500A", "#FFB066", spec=0.5, spec_size=0.25, rim=0.2)
    blue = bc.toon_material("GenBlue", "#1E5BFF", "#1238B8", "#7FA4FF", spec=0.6, spec_size=0.2, rim=0.15,
                            emission="#1E5BFF", emission_strength=0.25)
    button = bc.toon_material("GenButton", "#1E5BFF", "#1238B8", "#8FB0FF", spec=0.85, spec_size=0.18, rim=0.2,
                              emission="#3D8BFF", emission_strength=0.35)
    body_blue = bc.toon_material("GenBodyBlue", "#2458E8", "#15339C", "#79A0FF", spec=0.7, spec_size=0.2, rim=0.25)
    grey = bc.toon_material("GenMetal", "#B4BCC9", "#69738A", "#F2F5FA", spec=0.8, spec_size=0.15, rim=0.3)
    jet_mat = bc.emission_material("GenJet", "#4FA8FF", 2.4)

    root = _link(bpy.data.objects.new("Genynho", None), None)
    model = _empty("Model", root)
    model.scale = (S, S, S)
    pivot = _empty("Pivot", model, (0, 0, HOVER_N))
    parts: dict[str, bpy.types.Object] = {"root": root, "model": model, "pivot": pivot}

    torso = build_torso(pivot, body_blue, white)
    parts["torso"] = torso
    build_badge(torso, pivot, white)
    # pescoço: haste metálica com dois anéis
    _prim("Neck", "cyl", pivot, grey, (0.030, NECK + 0.05), loc=(0, 0, HEAD_Z + 0.02))
    for k, z in enumerate((BODY_H + 0.012, HEAD_Z - 0.008)):
        _prim(f"NeckRing{k}", "cyl", pivot, grey, (0.040 - 0.006 * k, 0.014), loc=(0, 0, z + 0.007), subsurf=1)
    parts.update(build_arm(pivot, "P", grey, white, orange))
    parts.update(build_arm(pivot, "N", grey, white, orange))
    parts["jet"] = build_jet(pivot, jet_mat)

    # cabeça: modelo original (rosto do mascote) construído em H e reduzido
    head = _empty("Head", pivot, (0, 0, HEAD_Z - 0.012))
    head.scale = (HEAD_SCALE, HEAD_SCALE, HEAD_SCALE)
    parts["head"] = head
    shell = build_body(head, white)
    frame_outer = _frame_outline(0.607 * H, 0.415 * H, 0.205 * H, 0.845 * H, 0.10 * H, 0.05 * H, 0.17 * H)
    frame_inner = _frame_outline(0.500 * H, 0.350 * H, 0.310 * H, 0.730 * H, 0.06 * H, 0.045 * H, 0.15 * H)
    frame = _flat_ring("Frame", frame_outer, frame_inner, head, orange)
    _ensure_face_normals_front(frame)
    _project_onto(frame, shell, 0.002, 0.030)
    parts["body"] = shell
    parts["frame"] = frame
    ew, eh, ex, ez = 0.105 * H, 0.092 * H, 0.180 * H, 0.590 * H
    for side, sx in (("L", -1), ("R", 1)):
        sq = [(sx * ex - ew / 2, ez - eh / 2), (sx * ex + ew / 2, ez - eh / 2),
              (sx * ex + ew / 2, ez + eh / 2), (sx * ex - ew / 2, ez + eh / 2)]
        eye = _flat_shape(f"Eye{side}", _rounded_polygon(sq, 0.018 * H, 6), head, blue)
        _ensure_face_normals_front(eye)
        _project_onto(eye, shell, 0.003, 0.014)
        parts[f"eye{side}"] = eye
        arc = [(sx * ex + (k / 8 - 0.5) * ew * 1.3,
                ez - eh * 0.25 + math.sin(math.pi * k / 8) * eh * 0.55) for k in range(9)]
        happy = _stroke_obj(f"EyeHappy{side}", arc, 0.028 * H, head, blue)
        _ensure_face_normals_front(happy)
        _project_onto(happy, shell, 0.003, 0.014)
        happy.hide_render = True
        parts[f"happy{side}"] = happy
    smile_c = [((k / 12 - 0.5) * 0.34 * H, 0.425 * H + ((k / 12 - 0.5) * 2) ** 2 * 0.060 * H) for k in range(13)]
    smile = _stroke_obj("Smile", smile_c, 0.048 * H, head, blue)
    _ensure_face_normals_front(smile)
    _project_onto(smile, shell, 0.003, 0.014)
    parts["smile"] = smile
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=0.18 * H)
    btn = _mesh_obj("Button", bm, head, button)
    btn.location = (0, 0, H - 0.035 * H)
    btn.scale = (1.0, 0.95, 0.78)
    parts["button"] = btn
    return parts


def _stroke(center: list[tuple[float, float]], width: float) -> list[tuple[float, float]]:
    """Contorno de um traço com pontas arredondadas ao longo de uma polilinha."""
    left, right = [], []
    pts = [Vector(p) for p in center]
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        t = (b - a).normalized()
        nrm = Vector((-t.y, t.x)) * (width / 2)
        left.append(p + nrm)
        right.append(p - nrm)
    cap_end, cap_start = [], []
    for k in range(1, 8):
        ang = math.pi * k / 8
        t = (pts[-1] - pts[-2]).normalized()
        nrm = Vector((-t.y, t.x))
        cap_end.append(pts[-1] + (nrm * math.cos(ang) + t * math.sin(ang)) * (width / 2))
        t0 = (pts[1] - pts[0]).normalized()
        n0 = Vector((-t0.y, t0.x))
        cap_start.append(pts[0] + (-n0 * math.cos(ang) - t0 * math.sin(ang)) * (width / 2))
    outline = left + cap_end + list(reversed(right)) + cap_start
    return [(v.x, v.y) for v in outline]

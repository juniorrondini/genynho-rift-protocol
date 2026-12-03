"""Modelo procedural do Genynho (executa dentro do Blender).

Proporções medidas em docs/reference/genynho-reference.png (altura do corpo H = 560 px na
referência). Todas as medidas abaixo são frações de H.

Hierarquia:
  Genynho (empty raiz: posição no chão + rotação de direção)
   └─ Pivot (empty: flutuação, inclinação, squash & stretch; origem na base do corpo)
       ├─ Body, Frame, Eyes(L/R), EyesHappy(L/R), Smile, Button
"""
from __future__ import annotations

import math

import bmesh
import bpy
from mathutils import Vector

import blender_common as bc

H = 0.78           # altura do corpo em unidades (1 unidade = 1 tile)
W0 = 1.48 * H      # largura na base
W1 = 0.84 * H      # largura no topo
DEPTH_RATIO = 0.74  # profundidade / largura (vista lateral não existe na referência: escolha de design)
HOVER = 0.10       # altura de flutuação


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


def build(scene) -> dict[str, bpy.types.Object]:
    white = bc.toon_material("GenWhite", "#F4F6FA", "#AEB9CF", "#FFFFFF", spec=0.55, spec_size=0.22, rim=0.28)
    orange = bc.toon_material("GenOrange", "#FF7A1A", "#C9500A", "#FFB066", spec=0.5, spec_size=0.25, rim=0.2)
    blue = bc.toon_material("GenBlue", "#1E5BFF", "#1238B8", "#7FA4FF", spec=0.6, spec_size=0.2, rim=0.15,
                            emission="#1E5BFF", emission_strength=0.25)
    button = bc.toon_material("GenButton", "#1E5BFF", "#1238B8", "#8FB0FF", spec=0.85, spec_size=0.18, rim=0.2,
                              emission="#3D8BFF", emission_strength=0.35)

    root = _link(bpy.data.objects.new("Genynho", None), None)
    pivot = _link(bpy.data.objects.new("Pivot", None), root)
    pivot.location = (0, 0, HOVER)

    body = build_body(pivot, white)
    # a peça facial é projetada no corpo avaliado (com subdivisão)
    frame_outer = _frame_outline(0.607 * H, 0.415 * H, 0.205 * H, 0.845 * H, 0.10 * H, 0.05 * H, 0.17 * H)
    frame_inner = _frame_outline(0.500 * H, 0.350 * H, 0.310 * H, 0.730 * H, 0.06 * H, 0.045 * H, 0.15 * H)
    frame = _flat_ring("Frame", frame_outer, frame_inner, pivot, orange)
    _ensure_face_normals_front(frame)
    _project_onto(frame, body, 0.002, 0.030)

    parts = {"root": root, "pivot": pivot, "body": body, "frame": frame}
    ew, eh, ex, ez = 0.105 * H, 0.092 * H, 0.180 * H, 0.590 * H
    for side, sx in (("L", -1), ("R", 1)):
        sq = [(sx * ex - ew / 2, ez - eh / 2), (sx * ex + ew / 2, ez - eh / 2),
              (sx * ex + ew / 2, ez + eh / 2), (sx * ex - ew / 2, ez + eh / 2)]
        eye = _flat_shape(f"Eye{side}", _rounded_polygon(sq, 0.018 * H, 6), pivot, blue)
        _ensure_face_normals_front(eye)
        _project_onto(eye, body, 0.003, 0.014)
        parts[f"eye{side}"] = eye
        # olhos "felizes" (arco ^) para vitória — escondidos por padrão
        arc = [(sx * ex + (k / 8 - 0.5) * ew * 1.3,
                ez - eh * 0.25 + math.sin(math.pi * k / 8) * eh * 0.55) for k in range(9)]
        happy = _stroke_obj(f"EyeHappy{side}", arc, 0.028 * H, pivot, blue)
        _ensure_face_normals_front(happy)
        _project_onto(happy, body, 0.003, 0.014)
        happy.hide_render = True
        parts[f"happy{side}"] = happy

    smile_c = [((k / 12 - 0.5) * 0.34 * H, 0.425 * H + ((k / 12 - 0.5) * 2) ** 2 * 0.060 * H) for k in range(13)]
    smile = _stroke_obj("Smile", smile_c, 0.048 * H, pivot, blue)
    _ensure_face_normals_front(smile)
    _project_onto(smile, body, 0.003, 0.014)
    parts["smile"] = smile

    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=0.18 * H, location=(0, 0, H - 0.035 * H))
    btn = bpy.context.active_object
    btn.name = "Button"
    btn.scale = (1.0, 0.95, 0.78)
    btn.data.materials.append(button)
    for p in btn.data.polygons:
        p.use_smooth = True
    btn.parent = pivot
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

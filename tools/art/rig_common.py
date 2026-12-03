"""Peças de modelagem compartilhadas pelos inimigos (executa dentro do Blender).

Hierarquia: raiz (gira para a direção) -> pivô (pose do corpo) -> peças/juntas. As peças são
criadas já em coordenadas locais do pai, então o pai deve estar na pose neutra ao montar.
"""
from __future__ import annotations

import bpy
from mathutils import Vector


def link(ob, parent=None):
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def empty(name: str, parent=None, location=(0.0, 0.0, 0.0)):
    e = link(bpy.data.objects.new(name, None), parent)
    e.location = location
    return e


def smooth(ob) -> None:
    for p in ob.data.polygons:
        p.use_smooth = True


def blob(name: str, mat, parent, location, scale, segments: int = 32, rings: int = 16):
    """Elipsoide suave (corpo, cabeça, segmentos)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1.0, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = scale
    ob.location = location
    ob.data.materials.append(mat)
    smooth(ob)
    ob.parent = parent
    return ob


def bar(name: str, mat, parent, a, b, r0: float, r1: float | None = None, vertices: int = 10):
    """Segmento afunilado de `a` a `b` (coordenadas locais do pai): pata, braço, chifre."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=r0, radius2=r0 if r1 is None else r1,
                                    depth=d.length, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.location = (a + b) * 0.5
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.data.materials.append(mat)
    smooth(ob)
    ob.parent = parent
    return ob


def crystal(name: str, mat, parent, base, direction, length: float, radius: float):
    """Prisma hexagonal pontudo (cristal de corrupção/silício) saindo de `base` em `direction`."""
    d = Vector(direction).normalized()
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=radius, radius2=0.0, depth=length, location=(0, 0, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.location = Vector(base) + d * length * 0.4
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.data.materials.append(mat)
    ob.parent = parent
    return ob


def emission_node(mat):
    """Nó de emissão animável do material (o de brilho próprio: o último criado)."""
    nodes = [n for n in mat.node_tree.nodes if n.type == "EMISSION"]
    return nodes[-1]

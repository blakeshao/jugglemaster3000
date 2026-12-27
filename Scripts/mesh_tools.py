"""Small Blender helpers for the desktop renderer's indexed mesh format."""
from pathlib import Path

import bpy
import numpy as np

ART = Path('Sources/Kendama/Artwork')


def slab(center, size, bevel, steps=3):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return soften(obj, bevel, steps)


def soften(obj, width, steps=3):
    edge = obj.modifiers.new("Rounded edges", "BEVEL")
    edge.width = width
    edge.segments = steps
    return obj


def drill(obj, center, depth, radius):
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=radius, depth=depth, location=center)
    modifier = obj.modifiers.new("Cord eye", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.object = bpy.context.object


def export(name, objects):
    packed, indices = {}, []
    graph = bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        mesh = obj.evaluated_get(graph).data
        mesh.calc_loop_triangles()
        transform = obj.matrix_world
        normals = transform.to_3x3().inverted().transposed()
        for tri in mesh.loop_triangles:
            for i, loop in zip(tri.vertices, tri.loops):
                normal = (normals @ mesh.corner_normals[loop].vector).normalized()
                vertex = (*(transform @ mesh.vertices[i].co), *normal)
                indices.append(packed.setdefault(vertex, len(packed)))
    assert 0 < len(packed) < 65536
    data = len(packed).to_bytes(4, 'little') + np.array(list(packed), '<f4').tobytes()
    (ART / (name + '.mesh')).write_bytes(data + np.array(indices, '<u2').tobytes())

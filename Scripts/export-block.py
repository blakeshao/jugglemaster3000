"""Export the concrete set. Run Blender -b --factory-startup -P Scripts/export-block.py."""
from math import pi, sqrt
from pathlib import Path
import struct

import bpy


# Coordinates are already in the renderer's Y-up frame, in millimetres.
def slab(center, size, bevel=1):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        edges = obj.modifiers.new("Cast edges", "BEVEL")
        edges.width = bevel
        edges.segments = 1
    return obj


def subtract(obj, tool):
    cut = obj.modifiers.new("Cut", "BOOLEAN")
    cut.operation = "DIFFERENCE"
    cut.object = tool


def cone(y0, y1, r0, r1, sides=64):
    # Align Blender's Z axis to +Y, then turn around Y to square the spike
    # with the grip. The bore and the cord hole must stay on that axis.
    bpy.ops.mesh.primitive_cone_add(
        vertices=sides, radius1=r0, radius2=r1, depth=y1-y0,
        location=(0, (y0+y1)/2, 0), rotation=(-pi/2, pi/4 if sides == 4 else 0, 0))
    obj = bpy.context.object
    axis = obj.matrix_world.to_3x3().col[2]
    assert abs(axis.y - 1) < 1e-6 and abs(axis.x) + abs(axis.z) < 1e-6
    return obj


def dish(obj, rim, axis):
    # Use the same 31 mm radius and rim centres as KenDesign.
    inset = sqrt(31**2 - rim**2)
    center = (axis * (35 + inset), 0, 0) if axis else (0, -110 - inset, 0)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=32, radius=31, location=center)
    subtract(obj, bpy.context.object)


def export(name, objects):
    # Split vertices at hard edges so the faces stay planar under moving light.
    vertices = {}
    indices = []
    graph = bpy.context.evaluated_depsgraph_get()
    for obj in objects:
        mesh = obj.evaluated_get(graph).data
        mesh.calc_loop_triangles()
        for tri in mesh.loop_triangles:
            normal = obj.matrix_world.to_3x3() @ tri.normal
            for i in tri.vertices:
                vertex = (*(obj.matrix_world @ mesh.vertices[i].co), *normal)
                indices.append(vertices.setdefault(vertex, len(vertices)))
    assert 0 < len(vertices) < 65536
    with (Path("Sources/Kendama/Artwork") / (name + ".mesh")).open("wb") as f:
        f.write(struct.pack("<I", len(vertices)))
        for v in vertices:
            f.write(struct.pack("<6f", *v))
        f.write(struct.pack(f"<{len(indices)}H", *indices))


# The 50 mm block clears the crosspiece while the spike seats at +6 mm.
block = slab((0, 0, 0), (50, 50, 50), 1.8)
subtract(block, cone(-26, -21, 12.6, 7.1))  # flared mouth
subtract(block, cone(-22, 6, 7.3, 4.1))    # spike
subtract(block, cone(5, 26, 1.6, 1.6))     # cord
export("Block", [block])

# Recessed column, stepped foot and square tapered spike.
column = slab((0, -51, 0), (19, 78, 19))
for side in (-1, 1):
    subtract(column, slab((0, -52, side * 10), (6, 46, 7), 0))
foot = slab((0, -102, 0), (34, 16, 34), 1.3)
dish(foot, 15.3, 0)
export("BlockKen", [
    cone(12, 50, 7.2, 3.4, sides=4),
    slab((0, -18, 0), (25, 10, 25)), column,
    slab((0, -86, 0), (24, 8, 24)),
    slab((0, -92, 0), (29, 6, 29)), foot,
])

beam = slab((0, 0, 0), (52, 28, 28))
bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.7, depth=32, location=(-2.52, 0, 0))
subtract(beam, bpy.context.object)
big = slab((-30, 0, 0), (10, 44.6, 44.6))
small = slab((30, 0, 0), (10, 40.8, 40.8))
dish(big, 21, -1)
dish(small, 19.1, 1)
export("BlockSarado", [beam, big, small])

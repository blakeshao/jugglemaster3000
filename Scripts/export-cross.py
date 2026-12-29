"""Beveled Latin cross for All Black and Angelic White, in game millimetres."""
from math import pi, sqrt
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).parent))
from mesh_tools import drill, export, soften


def cross():
    # One continuous bevel around the upright and arms, including the
    # four inside corners. The narrower spike fits inside the tama.
    # Widen the last few millimetres so the rim spans the ball's bore.
    end = [(29,8), (32,8.6), (34,10), (36,15), (40,15)]
    arm = [(x,-y) for x,y in end] + end[::-1]
    foot = [(y,-70-x) for x,y in end]
    right = foot[::-1] + [(8,-8)] + arm + [(8,8), (8,17)]
    outline = right + [(-x,y) for x,y in right[::-1]]
    n = len(outline)
    vertices = [(x,y,z) for z in (-6,6) for x,y in outline]
    faces = [tuple(reversed(range(n))), tuple(range(n,2*n))]
    for i in range(n):
        j = (i+1) % n
        faces.append((i,j,j+n,i+n))
    mesh = bpy.data.meshes.new("Cross")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Cross", mesh)
    bpy.context.collection.objects.link(obj)
    soften(obj, 1.2, 3)
    drill(obj, (-2.52,0,0), 16, 1.4)

    # Cut the same spherical seats as KenDesign through the narrow ends.
    inset = sqrt(31**2 - 14**2)
    for center in [(-40-inset,0,0), (40+inset,0,0), (0,-110-inset,0)]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=48, radius=31, location=center)
        dish = obj.modifiers.new("Cup", "BOOLEAN")
        dish.operation = "DIFFERENCE"
        dish.object = bpy.context.object
    return obj


def spike():
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=6, radius2=3.4, depth=34,
                                   location=(0,33,0), rotation=(-pi/2,pi/8,0))
    return soften(bpy.context.object, 1.6, 4)


export("Cross", [cross()])
export("CrossSpike", [spike()])

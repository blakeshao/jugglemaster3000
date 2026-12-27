"""Closed MacBook, magnetic charging plug and AC adapter. Dimensions in mm."""
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).parent))
from mesh_tools import export, slab, soften


def rounded_panel(name, center, size, radius, bevel):
    # The radius in plan is much larger than the chamfer through the thickness.
    w, h, d = size
    points = []
    for i in range(4):
        x = (w/2-radius) * (1 if i in (0,3) else -1)
        y = (h/2-radius) * (1 if i < 2 else -1)
        for j in range(13):
            a = (i + j/12)*pi/2
            points.append((x+radius*cos(a),y+radius*sin(a),-d/2))
    n = len(points)
    points += [(x,y,d/2) for x,y,z in points]
    faces = [tuple(reversed(range(n))),tuple(range(n,2*n))]
    for i in range(n):
        j = (i+1)%n
        faces.append((i,j,j+n,i+n))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    bpy.context.collection.objects.link(obj)
    return soften(obj, bevel, 5)


def sleeve(x, y, z, radius, length):
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=radius, depth=length,
                                       location=(x,y,z), rotation=(0,pi/2,0))
    return soften(bpy.context.object, .23)


def computer():
    # Stand the closed notebook on its short edge, hinge to the right.
    lid = rounded_panel("Lid", (0,-43.8,2.72), (92,132.4,2.16), 6, .72)
    seam = rounded_panel("Gasket", (0,-43.8,1.45), (91,131.4,.5), 5.7, .14)
    deck = rounded_panel("Base", (0,-43.8,-1.25), (92,132.4,5.1), 6, 1.05)
    hinge = slab((45.56,-43.8,1.48), (1.15,105,1.8), .46)
    base = [deck, seam, hinge]
    for x in (-37,37):
        for y in (-101,13.4):
            bpy.ops.mesh.primitive_cylinder_add(vertices=40,radius=3.35,depth=.9,location=(x,y,-4))
            base.append(soften(bpy.context.object,.24))
    # The white elbow leads the cable out parallel to the top edge.
    plug = slab((32.5,24.1,-1.06), (11.5,3.65,3.35), .82, 5)
    strain = sleeve(39.65,24.1,-1.06,1.38,3.6)
    export("Notebook", base + [plug,strain])
    export("NotebookLid", [lid])


def adapter():
    brick = rounded_panel("Power adapter", (0,0,0), (44,44,19), 5.2, 2.3)
    parts = [brick, sleeve(24.6,0,0,2.52,6), sleeve(29,0,0,1.56,3.6)]
    for x in (-14,-5):
        blade = slab((x,26.6,0), (1.12,11.8,4.65), .4, 4)
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=.75, depth=3,
                                           location=(x,30.15,0), rotation=(0,pi/2,0))
        bore = blade.modifiers.new("Blade hole", "BOOLEAN")
        bore.operation = "DIFFERENCE"
        bore.object = bpy.context.object
        parts.append(blade)
    export("Charger", parts)


computer()
adapter()

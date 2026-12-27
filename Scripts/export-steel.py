"""Generate the seamless steel ken, or the fuller resin casting with -- --jelly."""
from collections import Counter
from math import asin, cos, pi, sin, sqrt
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Vector
from mathutils.geometry import interpolate_bezier

jelly = "--jelly" in sys.argv
name = "Jelly" if jelly else "Steel"
neck = 9.2 if jelly else 6.1

# Profiles run outward from the joint in game millimetres. Start the
# widening of the handle well above the base and roll the edge underneath.
def grip(y):
    if jelly:
        return neck + 9.6 * (max(0, y - 35) / 72)**2.3
    return 6.1 + 13.4 * (max(0, y - 24) / 84.6)**2.2


def spike(y):
    if jelly:
        return neck - 5.8 * (y / 46.6)**1.2
    return 6.1 - 2.7 * (y / 46.6)**1.7


def bell(x, rim):
    if jelly:
        return neck + (rim + 1 - neck) * (x / 31.5)**2
    return 6.1 + (rim - 5.5) * (x / 33.8)**2.4


def curve(profile, a, b, end, steps):
    points = interpolate_bezier(Vector(profile[-1]), Vector(a), Vector(b), Vector(end), steps + 1)
    profile.extend(tuple(p) for p in points[1:-1])
    profile.append(end)


def dish(profile, end, rim):
    # Preserve the spherical catching surfaces from KenDesign.
    angle = asin(rim / 31)
    center = end + sqrt(31**2 - rim**2)
    for i in reversed(range(20)):
        profile.append((center - 31*cos(angle*i/20), 31*sin(angle*i/20)))


# Where the two turned profiles overlap, blend the squared depths before
# taking the square root. The blend and its first two derivatives vanish
# at the boundary, so the reflections run continuously onto each arm.
def depth_squared(x, y):
    a = bell(abs(x), 21 if x < 0 else 19.1)**2 - y*y
    b = (spike(y) if y > 0 else grip(-y))**2 - x*x
    blend = 220 if jelly else 132
    return max(a, b) + max(0, blend - abs(a-b))**3 / (6 * blend**2)


sides = 96
join = 20 if jelly else 17
vertices, faces = [], []
seams = {}


def arm(dx, dy, radius, end, steps):
    # Each quarter of the junction runs from a shared diagonal seam to
    # a circular section. Solve for the radius along each sample ray.
    def point(axial, lateral, z):
        return (dx*axial - dy*lateral, dy*axial + dx*lateral, z)

    previous = None

    def ring(coords, shared=False):
        nonlocal previous
        current = []
        for p in coords:
            index = len(vertices)
            if shared:
                index = seams.setdefault(tuple(round(v, 6) for v in p), index)
            if index == len(vertices):
                vertices.append(p)
            current.append(index)
        if len(current) == 1:
            current *= sides
        if previous is not None:
            for j in range(sides):
                face = previous[j-1], previous[j], current[j], current[j-1]
                faces.append(tuple(dict.fromkeys(face)))
        previous = current

    angles = [(cos(2*pi*j/sides), sin(2*pi*j/sides)) for j in range(sides)]
    for i in range(24):
        t = i / 24
        coords = []
        for u, v in angles:
            lo, hi = 0, 18 if jelly else 12
            for _ in range(24):
                r = (lo + hi) / 2
                p = point(t*join + (1-t)*abs(r*u), r*u, r*v)
                if p[2]**2 < depth_squared(p[0], p[1]):
                    lo = r
                else:
                    hi = r
            coords.append(p)
        ring(coords, shared=i == 0)

    profile = []
    for i in range(steps + 1):
        distance = join + (end-join)*i/steps
        profile.append((distance, radius(distance)))
    if dx:
        rim = 21 if dx < 0 else 19.1
        if jelly:
            curve(profile, (33.9, rim+2.95), (35.6, rim+1.35), (35, rim), 14)
        else:
            curve(profile, (34.65, rim+1.45), (35.6, rim+.65), (35, rim), 8)
        dish(profile, 35, rim)
    elif dy < 0:
        if jelly:
            curve(profile, (109.6, 19.6), (111, 17.1), (110, 15.3), 14)
        else:
            curve(profile, (110, 20), (110, 19), (110, 18), 8)
            curve(profile, (110, 16.4), (110.4, 16), (110, 15.3), 6)
        dish(profile, 110, 15.3)
    else:
        curve(profile, (48.6, 3.2), (50, 2), (50, 0), 10)
    for d, r in profile:
        ring([point(d, r*u, r*v) for u, v in angles] if r else [point(d, 0, 0)])


lip = 31.5 if jelly else 33.8
arm(-1, 0, lambda x: bell(x, 21), lip, 20)
arm(1, 0, lambda x: bell(x, 19.1), lip, 20)
arm(0, -1, grip, 107 if jelly else 108.6, 44)
arm(0, 1, spike, 46.6, 16)

mesh = bpy.data.meshes.new(name)
mesh.from_pydata(vertices, [], faces)
mesh.update()
for face in mesh.polygons:
    face.use_smooth = True
obj = bpy.data.objects.new(name, mesh)
bpy.context.collection.objects.link(obj)
bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.35, depth=26, location=(-2.52, 0, 0))
obj.modifiers.new("Planar faces around the bore", "TRIANGULATE")
drill = obj.modifiers.new("Cord eye", "BOOLEAN")
drill.operation = "DIFFERENCE"
drill.object = bpy.context.object
mesh = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
mesh.calc_loop_triangles()

# Every edge, including the seams and the drilled hole, must join two faces.
edges = Counter(tuple(sorted(edge)) for tri in mesh.loop_triangles for edge in tri.edge_keys)
assert all(count == 2 for count in edges.values()), "Open or overlapping surface"

# Split only for rendering, after smoothing the complete surface. Both
# sides of the cut retain the same normals and positions.
normals = mesh.corner_normals
for suffix, cups in (("Ken", False), ("Sarado", True)):
    packed, indices = {}, []
    for tri in mesh.loop_triangles:
        if (abs(tri.center.x) > join) != cups:
            continue
        for i, loop in zip(tri.vertices, tri.loops):
            vertex = (*mesh.vertices[i].co, *normals[loop].vector)
            indices.append(packed.setdefault(vertex, len(packed)))
    assert 0 < len(packed) < 65536
    with (Path("Sources/Kendama/Artwork") / (name + suffix + ".mesh")).open("wb") as f:
        f.write(struct.pack("<I", len(packed)))
        for vertex in packed:
            f.write(struct.pack("<6f", *vertex))
        f.write(struct.pack(f"<{len(indices)}H", *indices))

"""Build the silver vessel, TV remote, and soft pack in Blender."""
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from mesh_tools import ART, drill, export, slab


def turned(name, profile, sides=112):
    """Revolve a bottom-to-top outline around the upright axis."""
    points, faces = [], []
    for i, (height, radius) in enumerate(profile):
        ring = []
        for j in range(sides if radius else 1):
            a = 2*pi*j/sides
            ring.append(len(points))
            points.append((radius*sin(a), height, radius*cos(a)))
        if not radius:
            ring *= sides
        if i:
            for j in range(sides):
                face = previous[j-1], previous[j], ring[j], ring[j-1]
                faces.append(tuple(dict.fromkeys(face)))
        previous = ring
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    for face in mesh.polygons:
        face.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def vessel():
    # The domed lid meets the polished ball at its drilled opening.
    bowl = turned("Silver bowl", [
        (-23,0), (-23,28), (-22.9,31), (-22.5,32.4), (-21.4,33.5),
        (-18,34.8), (-11,36.3), (-4,37), (3,37.2), (9,36.8), (14,36.1),
        (14.5,35.7), (14.5,34.5), (14.5,0)])
    drill(bowl, (-2.52,0,0), 80, 1.45)
    lid = turned("Lid", [
        (14.4,0), (14.4,35), (14.9,35), (15,38.5), (15.2,39.1), (15.7,39.3),
        (16.3,39), (17,37.6), (18.5,34), (20.4,28), (22.1,21),
        (23.4,14), (24.1,8), (24.2,0)])
    handle = turned("Silver stem", [
        (-106,0), (-106.2,4), (-107.1,8), (-108.4,12), (-110,15.3), (-110,17.5),
        (-109.6,18.2), (-108,18.5), (-103,18.6), (-99,18), (-98.4,17.6),
        (-98.2,18.7), (-97.5,19), (-97,18.6), (-95,15.2), (-92,12.3),
        (-88,11), (-78,9.6), (-60,9.1), (-44,9.6), (-34,10.8), (-29,12.5),
        (-26,15.2), (-24,19.2), (-22.5,20.5), (-22.5,0)])
    pin = turned("Spike", [(23,0),(23,4.6),(24,4.6),(46.2,2.35),(47.5,1.9),(48.2,0)])
    export('SilverKen', [handle, pin])
    export('SilverBowl', [bowl, lid])

    # Shrink the drilled tama about its centre. The base of the bore sets
    # the silver spike height and the rolled mouth seats on the lid.
    data = bytearray((ART / 'Tama.mesh').read_bytes())
    count = int.from_bytes(data[:4], 'little')
    vertices = np.frombuffer(data, '<f4', count*6, 4).reshape(-1,6)
    vertices[:,:3] *= .715
    (ART / 'Jade.mesh').write_bytes(data)


# Dimensions measured on the 626 x 1200 remote photo. Each section gives
# the pixel row, half-width in pixels and shell half-depth in millimetres.
SECTIONS = [
    (29, 55, 2.3), (32, 85, 4.9), (39, 105, 6.1), (49, 117, 7.0),
    (67, 128, 7.6), (106, 137, 8.1), (165, 146, 8.5), (231, 151, 8.8),
    (310, 152, 9), (385, 149, 8.9), (460, 144, 8.6), (515, 138, 8.3),
    (576, 137, 8.1), (680, 136, 8), (759, 133, 7.9), (866, 124, 7.7),
    (985, 110, 7.4), (1056, 101, 7.1), (1085, 95, 6.8), (1102, 86, 6.4),
    (1116, 72, 5.9), (1126, 55, 4.8), (1133, 34, 3.1), (1137, 12, 1.4)
]
# The standing pack settles slightly above its nominal 44 mm centre.
# Leave a small contact margin on the rounded upper end.
PIXELS = (1137-29)/120.6


def strip_mesh(name, rings):
    """Join successive closed sections and cap both ends."""
    n = len(rings[0])
    points = [p for ring in rings for p in ring]
    faces = []
    for i in range(0, len(points)-n, n):
        for j in range(n):
            a, b = i+j, i+(j+1)%n
            faces.append((a, b, b+n, a+n))
    faces += [tuple(reversed(range(n))), tuple(range(len(points)-n, len(points)))]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    for face in mesh.polygons:
        face.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def rounded(t, power):
    return np.copysign(abs(t)**(2/power), t)


def remote_point(u, v, z):
    # Broaden the upper controls and taper back to the original grip.
    # The shader reverses this scale when sampling the faceplate photo.
    t = min(1, max(0, (v-230)/390))
    width = 1 + .14*(1-t*t*(3-2*t))
    return ((u-324-.009*v)*width/PIXELS, 10.6-(v-29)/PIXELS, z)


def shell():
    rings = []
    for row, width, depth in SECTIONS:
        ring = []
        for i in range(72):
            a = 2*pi*i/72
            x = width*rounded(cos(a), 3.5)
            z = depth*rounded(sin(a), 3.5)
            ring.append(remote_point(324+.009*row+x, row, z))
        rings.append(ring)
    return strip_mesh("Silver shell", rings)


def keycap(outline, lift):
    # Follow the curved face of the shell, then roll the top edges inward.
    rows, widths, depths = np.array(SECTIONS).T
    mid = np.mean(outline, axis=0)
    rings = []
    for scale, height in [(1,-.55), (1,lift*.48), (.92,lift*.8), (.76,lift), (.38,lift*1.09)]:
        ring = []
        for u,v in mid + (np.array(outline)-mid)*scale:
            x = abs(u-324-.009*v) / np.interp(v,rows,widths)
            z = np.interp(v,rows,depths) * max(0,1-x**3.5)**(1/3.5)
            ring.append(remote_point(u,v,z+height))
        rings.append(ring)
    return strip_mesh("Key", rings)


def buttons():
    keys = []

    def key(x,y,rx,ry,angle=0,power=2, lift=1.15, waist=0):
        a = angle*pi/180
        outline = []
        for j in range(32):
            t = -2*pi*j/32
            u = rx*rounded(cos(t),power)*(1-waist*cos(t)**6)
            v = ry*rounded(sin(t),power)
            outline.append((x+u*cos(a)-v*sin(a),y+u*sin(a)+v*cos(a)))
        keys.append(keycap(outline, lift))

    for x,y,a in [(236,118,-26),(274,82,-22),(328,72,0),(382,89,18),(420,129,23)]:
        key(x,y,12,20,a)
    key(330,130,30,17,4, lift=1.5)
    key(330,178,54,17,3,7,.8)
    # Transport controls, colour keys and page keys.
    for x,y,rx,ry,power in [
        (250,220,25,16,2.6),(332,228,29,17,2),(410,227,24,16,2.6),
        (251,275,16,18,5),(332,278,32,17,5),(412,282,17,17,2),
        (257,326,27,16,2),(333,329,31,16,5),(406,331,25,16,2)
    ]:
        key(x,y,rx,ry,3,power)
    for x,y in [(276,390),(335,392),(393,393)]:
        key(x,y,16,16)
    key(232,428,16,23,2,3.5)
    key(434,433,15,23,3,3.5)
    # Separate curved wedges around the centre Select key.
    for i in range(4):
        span = .53 if i%2 == 0 else .67
        outline = []
        for r, angles in [(1,np.linspace(span,-span,16)),(.55,np.linspace(-span,span,16))]:
            for t in angles:
                a = i*pi/2+t
                outline.append((335+80*r*cos(a),490+65*r*sin(a)))
        keys.append(keycap(outline, 1.45))
    key(334,490,30,16,lift=1.7)
    for x,y,a in [(245,550,42),(422,549,-45),(335,595,0),(249,619,32),
                  (416,618,-29),(334,646,0)]:
        key(x,y,24,14,a)
    for x in (254,413):
        key(x,697,21,46,-4 if x<300 else 4,2.9,1.5,.39)
    for x in (310,362):
        key(x,727,16,16)
    for row in range(4):
        for col in range(3):
            d = col-1
            x = 337+row*.6+d*(64-row)
            y = 780+44.5*row-d*1.9
            key(x,y,15 if row==3 and d else 23,14,-2)
    for x,y in [(275,975),(317,973),(359,971),(401,968),(389,1009)]:
        key(x,y,13,13)
    return keys


def remote():
    export('Remote', [shell()])
    export('Keys', buttons())
    pack = slab((0,0,0), (44,68,19), 1.65, 6)
    export('Chunghwa', [pack])


vessel()
remote()

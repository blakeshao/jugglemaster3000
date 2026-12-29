"""Shared Blender meshes, materials and stop motion tracks. Local Y up, +Z toward the camera."""

from collections import defaultdict
from contextlib import contextmanager
from functools import cache
from math import cos, pi, sin

import bmesh
import bpy
from mathutils import Quaternion, Vector

SIDES = (-1, 1)
ZERO = (0, 0, 0)
UP = Vector((0, 1, 0))


def yaw(a):
    return Quaternion((0, 1, 0), a)


def roll(a):
    return Quaternion((0, 0, 1), a)


def pitch(a):
    return Quaternion((1, 0, 0), a)


# RGB swatch for glass, single value for the corresponding grey stone.
PALETTE = {
    'sky': (0x289FFF, 188),
    'lime': (0x57DE02, 143),
    'aqua': (0x00D7DA, 207),
    'violet': (0x976BFF, 164),
    'ice': (0xC5EEFF, 226),
    'gold': (0xFFAA05, 107),
    'ink': (0x0D2762, 41),
    'pink': (0xFF3385, 83),
    'jade': (0x009879, 122),
    'mint': (0x5EFFB4, 190),
    'lemon': (0xFFEB66, 218),
    'ruby': (0xFF234F, 83),
    'cobalt': (0x1551CF, 88),
    'peach': (0xFFBA88, 184),
    'honey': (0xC77834, 121),
    'umber': (0x763F23, 66),
    'rose': (0xCB5351, 114),
    'amber': (0xFFA455, 190),
    'deep': (0x005474, 69),
}


@cache
def material(name, stone):
    rgb, grey = PALETTE[name]
    color = [grey / 255] * 3 if stone else [(rgb >> shift & 255) / 255 for shift in (16, 8, 0)]
    mat = bpy.data.materials.new(('Basalt ' + str(grey)) if stone else ('Crystal ' + name))
    mat.use_nodes = True
    mat.diffuse_color = (*[c**2.2 for c in color], 1)
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    surface = nodes.get('Principled BSDF')
    surface.inputs['Base Color'].default_value = mat.diffuse_color
    surface.inputs['Roughness'].default_value = 0.84 if stone else 0.07
    if stone:
        noise = nodes.new('ShaderNodeTexNoise')
        noise.location = (-630, 0)
        noise.inputs['Scale'].default_value = 40
        bump = nodes.new('ShaderNodeBump')
        bump.location = (-330, 0)
        bump.inputs['Strength'].default_value = 0.62
        bump.inputs['Distance'].default_value = 0.06
        link(noise.outputs['Fac'], bump.inputs['Height'])
        link(bump.outputs['Normal'], surface.inputs['Normal'])
    else:
        # Match the game's pigmented glass while keeping the original
        # viewport swatch as the tint the Metal shader receives.
        peak = max(color)
        pigment = [max(0, peak + 1.28 * (c - peak)) for c in color]
        surface.inputs['Base Color'].default_value = (*[c**2.2 for c in pigment], 1)
        surface.inputs['Alpha'].default_value = 0.84
        surface.inputs['Transmission Weight'].default_value = 0.32
        surface.inputs['IOR'].default_value = 1.49
        surface.inputs['Coat Weight'].default_value = 0.55
        surface.inputs['Coat Roughness'].default_value = 0.07
    return mat


def finish(name, bm, smooth):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for face in bm.faces:
        face.smooth = smooth
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(None)  # Linked geometry, object-specific material.
    return mesh


@cache
def form(name, stone):
    bm = bmesh.new()
    hard = name in ('armor', 'blade', 'slab')
    if stone:
        bmesh.ops.create_cube(bm, size=2)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.028, segments=1, affect='EDGES')
    elif hard:
        bmesh.ops.create_cube(bm, size=2)
        if name in ('armor', 'blade'):
            # Flared pauldrons and a narrow leading edge for the long fins.
            for v in bm.verts:
                if v.co.y < 0:
                    v.co.x *= 0.68 if name == 'armor' else 0.1
                    v.co.z *= 0.8 if name == 'armor' else 0.28
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.2, segments=2, affect='EDGES')
    elif name == 'halo':
        bm.free()
        return sweep(
            'Halo',
            [(cos(i * pi / 24) * 0.89, 0, sin(i * pi / 24) * 0.89, 0.11) for i in range(48)],
            loop=True,
        )
    else:
        small = name in ('bead', 'plate', 'fin', 'fang')
        bmesh.ops.create_uvsphere(
            bm, u_segments=16 if small else 32, v_segments=10 if small else 20, radius=1
        )
        for v in bm.verts:
            x, y, z = v.co
            if name == 'mantle':
                v.co.y = y * (0.23 if y < 0 else 1.77) - 0.77
            elif name in ('fin', 'ear', 'fang', 'plate'):
                taper = (0.78 - 0.48 * y) if name != 'plate' else (0.9 - 0.28 * y)
                v.co = x * taper, y, z * taper - max(0, y) ** 2 * 0.55
            elif name == 'cap':
                v.co.y = y if y > 0 else 0.14 * y
            elif name == 'paw':
                v.co.y = max(-0.77, y)
    return finish(('Stone ' if stone else 'Glass ') + name, bm, not stone and not hard)


def sweep(name, path, loop=False):
    """Loft a tapered tube through (x, y, z, radius) sections, transporting the section axes."""
    bm = bmesh.new()
    points = [Vector(p[:3]) for p in path]
    rings = []
    steps = 12
    axis = Vector((0, 0, 1))
    for i, p in enumerate(points):
        start = points[i - 1] if i or loop else p
        end = points[(i + 1) % len(path)] if loop or i + 1 < len(path) else p
        tangent = (end - start).normalized()
        if abs(axis.dot(tangent)) > 0.98:
            axis = tangent.orthogonal()
        other = tangent.cross(axis).normalized()
        axis = other.cross(tangent)
        ring = []
        for j in range(steps):
            a = (j + 0.5) * 2 * pi / steps
            ring.append(bm.verts.new(p + (axis * cos(a) + other * sin(a)) * path[i][3]))
        rings.append(ring)
    for a, b in zip(rings, rings[1:] + rings[: int(loop)]):
        for j in range(steps):
            bm.faces.new((a[j - 1], a[j], b[j], b[j - 1]))
    if not loop:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return finish(name, bm, True)


class Rig:
    def __init__(self, stone, variant):
        self.stone = stone
        self.variant = variant
        self.base = ('sky', 'lime', 'aqua', 'violet', 'lime', 'sky')[variant]
        self.origin, self.turn = Vector(ZERO), Quaternion()
        self.parts = defaultdict(list)

    @contextmanager
    def joint(self, at, turn):
        parent = self.origin, self.turn
        self.origin = self.origin + self.turn @ Vector(at)
        self.turn = self.turn @ turn
        yield
        self.origin, self.turn = parent

    def put(self, at, size, color, shape='orb', turn=None):
        if self.stone:
            shape = 'block'
        mesh = form(shape, self.stone) if isinstance(shape, str) else shape
        orientation = self.turn @ turn if turn else self.turn.copy()
        self.parts[mesh, material(color, self.stone)].append(
            (self.origin + self.turn @ Vector(at), orientation, Vector(size) * 0.5)
        )

    def ball(self, at, diameter, color):
        self.put(at, (diameter,) * 3, color, 'bead')

    def limb(self, a, b, width, color, shape='orb'):
        a, b = Vector(a), Vector(b)
        self.put(
            (a + b) * 0.5,
            (width, (b - a).length + width * 0.55, width),
            color,
            shape,
            UP.rotation_difference(b - a),
        )


def keyframes(root, frames):
    """Each linked piece has a track. A zero scale hides optional props between poses."""
    counts = {}
    for parts in frames:
        for key, items in parts.items():
            counts[key] = max(counts.get(key, 0), len(items))
    for (mesh, mat), count in counts.items():
        for i in range(count):
            obj = bpy.data.objects.new(mesh.name, mesh)
            root.users_collection[0].objects.link(obj)
            obj.parent = root
            obj.material_slots[0].link = 'OBJECT'
            obj.material_slots[0].material = mat
            obj.rotation_mode = 'QUATERNION'
            poses = []
            for parts in frames:
                items = parts.get((mesh, mat), ())
                poses.append(items[i] if i < len(items) else (Vector(ZERO), Quaternion(), Vector(ZERO)))
            for attr, values in zip(('location', 'rotation_quaternion', 'scale'), zip(*poses)):
                if all(v == values[0] for v in values):
                    setattr(obj, attr, values[0])
                    continue
                for frame, value in enumerate(values, 1):
                    setattr(obj, attr, value)
                    obj.keyframe_insert(data_path=attr, frame=frame)

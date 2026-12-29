"""Regenerate Art/Crowd.blend from scratch in Blender, including its pose library."""

import sys
from math import pi
from pathlib import Path

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import cast
import portraits
from dragon import dragon
from studio import Rig, keyframes, pitch, yaw

# Spectator raw value, collection, number of variants, number of distinct cels.
ROLES = [
    (10, 'Dog', 6, 12),
    (20, 'Pupil', 5, 7),
    (30, 'Office', 5, 8),
    (40, 'Cheer', 4, 8),
    (50, 'Geisha', 3, 6),
    (60, 'Samurai', 3, 6),
    (70, 'Mobile suits', 2, 7),
    (80, 'Angel', 6, 6),
    (90, 'Buddha', 1, 6),
    (91, 'Trump', 1, 6),
    (100, 'Dragon', 1, 24),
    (81, 'Bow', 1, 5),
]


def pose(stone, role, variant, f):
    r = Rig(stone, variant)
    if role == 10:
        cast.dog(r, f)
    elif role == 70:
        cast.robot(r, f)
    elif role == 81:
        cast.bow(r, f)
    elif role == 90:
        portraits.buddha(r, f)
    elif role == 91:
        portraits.trump(r, f)
    elif role == 100:
        dragon(r, f)
    else:
        cast.person(r, role, f)
    return r.parts


def collection(name, parent):
    group = bpy.data.collections.new(name)
    parent.children.link(group)
    return group


def build_cast(scene, stone):
    style = 'Brutalist' if stone else 'Aero'
    gallery = collection(style, scene.collection)
    seat = 0
    for role, name, count, frames in ROLES:
        group = collection(style + ' / ' + name, gallery)
        for variant in range(count):
            label = ('Gundam', 'Zaku')[variant] if role == 70 else f'{name} {variant + 1}'
            root = bpy.data.objects.new(f'{style} {label}', None)
            group.objects.link(root)
            root['role'], root['variant'], root['frames'] = role, variant, frames
            root['style'] = 2 if stone else 1
            # Only the children are exported. The root is for the contact sheet.
            root.rotation_mode = 'QUATERNION'
            view = pitch(0.25 if stone else 0.09) @ yaw(0.46 if stone else 0.29)
            if role in (10, 70):
                view = pitch(0.16) @ yaw(-0.49)
            elif role in (90, 91):
                view = pitch(0.09) @ yaw(0.15)
            elif role in (81, 100):
                view = yaw(0)
            root.rotation_quaternion = pitch(pi / 2) @ view
            x, z = -172 + 21 * (seat % 9), 36 - 24 * (seat // 9)
            scale = 0.65 if role in (70, 90, 91) else 0.88
            if role == 70:
                scale = 0.51
            if role == 100:
                x, z, scale = 104, 0, 1.38
            elif role == 81:
                x, z = 17, -35
            else:
                seat += 1
            root.location = (x, 0, z + (-50 if stone else 50))
            root.scale = (scale,) * 3
            keyframes(root, [pose(stone, role, variant, f) for f in range(frames)])


def studio(scene):
    scene.world = bpy.data.worlds.new('Studio')
    scene.world.color = (0.18, 0.18, 0.18)
    camera = bpy.data.cameras.new('Contact sheet')
    camera.type = 'ORTHO'
    camera.ortho_scale = 386
    camera.clip_end = 1200
    scene.camera = bpy.data.objects.new(camera.name, camera)
    scene.collection.objects.link(scene.camera)
    scene.camera.location = (0, -420, 0)
    scene.camera.rotation_euler = (pi / 2, 0, 0)
    for loc, energy, size in [
        ((-90, -150, 160), 650000, 140),
        ((130, -180, 35), 460000, 110),
        ((45, 100, 120), 840000, 80),
    ]:
        light = bpy.data.lights.new('Softbox', 'AREA')
        light.energy, light.size = energy, size
        obj = bpy.data.objects.new(light.name, light)
        scene.collection.objects.link(obj)
        obj.location = loc
        obj.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    for z, color in [(55, (0.013, 0.023, 0.048)), (-55, (0.72, 0.72, 0.72))]:
        bpy.ops.mesh.primitive_plane_add(size=2, location=(0, 100, z), rotation=(pi / 2, 0, 0))
        panel = bpy.context.object
        panel.name = 'Backdrop'
        panel.scale = (200, 55, 1)
        mat = bpy.data.materials.new('Backdrop')
        mat.diffuse_color = (*color, 1)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        shader = nodes.new('ShaderNodeEmission')
        shader.inputs['Color'].default_value = (*color, 1)
        mat.node_tree.links.new(shader.outputs[0], nodes['Material Output'].inputs['Surface'])
        panel.data.materials.append(mat)
        panel.visible_diffuse = panel.visible_glossy = False
    bpy.ops.object.select_all(action='DESELECT')
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 2400
    scene.render.resolution_y = 1320
    scene.render.fps = 12
    scene.frame_end = 24
    scene.frame_set(1)
    for area in bpy.context.screen.areas:
        if area.type == 'VIEW_3D':
            view = area.spaces.active
            view.shading.color_type = 'MATERIAL'
            view.overlay.show_overlays = False
            view.clip_end = 1800
            view.region_3d.view_perspective = 'CAMERA'


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.edit.keyframe_new_interpolation_type = 'CONSTANT'
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
for stone in (False, True):
    build_cast(scene, stone)
studio(scene)
path = Path(__file__).resolve().parents[2] / 'Art/Crowd.blend'
bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)

"""Bake Art/Crowd.blend into shared Metal geometry and rigid pose batches.

blender -b Art/Crowd.blend --python-exit-code 1 -P Scripts/export-crowd.py
"""

from collections import defaultdict
from pathlib import Path
from struct import pack

import bpy


def geometry(mesh):
    # Keep split normals across the chiseled edges of the stone pieces.
    vertices = {}
    indices = []
    mesh.calc_loop_triangles()
    for triangle in mesh.loop_triangles:
        for loop in triangle.loops:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            n = mesh.corner_normals[loop].vector
            vertex = pack('<4f4f', *p, 0, *n, 0)
            indices.append(vertices.setdefault(vertex, len(vertices)))
    return pack('<II', len(vertices), len(indices)) + b''.join(vertices) + pack(f'<{len(indices)}H', *indices)


def instance(obj, root):
    mat = obj.active_material
    color = [c ** (1 / 2.2) for c in mat.diffuse_color[:3]]
    # The fourth color component selects the finish in Crowd.metal.
    finish = 2 if root['role'] in (90, 91) else 1
    if root['style'] == 2:
        finish = 0
        assert color[0] == color[1] == color[2], f'Non-grey stone on {obj.name}'
    # Read local transforms so gallery layout and scale never enter the game.
    pos, q, scale = obj.matrix_local.decompose()
    return pack('<16f', *pos, 0, *scale, 0, q.x, q.y, q.z, q.w, *color, finish)


def export():
    scene = bpy.context.scene
    actors = [(o, list(o.children)) for o in scene.objects if 'role' in o]
    meshes = {}
    poses = {}
    for frame in range(max(root['frames'] for root, _ in actors)):
        scene.frame_set(frame + 1)
        for root, pieces in actors:
            if frame >= root['frames']:
                continue
            key = pack('<4B', root['style'], root['role'], root['variant'], frame)
            assert key not in poses
            batches = defaultdict(list)
            for obj in pieces:
                if obj.scale.length_squared > 0:
                    index = meshes.setdefault(obj.data, (len(meshes), obj))[0]
                    batches[index].append(instance(obj, root))
            assert batches, root.name
            poses[key] = batches
    path = Path(__file__).resolve().parents[1] / 'Sources/Kendama/Artwork/Crowd.mesh'
    graph = bpy.context.evaluated_depsgraph_get()
    with path.open('wb') as out:
        out.write(pack('<4sII', b'CRW1', len(meshes), len(poses)))
        for _, obj in meshes.values():
            evaluated = obj.evaluated_get(graph)
            out.write(geometry(evaluated.to_mesh()))
            evaluated.to_mesh_clear()
        for key, batches in poses.items():
            out.write(key + pack('<I', len(batches)))
            for index, parts in batches.items():
                out.write(pack('<II', index, len(parts)))
                out.write(b''.join(parts))
    print(f'{len(actors)} actors and bows, {len(meshes)} shared meshes, {len(poses)} poses')


export()

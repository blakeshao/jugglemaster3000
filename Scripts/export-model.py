"""Export the three solids from Art/Kendama.blend for the Metal renderer."""
from pathlib import Path
import struct

import bpy

output = Path.cwd() / "Sources/Kendama/Artwork"
output.mkdir(exist_ok=True)

# Blender Z-up to game Y-up, with the big cup on the left. The tama's
# translation in Blender is its position in the studio pose, not its pivot.
def game(v):
    return -v.x, v.z, -v.y


for name in ("Ken", "Sarado", "Tama"):
    obj = bpy.context.scene.objects[name]
    rotation = obj.matrix_world.to_3x3()
    modifier = obj.modifiers.new("Game resolution", "DECIMATE")
    modifier.ratio = 0.36
    obj = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = obj.data
    mesh.calc_loop_triangles()
    assert len(mesh.vertices) < 65536
    # One interleaved position/normal per vertex, then UInt16 triangles.
    with (output / (name + ".mesh")).open("wb") as f:
        f.write(struct.pack("<I", len(mesh.vertices)))
        for v in mesh.vertices:
            f.write(struct.pack("<6f", *game(rotation @ v.co), *game(rotation @ v.normal)))
        for tri in mesh.loop_triangles:
            f.write(struct.pack("<3H", *reversed(tri.vertices)))
    print(name, len(mesh.vertices), "vertices", len(mesh.loop_triangles), "triangles")

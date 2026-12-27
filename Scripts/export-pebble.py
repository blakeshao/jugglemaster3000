"""Export River Pebble in Blender's factory scene."""
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from mesh_tools import ART, drill, export, slab


def smooth(t):
    t = np.clip(t, 0, 1)
    return t*t*(3-2*t)


def pebble(p):
    x, y, z = p.T
    # Protect the entire spike bore. Narrow and lean the crown, keeping
    # the natural broad end seated just above the cup rims.
    surface = smooth((np.maximum(np.hypot(x,z),y)-12)/10)
    t = y/30
    crown = np.maximum(0, t)**2
    grain = .028*np.sin(x*.15+y*.10)*np.cos(z*.12-y*.07)
    broad = 1 - .22*t - .05*t*t + grain
    stone = np.column_stack((x*.91*broad - 7*crown,
                             y + 7*crown,
                             z*.79*broad + 2*crown))
    return p + (stone-p)*surface[:,None]


def wooden_ken():
    # A half-lap joint lets the two rectangular strips sit flush. Only
    # the last section of the upright narrows to enter the stone's bore.
    lower = slab((0, -60, 0), (20, 100, 12), .45)
    lap = slab((0, 0, -3), (20, 20, 6), .18)
    upper = slab((0, 13.2, 0), (20, 6.4, 12), .32)
    tenon = slab((0, 33, 0), (6, 34, 5), .48)
    beam = slab((0, 0, 3), (82, 20, 6), .4)
    arms = [slab((x, 0, -3), (31, 20, 6), .28) for x in (-25.5, 25.5)]
    for obj in (lap, beam):
        drill(obj, (-2.52, 0, 0), 16, 1.4)
    export('PlainKen', [lower, lap, upper, tenon])
    export('PlainSarado', [beam, *arms])


def export_pebble():
    data = bytearray((ART / 'Tama.mesh').read_bytes())
    count = int.from_bytes(data[:4], 'little')
    vertices = np.frombuffer(data, '<f4', count*6, 4).reshape(-1,6)
    p = vertices[:,:3].astype(float)
    # Apply the inverse transpose of the deformation's Jacobian to each
    # original smooth normal, including the bevels around the two holes.
    jt = np.stack([(pebble(p+d)-pebble(p-d))/.002 for d in np.eye(3)*.001], axis=1)
    assert np.linalg.det(jt).min() > 0
    n = np.linalg.solve(jt, vertices[:,3:,None])[:,:,0]
    vertices[:,:3] = pebble(p)
    vertices[:,3:] = n / np.linalg.norm(n,axis=1)[:,None]
    (ART / 'Pebble.mesh').write_bytes(data)


if __name__ == '__main__':
    export_pebble()
    wooden_ken()

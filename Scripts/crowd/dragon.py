"""A river dragon. Each vertebra follows the orbit tangent independently."""

import itertools
from functools import cache
from math import cos, exp, pi, sin

import stone
from mathutils import Matrix, Vector
from studio import SIDES, UP, ZERO, pitch, roll, sweep, yaw

# Centerline and girth in head space. Mirror each loft at the sagittal plane.
DETAILS = {
    'Antler': [
        (2.7, 3, -1, 1.1),
        (3.6, 6, -2, 0.92),
        (4, 7.7, -4, 0.69),
        (5.6, 9, -5, 0.54),
        (6.2, 11, -6, 0.34),
        (6.1, 12, -7, 0.05),
    ],
    'Tine': [(3.8, 7.1, -3.4, 0.69), (3.2, 9, -3.4, 0.52), (3.5, 10.3, -4, 0.3), (4.1, 11, -4.5, 0.04)],
    'Spur': [(5.4, 8.8, -5, 0.52), (7.2, 9.2, -5.8, 0.36), (8.1, 10.4, -6, 0.04)],
    'Brow': [
        (0.4, 2.1, 5.7, 0.46),
        (2.4, 3.35, 5.6, 0.96),
        (4.4, 3.65, 4.6, 1.02),
        (6, 4.5, 3.1, 0.64),
        (6.6, 5.9, 2, 0.04),
    ],
    'Whisker': [
        (3, -1.8, 9.9, 0.39),
        (5.5, -1.1, 11, 0.36),
        (8.5, -0.6, 10, 0.32),
        (10, -1.3, 8, 0.29),
        (11, -3, 5, 0.25),
        (12.6, -4, 2, 0.21),
        (14.8, -3.7, 0, 0.18),
        (15.7, -2.2, -1, 0.14),
        (15.1, -1, -1.5, 0.09),
        (14, -1, -1.8, 0.02),
    ],
    'Beard': [
        (1.2, -4.9, 8.5, 0.86),
        (1.6, -6.4, 8.7, 0.72),
        (2.1, -7.8, 7, 0.51),
        (1.3, -8.7, 5, 0.33),
        (1.1, -10, 4, 0.03),
    ],
}


@cache
def carving(name, side):
    points = [Vector((x * side, y, z, r)) for x, y, z, r in DETAILS[name]]
    path = []
    for i, (b, c) in enumerate(itertools.pairwise(points)):
        a, d = points[max(0, i - 1)], points[min(i + 2, len(points) - 1)]
        # Catmull-Rom for flowing crystal.
        for j in range(5):
            t = j / 5
            path.append(
                b + 0.5 * t * ((c - a) + t * ((2 * a - 5 * b + 4 * c - d) + t * (3 * (b - c) - a + d)))
            )
    return sweep(name, path + [points[-1]])


def head(r, f, phase):
    put, ball, limb = r.put, r.ball, r.limb
    breath = (f + 5) % 12
    opening = max(0, sin(pi * breath / 6))
    put(ZERO, (12.8, 11, 12), 'jade')
    put((0, 1.45, 3.1), (9.7, 7.6, 6), 'mint')
    # Upper muzzle, mouth cavity and separate hinged mandible.
    put((0, -2.55, 6.5), (8.6, 3.8, 9), 'mint')
    put((0, -3.86, 6.7), (7.6, 1.5, 7.7), 'ink')
    with r.joint((0, -3.9, 2), pitch(0.06 + 0.24 * opening)):
        put((0, -0.45, 4.2), (7.4, 1.9, 8.6), 'lemon')
        put((0, 0.22, 4.3), (5.6, 1, 8), 'pink')
        for s in SIDES:
            put((0, 3.9, -2), (2,) * 3, 'gold', carving('Beard', s))
            limb((s * 2.75, -0.5, 5), (s * 2.8, 1.35, 5.6), 0.96, 'ice', 'fang')
    put((0, -1.23, 9.05), (7, 3, 4.2), 'jade')
    for s in SIDES:
        for piece in ('Antler', 'Tine', 'Spur', 'Brow', 'Whisker'):
            bend = roll(s * 0.09 * sin(phase * 2)) if piece == 'Whisker' else None
            color = 'lemon' if piece == 'Whisker' else 'gold'
            put(ZERO, (2,) * 3, color, carving(piece, s), bend)
        # Layered cheek ruff, ear and backward flowing mane.
        limb((s * 4, 2, -1), (s * 9, 5.4, -5), 3.7, 'deep', 'ear')
        limb((s * 5, 2.8, -0.4), (s * 8.8, 5, -4), 2.1, 'mint', 'ear')
        for j in range(5):
            a = j * 0.62 - 0.92
            start = (s * 4 * cos(a), 4 * sin(a), 1)
            end = (s * 9 * cos(a), 8.4 * sin(a) + 0.6 * sin(phase * 3 + j), -6)
            limb(start, end, 4, 'aqua' if j % 2 else 'deep', 'fin')
            limb(
                (s * 4, 1 - j * 0.91, 3),
                (s * (8 - 0.23 * j), 2.5 - j * 2, -1),
                2.7,
                'lime' if j % 2 else 'mint',
                'fin',
            )
        # Dark socket, sclera, amber iris, pupil and pinpoint catchlight.
        ball((s * 3.35, 1.25, 4.5), 5.1, 'deep')
        ball((s * 3.45, 1.34, 5.15), 4.35, 'ice')
        ball((s * 3.5, 1.26, 6.18), 3, 'gold')
        put((s * 3.5, 1.2, 7.26), (1.85, 2.45, 1.95), 'ink', 'bead')
        ball((s * 3.44 - 0.26, 1.64, 8.14), 0.58, 'ice')
        put((s * 1.77, -0.64, 10.96), (1.5, 1.12, 1.07), 'deep', 'bead', roll(-s * 0.38))
        fang = 8.9
        limb((s * 3, -2.65, fang), (s * 3.3, -5.74, fang - 0.5), 1.4, 'ice', 'fang')
    for j in range(3):
        limb((0, 3.5, 3 - j * 2.9), (0, 6.9 + j * 0.81, -0.1 - j * 3), 3.3, 'aqua', 'fin')
    put((0, 3.7, 5.1), (1.8, 2.6, 1.5), 'lemon', 'plate')
    if 0 < breath < 5:
        # Three tongues of flame fan outward from the open jaw.
        for j in (-1, 0, 1):
            limb(
                (0, -4.8, 10),
                (j * 3, -4 + 2 * sin(phase * 4 + j), 14 + 9 * opening - abs(j) * 4),
                1.6 + 2.6 * opening,
                'lemon' if j == 0 else 'gold',
                'fin',
            )


def foot(r, s, beat):
    with r.joint((s * 2, -1, 0), pitch(0.42 * sin(beat))):
        r.limb(ZERO, (s * 2.7, -3, -2), 2.8, 'jade')
        r.limb((s * 2.7, -3, -2), (s * 3.5, -6, 1), 2.45, 'mint')
        r.put((s * 3.5, -6, 1), (3.7, 2.2, 3.4), 'jade', 'paw')
        for j in (-1, 0, 1):
            r.limb(
                (s * 3.5 + j, -6, 1.6), (s * 3.5 + 1.63 * j, -7.2, 3.5 - abs(j) * 0.5), 1.14, 'lemon', 'fang'
            )


def dragon(r, f):
    phase = pi * (0.75 + f / 12)

    def position(i):
        a = phase - i * 0.09
        # Curl the neck toward the viewer on the return stroke so the
        # moving jaw and whiskers clear the first row of dorsal plates.
        return Vector(
            (
                40 * cos(a),
                -12 * sin(a) - 2.25 * sin(6 * a - 2 * phase) + 2.2 * exp(-i * 0.4),
                12 * sin(a) + 24 * exp(-i * 0.21),
            )
        )

    for i in range(1, 30):
        p = position(i)
        tangent = position(i - 1) - position(i + 1)
        width = min(7.4 - 0.03 * i, (33 - i) * 0.49)
        length = tangent.length * 0.5
        forward = tangent.normalized()
        right = UP.cross(forward).normalized()
        basis = Matrix((right, forward.cross(right), forward)).transposed()
        with r.joint(p, basis.to_quaternion()):
            if r.stone:
                stone.span(r, i, width, length)
                if i in (4, 17):
                    for s in SIDES:
                        foot(r, s, phase * 2 + i + s * 1.5)
                continue
            r.put(ZERO, (width, width, length + width * 0.74), 'jade' if i % 2 else 'aqua', 'bead')
            r.put((0, -0.34 * width, 0), (0.83 * width, 0.38 * width, length * 1.14), 'lemon', 'bead')
            # Stagger adjacent courses of lateral armor. The swept dorsal
            # fins lean tailward along local -Z even on the far side.
            for s in SIDES:
                for j in range(2):
                    a = s * (0.72 + j * 0.74)
                    at = (0.455 * width * sin(a), 0.455 * width * cos(a), (0.13 - j * 0.26) * length)
                    r.put(
                        at,
                        (0.49 * width, length * 1.45, 0.21 * width),
                        ('mint', 'aqua', 'lime')[(i + j) % 3],
                        'plate',
                        roll(-a) @ pitch(-1.35),
                    )
                if i in (4, 17):
                    foot(r, s, phase * 2 + i + s * 1.5)
            r.limb(
                (0, 0.31 * width, 0.4),
                (0, width * (0.98 if i % 2 else 0.82), -length * 0.84),
                width * 0.32,
                'gold',
                'fin',
            )
            if i == 29:
                for j in range(-2, 3):
                    r.limb(
                        ZERO,
                        (j * 1.7, 3 * cos(j * 1.2), -9 + abs(j) * 1.5),
                        3.4,
                        'gold' if j == 0 else 'mint' if j % 2 else 'deep',
                        'fin',
                    )
    with r.joint(
        position(0), yaw(-1.22 * sin(phase)) @ pitch(0.13 * cos(phase)) @ roll(0.11 * sin(2 * phase))
    ):
        if r.stone:
            stone.dragon_head(r, f, phase)
        else:
            head(r, f, phase)

"""Head studies for the 90× spectators. Y is measured from the eye line."""

from functools import cache
from itertools import pairwise
from math import copysign, cos, exp, pi, sin

import bmesh
import stone
from studio import SIDES, ZERO, finish, pitch, roll, sweep, yaw

# Height, temple/jaw radius and depth at each horizontal section.
BUDDHA = (
    (-4.5, 0.5, 2),
    (-4.25, 1.55, 3.1),
    (-3.8, 2.48, 3.6),
    (-3.15, 3.18, 3.82),
    (-2, 3.89, 4.02),
    (-1, 4.13, 4.08),
    (0, 4.21, 4.05),
    (1.4, 4.36, 4.25),
    (2.3, 4.26, 4.12),
    (3.5, 3.87, 3.7),
    (4.5, 2.4, 2.4),
    (5, 0.5, 0.51),
)
TRUMP = (
    (-4.6, 0.6, 2.1),
    (-4.34, 2.05, 3.06),
    (-3.74, 3.1, 3.55),
    (-3, 3.76, 3.74),
    (-1.85, 4.12, 3.82),
    (-0.85, 4.16, 3.75),
    (0, 4.12, 3.7),
    (1.4, 4.23, 3.92),
    (2.15, 4.09, 3.83),
    (3, 3.76, 3.55),
    (3.8, 2.83, 2.82),
    (4.25, 0.55, 0.67),
)


@cache
def section(profile, y):
    """Cubic Hermite interpolation keeps the jaw and cheek normals continuous."""
    for i, (low, high) in enumerate(pairwise(profile)):
        if y <= high[0]:
            prev = profile[max(0, i - 1)]
            following = profile[min(len(profile) - 1, i + 2)]
            dy = high[0] - low[0]
            t = (y - low[0]) / dy
            radii = []
            for axis in (1, 2):
                start = dy * (high[axis] - prev[axis]) / (high[0] - prev[0])
                end = dy * (following[axis] - low[axis]) / (following[0] - low[0])
                radii.append(
                    low[axis]
                    + t * t * (3 - 2 * t) * (high[axis] - low[axis])
                    + t * (1 - t) * ((1 - t) * start - t * end)
                )
            return tuple(radii)
    return profile[-1][1:]


def relief(x, y, serene):
    """Continuous cheeks, sockets, nasal bridge, nostrils and chin."""
    x = abs(x)

    def bump(cx, cy, w, h):
        return exp(-(((x - cx) / w) ** 2 + ((y - cy) / h) ** 2))

    brow = 0.9 if serene else 0.45 + x * 0.1
    return (
        0.24 * bump(1.74, brow, 1.61, 0.62)
        - 0.22 * bump(1.78, 0, 1.34, 0.65)
        + 0.34 * bump(2.25, -1.1, 1.5, 1.12)
        + 0.67 * bump(0, -0.25, 0.64, 1.58)
        + (0.75 if serene else 1.1) * bump(0, -1.19, 0.7, 0.65)
        + 0.27 * bump(0.63, -1.38, 0.41, 0.4)
        + 0.33 * bump(0, -2.33, 1.72, 0.68)
        + 0.28 * bump(0, -3.72, 1.61, 0.62)
        - (0.03 if serene else 0.1) * bump(1.44 - 0.62 * (y + 2.15), -2.15, 0.34, 0.93)
    )


def surface(profile, x, y):
    width, depth = section(profile, y)
    power = 2.35
    front = max(0, 1 - abs(x / width) ** power) ** (1 / power)
    return depth * front + relief(x, y, profile is BUDDHA) * front


@cache
def face(serene):
    profile = BUDDHA if serene else TRUMP
    bm = bmesh.new()
    rows, cols = 84, 112
    previous = []
    for j in range(rows + 1):
        y = profile[0][0] + (profile[-1][0] - profile[0][0]) * j / rows
        width, depth = section(profile, y)
        ring = []
        for i in range(cols):
            a = 2 * pi * i / cols
            x = width * sin(a)
            z = surface(profile, x, y) if cos(a) > 0 else depth * cos(a)
            ring.append(bm.verts.new((x / 5, y / 5, z / 5)))
        if previous:
            for i in range(cols):
                bm.faces.new((previous[i - 1], previous[i], ring[i], ring[i - 1]))
        else:
            bm.faces.new(ring)
        previous = ring
    bm.faces.new(previous)
    return finish('Meditation' if serene else 'Flag bearer', bm, True)


@cache
def curve(name, points):
    # Round the bends in the lips, hair and robe folds before lofting.
    for _ in range(2):
        rounded = [points[0]]
        for a, b in pairwise(points):
            for t in (0.25, 0.75):
                rounded.append(tuple(x + (y - x) * t for x, y in zip(a, b)))
        points = rounded + [points[-1]]
    return sweep(name, [tuple(v / 5 for v in p) for p in points])


@cache
def tailoring(shape):
    """Rounded cross sections for the suit, with tapered lapels and jacket."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=24, radius=1)
    for v in bm.verts:
        x, y, z = (copysign(abs(c) ** 0.62, c) for c in v.co)
        if shape == 'lapel':
            x *= 0.65 + 0.45 * y
        elif shape == 'jacket':
            x *= 0.94 + 0.14 * y
        v.co = (x, y, z)
    return finish(shape.title(), bm, True)


def stroke(r, name, color, points):
    r.put(ZERO, (10,) * 3, color, curve(name, tuple(points)))


def features(r, serene):
    profile = BUDDHA if serene else TRUMP
    skin = 'amber' if serene else 'peach'
    r.put(ZERO, (10,) * 3, skin, face(serene))

    def contour(name, color, points, offset=0.05):
        stroke(r, name, color, [(x, y, surface(profile, x, y) + offset, w) for x, y, w in points])

    for s in SIDES:

        def arc(name, color, path, offset=0.05, side=s):
            contour(name, color, [(side * x, y, w) for x, y, w in path], offset)

        if serene:
            arc(
                'Brow',
                'ink',
                [
                    (0.56, 0.88, 0.05),
                    (1.06, 1.18, 0.14),
                    (1.68, 1.34, 0.17),
                    (2.38, 1.3, 0.13),
                    (3.16, 0.98, 0.025),
                ],
            )
            arc(
                'Closed lid',
                'ink',
                [
                    (0.69, 0.02, 0.035),
                    (1.16, -0.16, 0.12),
                    (1.86, -0.25, 0.16),
                    (2.56, -0.16, 0.12),
                    (3.09, 0.13, 0.02),
                ],
            )
            arc(
                'Eyelid fold',
                'honey',
                [(0.8, 0.2, 0.02), (1.51, 0.39, 0.1), (2.18, 0.38, 0.09), (2.95, 0.23, 0.015)],
            )
        else:
            x = 1.82 * s
            z = surface(profile, x, 0)
            turn = yaw(0.28 * s)
            r.put((x, 0, z + 0.05), (1.83, 0.62, 0.67), 'ice', 'bead', turn)
            r.put((x, 0, z + 0.4), (0.63, 0.58, 0.34), 'ink', 'bead')
            r.put((x - 0.12, 0.12, z + 0.56), (0.16,) * 3, 'ice', 'bead')
            arc(
                'Upper lid',
                'ink',
                [
                    (0.78, -0.03, 0.04),
                    (1.3, 0.13, 0.11),
                    (1.89, 0.22, 0.13),
                    (2.53, 0.13, 0.11),
                    (2.99, -0.01, 0.04),
                ],
                0.25,
            )
            arc(
                'Under eye',
                'honey',
                [(0.86, -0.26, 0.02), (1.54, -0.56, 0.1), (2.11, -0.61, 0.1), (2.86, -0.37, 0.03)],
            )
            arc(
                'Swept brow',
                'honey',
                [
                    (0.62, 0.52, 0.11),
                    (1.19, 0.62, 0.26),
                    (2.12, 0.84, 0.24),
                    (2.73, 0.79, 0.18),
                    (3.27, 0.47, 0.04),
                ],
            )
        arc('Nostril', 'umber', [(0.29, -1.58, 0.025), (0.54, -1.52, 0.09), (0.76, -1.56, 0.035)])
        corner = -2.02 if serene else -2.76
        arc(
            'Upper lip',
            'rose',
            [(0, -2.31, 0.13), (0.38, -2.23, 0.16), (0.85, -2.32, 0.12), (1.44, corner, 0.02)],
        )
        arc(
            'Lower lip',
            'rose',
            [(0, -2.61, 0.16), (0.53, -2.59, 0.155), (1, -2.49, 0.09), (1.44, corner, 0.02)],
        )
        arc(
            'Mouth',
            'umber' if serene else 'ink',
            [(0, -2.45, 0.088), (0.51, -2.41, 0.09), (0.96, -2.4, 0.085), (1.44, corner, 0.02)],
            0.17,
        )
        # Turn the ears out from the jaw. The longer lobes frame the Buddha.
        height = 4.52 if serene else 2.5
        r.put((s * 4, -0.86, 0.85), (1.5, height, 1.67), skin, 'bead', roll(-s * 0.16))
        r.put(
            (s * 4.14, -0.44, 1.5),
            (0.56, height * 0.55, 0.45),
            'honey',
            'bead',
            roll(-s * 0.16),
        )
    if serene:
        r.ball((0, 1.63, 4.29), 0.66, 'lemon')


def coiffure(r):
    """Swept forelock over a full crown, with shorter locks at the temples."""
    r.put((0, 2.64, -0.35), (9.36, 5.14, 8.72), 'gold', 'orb')
    for s in SIDES:
        stroke(
            r,
            'Temple',
            'gold',
            [
                (s * 3.21, 3.2, 1.54, 1.26),
                (s * 3.9, 2.2, 1.17, 0.85),
                (s * 4.04, 0.94, 0.79, 0.52),
                (s * 4, 0.12, 0.57, 0.18),
            ],
        )
    stroke(
        r,
        'Forelock',
        'gold',
        [
            (-4.2, 1.76, 1.57, 0.32),
            (-3.58, 2.73, 2.55, 0.88),
            (-2.35, 3.54, 3.04, 1.11),
            (-0.75, 3.82, 3.45, 1.23),
            (1.13, 3.81, 3.24, 1.22),
            (2.8, 3.97, 2.5, 1.03),
            (4.2, 4.54, 1.62, 0.66),
            (4.88, 5.23, 1.1, 0.09),
        ],
    )
    for j in range(3):
        stroke(
            r,
            'Hair ridge',
            'lemon' if j != 1 else 'honey',
            [
                (-4 + j * 0.4, 1.78 + j * 0.19, 2.15 + j * 0.57, 0.04),
                (-3 + j * 0.44, 2.67 + j * 0.24, 3.39 + j * 0.36, 0.14),
                (-1.73 + j * 0.39, 3.08 + j * 0.29, 4.12 + j * 0.13, 0.18),
                (0.25, 3.03 + j * 0.36, 4.39 + j * 0.13, 0.17),
                (2.02, 3.13 + j * 0.36, 3.87 + j * 0.1, 0.15),
                (3.71, 3.86 + j * 0.31, 2.78, 0.11),
                (4.68, 5.03, 1.47, 0.02),
            ],
        )


def buddha(r, f):
    if r.stone:
        return stone.buddha(r, f)
    put, ball, limb = r.put, r.ball, r.limb
    # A vertical aureole, a crown of curls, long ears and folded robes.
    radius = 8.6 if f < 3 else 9.3
    with r.joint((0, 3, -4), pitch(pi / 2)):
        put(ZERO, (radius * 2.2, 6, radius * 2.2), 'gold', 'halo')
        for j in range(32):
            a = 2 * pi * j / 32
            if (j + f) % 4 == 0:
                put(
                    (radius * cos(a), 0, radius * sin(a)),
                    (1.05, 1.1, 1.1),
                    'lemon' if (j + f) % 4 else 'gold',
                    'bead',
                    yaw(-a),
                )
    put((0, 0.1, 0), (4.7, 4.9, 4.5), 'amber')
    with r.joint((0, 4.28, 0), pitch(-0.04)):
        features(r, True)
        put((0, 2.01, -0.14), (9.18, 8.3, 8.95), 'ink', 'cap')
        # Staggered curls rise into the topknot above the hairline.
        for row, (radius, height, count) in enumerate(
            [(4.1, 2.53, 17), (3.74, 3.61, 15), (2.99, 4.64, 12), (1.93, 5.29, 8)]
        ):
            for k in range(count):
                a = 2 * pi * (k + 0.5 * (row % 2)) / count
                x = radius * sin(a)
                y = height - 0.48 * sin(a) ** 2
                z = radius * cos(a)
                if cos(a) > 0 and row < 2:
                    z = max(z, surface(BUDDHA, x, y) - 0.06)
                put(
                    (x, y, z),
                    (1.79,) * 3,
                    'cobalt' if (row + k) % 2 else 'ink',
                    'orb',
                )
        put((0, 5.98, -0.34), (3.57, 3.28, 3.28), 'cobalt')
        put((0, 5.52, -0.34), (3.68, 0.76, 3.44), 'gold', 'bead')
    put((0, -4.67, 0), (12, 10, 8.2), 'ruby', 'mantle')
    for s in SIDES:
        limb((s * 4, -1.88, 0), (s * 6.02, -6.05, 2.62), 3.01, 'amber', 'orb')
        put((s * 4.52, -2.2, 0.62), (4.9, 4.81, 5.9), 'ruby', 'orb', roll(s * 0.52))
        put((s * 4, -7.68, 2), (10.6, 4.8, 7.8), 'ruby', 'orb', turn=roll(-s * 0.15))
        stroke(
            r,
            'Robe hem',
            'gold',
            [
                (s * 3.93, -0.18, 1.17, 0.33),
                (s * 3.13, -1.23, 2.55, 0.39),
                (s * 1.56, -2.4, 3.71, 0.35),
                (-s * 0.9, -3.57, 4.2, 0.28),
                (-s * 3.9, -4.15, 3.54, 0.12),
            ],
        )
        for j in range(2):
            stroke(
                r,
                'Silk fold',
                'rose' if j else 'gold',
                [
                    (s * 8.87, -7.84 - j * 0.58, 3.6, 0.06),
                    (s * 7.12, -7.12 - j * 0.67, 5.13, 0.17),
                    (s * 5, -6.89 - j * 0.72, 5.89, 0.23),
                    (s * 3, -6.82 - j * 0.72, 5.69, 0.17),
                    (s * 1.36, -7.2 - j * 0.71, 5.32, 0.04),
                ],
            )
        height = [-6, -5, -3.5, -2.65, -2, -3][f]
        limb((s * 6, -6, 2.65), (s * 1.08, height - 0.73, 5.59), 2.02, 'amber')
        with r.joint((s * 0.67, height, 6.15), roll(s * 0.105)):
            put(ZERO, (1.62, 2.31, 1.78), 'amber', 'orb')
            for j in range(4):
                put(
                    (s * (0.43 - j * 0.31), 1, 0.22 + 0.13 * j),
                    (0.48, 2.4 - abs(j - 2) * 0.28, 0.56),
                    'amber',
                    'bead',
                )
            put((-s * 0.43, 0.06, 0.7), (0.71, 1.8, 0.82), 'amber', 'bead', roll(-s * 0.27))
    put((0, -11, 0), (19, 2.3, 11.3), 'ruby')
    for j in range(-5, 6):
        a = j * 0.28
        put(
            (9 * sin(a), -10.4, 6.55 * cos(a * 0.66)),
            (3.47, 4 if f >= 2 else 3, 2.6),
            'pink' if j % 2 else 'amber',
            'plate',
            roll(-a * 0.78),
        )
    if f >= 4:
        ball((0, -2.2, 6.8), 2.2, 'ice')


def trump(r, f):
    if r.stone:
        return stone.statesman(r, f)
    put, limb = r.put, r.limb
    rounded = tailoring('rounded')
    high = f in (2, 5)
    put((0, -3, 0), (11.35, 9.3, 6.8), 'cobalt', tailoring('jacket'))
    put((0, 1.07, 0.52), (4.77, 5.16, 5.42), 'peach')
    put((0, -0.95, 3.52), (5.9, 3.64, 1.1), 'ice', tailoring('lapel'))
    for s in SIDES:
        put((s * 2.5, -1.72, 3.35), (2.28, 6.3, 0.83), 'sky', tailoring('lapel'), roll(-s * 0.43))
        put((s * 3.51, -0.54, 3.42), (2.12, 3.08, 0.97), 'cobalt', tailoring('lapel'), roll(-s * 0.91))
        put((s * 1.41, -0.01, 4), (1.9, 2.23, 0.69), 'ice', tailoring('lapel'), roll(s * 0.31))
    put((0, -2.95, 4.04), (1.43, 5.03, 0.86), 'ruby', rounded, roll(pi))
    put((0, -0.51, 4.16), (1.7, 1.53, 1.03), 'ruby', rounded)
    put((0, -6, 3.23), (8.39, 0.75, 0.91), 'ink', rounded)
    put((0, -6, 3.69), (1.76, 0.91, 0.39), 'gold', rounded)
    with r.joint((-0.35 if f in (1, 2) else 0.35, 6.28 if high else 5.58, 0.75), yaw(0.11)):
        features(r, False)
        coiffure(r)
    for s in SIDES:
        kick = (s < 0 and f == 2) or (s > 0 and f == 5)
        toe = (s * 6.8, -8.65, 1) if kick else (s * 3.45, -11, 0)
        knee = (s * 5.75, -7.63, 1.48) if kick else (s * 3.2, -8.6, 0.18)
        limb((s * 2.6, -6, 0), knee, 3.65, 'cobalt', rounded)
        limb(knee, toe, 3.4, 'cobalt', rounded)
        put((toe[0], toe[1] - 0.59, toe[2] + 0.52), (4.65, 2.22, 5.39), 'ink', rounded)
        lift = ([0, 2, 4, 0, 0, 4] if s < 0 else [0, 0, 4, 0, 2, 4])[f]
        grip = (s * 9.25, lift - 0.5, 1)
        elbow = (s * 6.85, lift * 0.25 - 1.88, 0.3)
        limb((s * 4.21, -0.22, 0), elbow, 3.09, 'cobalt', rounded)
        limb(elbow, grip, 2.58, 'cobalt', rounded)
        limb((s * 8.43, lift * 0.76 - 0.9, 0.83), grip, 2.05, 'ice', rounded)
        r.ball(grip, 2.25, 'peach')
        for j in range(3):
            put((grip[0], grip[1] + j * 0.51 - 0.52, 2.06), (1.47, 0.58, 0.75), 'peach', 'bead')
        with r.joint(grip, yaw(-s * 0.16)):
            # A single flag with raised bands avoids coplanar stripe edges.
            put((0, 3.6, 0), (0.51, 8, 0.51), 'ice', rounded)
            put((s * 2.58, 5.32, 0), (5.36, 4.28, 0.58), 'ruby', rounded)
            for j in (1, 3):
                put((s * 2.58, 7 - j * 0.84, 0.27), (5.21, 0.86, 0.19), 'ice', rounded)
            put((s * 1.15, 6.08, 0.39), (2.28, 2.45, 0.33), 'cobalt', rounded)

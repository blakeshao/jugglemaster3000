"""Abstract concrete spectators. Dimensions in the rig's Y-up, Z-forward space."""

from math import pi, sin

from studio import SIDES, ZERO, pitch, roll, yaw

# Light to dark mixes in the concrete column of the shared palette.
WHITE, PALE, WALL, GREY, SLATE, COAL, VOID = 'ice', 'sky', 'violet', 'lime', 'gold', 'deep', 'ink'


def frame(r, center, size, thickness, tone):
    """An open rectangular tube, looking through along the local Z axis."""
    x, y, z = center
    w, h, d = size
    for s in SIDES:
        r.put((x, y + s * (h - thickness) / 2, z), (w, thickness, d), tone)
        r.put((x + s * (w - thickness) / 2, y, z), (thickness, h - 2 * thickness, d), tone)


def hound(r, f, beg, low, wag, stretch, head, turn):
    put = r.put
    # One long lintel on two piers. Pull them apart in the running pose.
    put((-1, -1.1 - low, 0), (5, 6, 3.7) if beg else (10.5, 2.55, 3.7), WALL)
    put((-4 - stretch, -3.87, 0), (2.4, 4.65, 4.34), SLATE)
    if beg:
        put((2.87, -1 + wag, 0), (1.9, 1.9, 4.41), PALE)
    else:
        put((2 + stretch, -3.87, 0), (1.8, 4.65, 3.72), GREY)
    put((-6.31, 0.13 - low, 1.21 * wag), (1.45, 4.37, 1.65), PALE)
    with r.joint(head, turn):
        put((0, 1.22, 0), (6.33, 2.18, 5.8), PALE)
        put((0, -0.16, -1.35), (4.1, 2.7, 2.31), VOID)
        put((0, -1.56, 1.31), (4.66, 1.76, 6.53), WHITE)
        for s in SIDES:
            if r.variant % 2:
                put((s * 3.33, 0, -0.5), (1.14, 4.65, 2.08), SLATE)
            else:
                put((s * 2.07, 3, -0.82), (1.48, 2.5, 2.35), COAL)
        if f in (4, 9):
            put((0, -2.8, 3.74), (1.32, 1.55, 1.03), SLATE)


def torso(r, role, bottom, top):
    put = r.put
    y = (bottom + top) / 2
    h = top - bottom
    if role == 30:
        # The tie is a freestanding blade suspended between two walls.
        put((-2.45, y, 0), (2.43, h, 4.12), SLATE)
        put((2.71, y, -0.81), (1.6, h, 3.47), COAL)
        put((0, y + 0.51, 2.07), (1.1, h - 1.22, 1.65), WHITE)
    elif role in (50, 60):
        put((-0.85, y, -0.72), (3.68, h, 3.36), COAL)
        put((0.63, top - 1.17, 0), (7.14, 2.34, 5.1), WALL if role == 50 else SLATE)
        put((-0.48, bottom + 0.88, 0), (8.63, 1.76, 5.82), PALE)
        if role == 50:
            put((2.34, y, 2.01), (1.64, h, 1.78), GREY)
    elif role == 80:
        frame(r, (0, y, 0), (5.25, h, 3.89), 1.11, PALE)
    else:
        put((0, top - 0.86, 0), (7.36, 1.72, 4.46), WHITE)
        put((-0.81, y, -0.2), (2.75, h, 3.36), GREY)
        put((1.23, bottom + 0.62, 0), (4.95, 1.24, 4.09), WALL)


def head(r, role, closed):
    """The gap between offset volumes blinks. Only a small pier sits in shadow."""
    put = r.put
    gap = 0.23 if closed else 1.54
    side = -1 if r.variant % 2 else 1
    put((side * 0.74, -1.41 - gap / 2, 0), (6.34, 2.82, 5.33), WHITE if role in (50, 80) else WALL)
    put((-side * 1.23, 0, -0.82), (3.21, 3.36, 3.25), VOID)
    put((-side * 0.74, 1.05 + gap / 2, 0), (8.02, 2.1, 6.17), PALE)
    if role == 20:
        put((-0.89, 1.22 + gap / 2, 0.84), (10.52, 1.32, 8.82), SLATE)
        put((1.26, 2.93, -0.47), (4.46, 2.16, 5.69), GREY)
    elif role == 30:
        put((-3.76, 1.54, 0.91), (1.97, 5.86, 5.64), SLATE)
        put((1.53, 3.15, -0.32), (6.47, 2.33, 5.52), COAL)
    elif role == 40:
        # Square bow above the raised arm.
        frame(r, (-2.12, 3.02, 3.05), (3.87, 4.04, 2.19), 1.03, GREY)
    elif role == 50:
        put((-1.49, 3.17, -0.96), (6.16, 3.39, 4.78), COAL)
        put((2.32, 3.43, 2.55), (6.04, 1.08, 1.72), GREY)
        put((4.65, 1.62, 2.53), (1.34, 3.52, 1.73), PALE)
    elif role == 60:
        put((0, 2.14, 0), (11.43, 2.49, 7.18), COAL)
        for s in SIDES:
            put((s * 4.89, -0.21, -1.21), (1.53, 4.7, 4.73), SLATE)
            put((s * 3.64, 3.37, 3.72), (1.37, 3.95, 1.61), WHITE)
        put((0, 2.14, 3.77), (7.79, 1.48, 1.54), WHITE)
    else:
        with r.joint((0, 4.89, 0), pitch(pi / 2)):
            frame(r, ZERO, (8.33, 6.57, 1.04), 1.24, GREY)


def pom(r, hand, f):
    with r.joint(hand, yaw(0.54 * sin(f))):
        frame(r, ZERO, (4.88, 4.88, 2.8), 1.39, PALE)


def wing(r, s):
    for i in range(3):
        width = 8.9 - i * 2.4
        r.put((s * (width / 2 + 0.74), 2.35 - i * 2.38, 0), (width, 1.44, 2.37), WHITE)


def buddha(r, f):
    put = r.put
    # A broken portal with room for light between the crown and the uprights.
    for s in SIDES:
        put((s * 9.23, 3.84, -4.32), (2.18, 17.26, 3.07), WALL)
        put((s * 6.89, 11.41, -4.32), (7.04, 2.16, 3.07), WALL)
    # A single long shadow replaces the eyes under the stepped crown.
    put((0, 2.22, 0), (8.13, 3.72, 6.41), PALE)
    put((0, 4.42, -0.69), (6.33, 1.29, 4.7), VOID)
    put((0, 6.24, 0), (10.94, 2.58, 7.67), WHITE)
    put((0, 8.64, 0), (7.31, 2.24, 5.95), SLATE)
    put((0, 10.95, 0), (3.18, 2.51, 3.2), GREY)
    put((0, 4.17, 3.71), (1.19, 4.06, 1.85), WALL)
    height = [-5.53, -4.72, -3.5, -2.65, -2, -3][f]
    for s in SIDES:
        put((s * 5.02, 2.11, 0), (1.23, 4.19, 3.67), GREY)
        # Folded arms enclose a second opening around the praying hands.
        put((s * 5.49, -3.42, -0.91), (3.54, 5.7, 6.25), SLATE)
        put((s * 4.48, -5.61, 3.47), (5.31, 2.21, 4.67), PALE)
        put((s * 1.12, height, 5.13), (1.61, 5.62, 2.26), WHITE)
    put((0, -7.86, 0), (21.08, 2.61, 10.88), GREY)
    put((0, -9.98, -0.52), (10.25, 2.46, 7.8), COAL)
    put((0, -11.62, 0), (23.26, 1.9, 11.73), PALE)


def statesman(r, f):
    put = r.put
    # Split monolith, suspended tie and two waving striped standards.
    put((0, -0.71, 0), (11.51, 2.71, 6.36), COAL)
    put((0, -3.41, 3.43), (1.88, 7.83, 1.63), WHITE)
    for s in SIDES:
        put((s * 4.09, -3.7, 0), (3.33, 7.26, 6.25), SLATE)
        kick = (s < 0 and f == 2) or (s > 0 and f == 5)
        if kick:
            put((s * 5.42, -8.98, 0.73), (7.24, 3.32, 4.59), COAL)
        else:
            put((s * 3.74, -10.03, 0), (3.59, 4.44, 5.04), COAL)
        lift = ([0, 2, 4, 0, 0, 4] if s < 0 else [0, 0, 4, 0, 2, 4])[f]
        put((s * 7.46, -2.64, 0), (4.18, 2.86, 3.45), COAL)
        put((s * 9.28, lift - 1.14, 0), (2.61, 3.7, 3.45), GREY)
        put((s * 9.28, lift + 3.33, 0), (0.85, 7.95, 0.96), WALL)
        for j in range(3):
            put((s * 11.77, lift + 6.74 - j * 1.85, 0), (5.51, 1.17, 1.45), PALE if j == 1 else COAL)
        put((s * 10.05, lift + 5.95, 0.79), (2.24, 2.95, 0.83), SLATE)
    with r.joint((-0.49 if f in (1, 2) else 0.49, 5.36 if f in (2, 5) else 4.73, 0.75), yaw(0.11)):
        put((0.43, -2.22, 0), (9.12, 3.92, 7.23), WALL)
        put((-1.76, 0.39, -1.2), (5.9, 2.29, 3.8), VOID)
        put((0, 0.21, 3.5), (1.64, 3.48, 1.73), PALE)
        # A long, offset overhang sweeps across a much shorter upper slab.
        put((1.29, 2.49, 0.64), (11.58, 2.94, 9.18), WHITE)
        put((-1.79, 5.01, -0.14), (8.16, 2.24, 7.19), GREY)
        put((-5.09, 2.11, -0.19), (2.63, 5.66, 5.89), SLATE)


def mecha(r, f):
    put = r.put
    winged = r.variant == 0
    tone = PALE if winged else GREY
    # Two piers supporting the shoulder beam, with open bays for the chest.
    for s in SIDES:
        x = s * (4.84 if winged else 5.43)
        put((x, -10.91, 0), (5.23 if winged else 6.79, 10.28, 6.84), tone)
        put((x, -3.9, -0.91), (3.59, 5.61, 4.12), COAL)
        put((s * 9.76, 0.56, 0), (4.56, 9.67, 4.82), SLATE)
        frame(r, (s * 3.99, 3.25, 0), (7.15, 8.64, 8.12), 1.86, tone)
    put((0, 7.41, 0), (24.42, 2.67, 7.62), COAL)
    if winged:
        # Two tall open wings fan out behind a stepped tuning-fork crest.
        spread = [0.19, 0.24, 0.35, 0.4, 0.45, 0.21, 0.18][f]
        for s in SIDES:
            with r.joint((s * 8.57, 8.68, -4.69), roll(s * spread)):
                frame(r, (s * 1.58, -4.49, 0), (7.54, 21.47, 3.64), 1.82, GREY)
            put((s * 10.8, 8.94, 0), (7.6, 5.22, 7.23), WALL)
            put((s * 3.49, 12.97, 0), (4.04, 3.82, 7.32), WHITE)
            put((s * 3.2, 13.01, 4.26), (5.28, 1.92, 1.81), PALE)
            put((s * 6, 14.84, 4.26), (1.95, 4.31, 1.81), PALE)
        put((0, 10.21, -0.32), (8.31, 3.91, 5.35), VOID)
        put((0, 10.01, 4.22), (2.86, 6.91, 3.02), SLATE)
        frame(r, (11.59, 0.1, 5.21), (7.33, 17.67, 3.61), 2.06, WHITE)
    else:
        put((0, 9.91, 0), (10.74, 4.83, 9.44), VOID)
        put((0, 13.99, 0), (15.13, 4.25, 11.61), WALL)
        x = [0, -1.5, -3, -2, 1, -3, -3.6][f]
        put((x, 10.21, 5.17), (2.69, 2.69, 1.86), WHITE)
        put((0, 6.97, 4.83), (5.98, 4.35, 4.49), SLATE)
        put((-11.28, 7.26, 0), (7.93, 7.16, 9.51), GREY)
        put((-13.48, 11.16, 0), (3.07, 7.98, 6.44), PALE)
        guard = [12, 12, 11, 8, 3.8, 12, 12][f]
        z = 8 if f in (3, 4) else 5
        put((guard, 2, z), (8.74, 22.48, 3.21), SLATE)
        put((guard - 2.68, 3.24, z + 2.04), (3.42, 22.46, 2.87), PALE)
        put((guard + 2.66, 4.38, z + 2.05), (3.04, 6.27, 2.91), WALL)


def span(r, i, w, length):
    """Alternating transverse frames and bridge decks around a narrow spine."""
    put = r.put
    put(ZERO, (w * 0.37, w * 0.29, length + w * 0.37), COAL)
    if i % 2:
        frame(r, ZERO, (1.23 * w, 1.29 * w, length * 0.84), w * 0.24, PALE)
        # A stepped dorsal ridge, interrupted at every other rib.
        if i % 4 == 1:
            put((0, 0.8 * w, 0), (0.63 * w, 0.45 * w, length * 0.85), GREY)
    else:
        put((0, 0.23 * w, 0), (w * 0.82, w * 0.29, length * 0.95), WALL)
        put((0, -0.28 * w, 0), (w * 0.85, w * 0.31, length * 0.96), SLATE)
    if i == 29:
        for j in (-1, 0, 1):
            depth = 11 - 4 * abs(j)
            put((0, j * 3, -depth / 2), (3.51, 1.89, depth), WHITE if j else GREY)


def dragon_head(r, f, phase):
    put = r.put
    breath = (f + 5) % 12
    opening = max(0, sin(pi * breath / 6))
    # Two overhanging roofs and a dark recessed slit, echoed in the jaw.
    put((0, 1.44, -1.26), (10.17, 7.99, 8.57), VOID)
    put((0, 4.45, 0), (17.35, 3.37, 13.68), PALE)
    put((0, -1.29, 3), (10.48, 2.48, 16.51), WALL)
    put((0, -0.34, 10.16), (7.38, 1.67, 3.3), PALE)
    with r.joint((0, -4.54, 1.22), pitch(0.04 + 0.31 * opening)):
        put((0, 0, 4.21), (9.58, 2.32, 10.54), PALE)
        for j in (-1, 0, 1):
            h = 4.8 - 1.64 * abs(j)
            put((j * 2.68, -1 - h / 2, 7.83), (1.6, h, 2.86), GREY if j else PALE)
    for s in SIDES:
        put((s * 4.88, 1.44, 3.66), (2.47, 1.83, 2.21), WHITE)
        put((s * 4.37, -3.53, 10.55), (1.55, 3.87, 1.53), WHITE)
        # Comb-like cheek fins and open, forked horns.
        for j in range(3):
            put((s * 7.02, 0.48 - j * 3.05, -1.35), (6.54 - j * 1.18, 1.76, 8.74), PALE if j % 2 else GREY)
        put((s * 4.08, 8.37, -2.34), (2.03, 8.12, 3.36), SLATE)
        put((s * 6.29, 8.36, -2.36), (5.89, 1.74, 3.39), WALL)
        put((s * 8.21, 10.36, -2.36), (1.91, 5.72, 3.39), PALE)
        with r.joint((s * 4, -1.14, 9.76), roll(s * 0.12 * sin(2 * phase))):
            put((s * 4.92, 0, 0), (11, 1.12, 1.46), WHITE)
            put((s * 10, 0, -3.71), (1.25, 1.15, 8.84), WHITE)
            put((s * 10, -2.33, -7.48), (1.29, 5.81, 1.49), WHITE)
            put((s * 8.67, -4.64, -7.48), (3.93, 1.15, 1.49), WHITE)
    if 0 < breath < 5:
        for j in (-1, 0, 1):
            length = 4 + 9 * opening - abs(j) * 4
            put(
                (j * 2.75, -4.12 + sin(phase * 4 + j), 10 + length / 2),
                (2.03, 2.35, length),
                WHITE if not j else GREY,
            )

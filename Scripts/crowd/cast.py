"""Character poses indexed by the game cels in Spectator.cycle."""

from math import cos, pi, sin

import stone as concrete
from studio import SIDES, ZERO, pitch, roll, yaw


def dog(r, f):
    put, ball, limb = r.put, r.ball, r.limb
    beg, sniff = f >= 10, f in (8, 9)
    low, wag = 1.1 if f == 2 else 0, (-1) ** f
    stretch = 1.9 if f in (3, 4) else 0
    coat = r.base
    if 5 <= f <= 7:
        r.origin.y = -0.4
        r.turn = pitch(pi + wag * 0.45)
    head = (1 if beg else 2.4, -1.9 + 0.5 * wag if sniff else 1.75 - low, 0)
    turn = yaw(1.06 + 0.12 * wag) @ pitch(0.45 if sniff else -0.08)
    if r.stone:
        return concrete.hound(r, f, beg, low, wag, stretch, head, turn)
    put((-1, -2, 0) if beg else (-0.8, -1.6 - low, 0), (5, 7, 4.8) if beg else (9.5, 4.7, 5), coat)
    limb((-3, -1.8 - low, 0), (-5.7, 0.4 - low, 1.8 * wag), 1.6, coat, 'ear')
    for s in SIDES:
        z = s * 1.55
        back = (-3.8 - stretch, -5.25, z)
        paw = (3, -1 + wag, z) if beg else (2 + stretch, -5.25, z)
        limb((-3, -1.8 - low, z), back, 1.65, coat)
        limb((0, 0, z) if beg else (2, -1.4 - low, z), paw, 1.65, coat)
        for x, y, z in (back, paw):
            put((x + 0.27, y, z), (2.2, 1.6, 1.85), coat, 'paw')
    with r.joint(head, turn):
        put((0, -2.5, 0), (5.8, 1.1, 5.9), 'gold')
        ball((0, -3, 2.9), 1.05, 'lemon')
        put(ZERO, (6.4, 5.9, 5.6), coat)
        for s in SIDES:
            flop = r.variant in (1, 3, 5)
            put(
                (s * 2.8, 1 if flop else 2.05, 0.1),
                (2.45, 4 if flop else 3.8, 2.4),
                coat,
                'orb' if flop else 'ear',
                roll(s * (0.32 if flop else -0.42)),
            )
            ball((s * 1.23, 0.55, 2.7), 1.08, 'ink')
            ball((s * 1.23 - 0.11, 0.72, 3.18), 0.28, 'ice')
        put((0, -1.15, 2.45), (3.6, 1.9, 2.9), 'ice')
        put((0, -0.65, 3.82), (1.4, 1.1, 1.2), 'ink', 'paw')
        if f in (4, 9):
            put((0, -2, 3.4), (1.5, 1.7, 0.9), 'pink')


def person(r, role, f):
    put, ball, limb = r.put, r.ball, r.limb
    v, stone = r.variant, r.stone
    kid, office, cheer, angel = role == 20, role == 30, role == 40, role == 80
    stunt = office and 4 <= f <= 6
    fallen = stunt and v == 2 and f >= 5
    sleepy = kid and v == 3 and 2 <= f <= 5
    crouch = sleepy or (office and f == 3) or (cheer and f == 1)
    bob = -1.6 if crouch else sin(f * 1.2) * 0.45
    lift = f - 3 if stunt else 0
    split = cheer and f in (3, 4)
    kick = (kid and v == 2 and 2 <= f <= 4) or (cheer and f == 7) or (stunt and v in (0, 4))
    coat = 'deep' if stone and office else r.base
    head = (3.45 if kid or angel else 4.5) + bob
    hip = (-4.9 if kid or angel else -6) + bob * 0.25
    lean = 1.46 if fallen else (0.1 if v < 3 else -0.1) * lift
    r.turn = roll(lean)
    r.origin.y = -4 if fallen else 0
    # Aero cheerleaders keep the continuous bell-shaped body through jumps.
    legs = stone or (kick and not cheer)
    if legs:
        for s in SIDES:
            extended = split or (s > 0 and kick)
            foot = (s * 7, hip + lift, 2.5) if extended else (s * 1.85, hip - 1.6, 0.3)
            if stone:
                x, y, z = foot
                if extended:
                    put((x * 0.78, y, z), (5.4, 2.14, 3.11), 'deep')
                else:
                    put((s * 2.08, y + 0.54, z), (2.07, 3.48, 3.11), 'deep')
                continue
            limb((s * 1.6, hip + 1.7, 0), foot, 2.25, coat)
            put(foot, (2.7, 1.55, 3.3), 'ink', 'paw')
    bottom = hip if legs else hip - 2.1
    top = head - (3.35 if stone else 2.6)
    if stone:
        concrete.torso(r, role, bottom, top)
    else:
        put((0, (bottom + top) * 0.5, 0), (11.2, top - bottom, 8.9), coat, 'mantle')
        if office:
            put((0, -2, 3.92), (1.55, 5, 0.9), 'gold', 'plate', roll(lean))
        if role in (50, 60):
            put((0, hip + 2, 0), (11.6, 1.8, 9.4), 'gold' if role == 50 else 'deep')
    grip = ([-6, -5, -4, -2, 1, 3][f], -2.5, 4.6) if role == 50 else None
    for s in SIDES:
        hand = (s * (4.7 if stone else 5.8), hip + 0.4, 0.7)
        if cheer:
            raised = f >= 5 and (f != 6) == (s < 0)
            hand = (s * 8, 6 if raised else [0, -4, 3, 6, 7, 0, 0, 0][f], 1.8)
            if stone:
                concrete.pom(r, hand, f)
            else:
                with r.joint(hand, roll(0.5 * f)):
                    for j in range(5):
                        a = j * 2 * pi / 5
                        ball((cos(a) * 1.65, sin(a) * 1.65, 0), 2.4, 'pink' if j % 2 else 'gold')
                    ball((0, 0, 1.1), 2.7, 'ice')
        elif role == 60 and s > 0:
            hand = (5, -3, 3.6)
        elif grip and s < 0:
            hand = grip
        elif kid and v == 4:
            hand = (3 * s, -2, 4.5)
        elif stunt and not fallen:
            hand = (s * 7, lift + 1, 2)
        elif office and f <= 2:
            hand = (s * (5 - f * 2), -1.6, 5)
            ball(hand, 2.35, 'ice')
        elif kid and v == 1 and f >= 3:
            hand = (s * 6.7, 4.5, 1)
        if not stone:
            limb((s * 3.4, top - 1.2, 0), hand, 3.9, coat)
        elif not cheer and not angel and not (office and f <= 2):
            x, y, z = hand
            put((x * 1.11, y + 1.26, z), (1.75, 3.71, 2.81), coat)
        if angel:
            beat = [0.65, 0.97, 0.31, -0.23, -0.41, -0.1][f]
            with r.joint((s * 2.8, 0, -1.1), roll(s * beat) @ yaw(s * beat)):
                if stone:
                    concrete.wing(r, s)
                    continue
                for i in range(3):
                    limb((0, -i, 0), (s * (8 - 2 * i), 2 - 2 * i, 0), 2.45, 'ice', 'plate')
    with r.joint((0, head, 0.2), yaw(0)):
        if stone:
            concrete.head(r, role, sleepy or f == 1)
        else:
            put(ZERO, (8.2,) * 3, r.base)
            if kid:
                put((0, 2.12, 0), (8.6, 4.75, 8), 'gold', 'cap')
                put((0, 2, 0.7), (10, 0.9, 9.5), 'gold')
            elif office:
                put((0, 3.05, 0), (8.7, 2.7, 8), 'ink')
            elif cheer:
                ball((-3.4, 2, 1.8), 3, 'pink')
                ball((-1.5, 3.2, 2.3), 3, 'pink')
                ball((-2.4, 2.45, 2.85), 1.3, 'lemon')
            elif role == 50:
                ball((-0.9, 3.2, -1.7), 4.1, 'ink')
                for j in range(5):
                    ball((2.2 + cos(j * 1.257), 2.6 + sin(j * 1.257), 2.3), 1.35, 'pink')
                ball((2.2, 2.6, 2.95), 1.18, 'lemon')
            elif role == 60:
                put((0, 2.55, 0), (9.5, 3.35, 8.9), 'ink')
                for s in SIDES:
                    limb((0, 1.65, 4.35), (s * 4.5, 4.45, 2.4), 1.6, 'gold', 'fang')
                ball((0, 2.1, 4.55), 1.9, 'lemon')
            elif angel:
                put((0, 4.95, 0), (7.7,) * 3, 'gold', 'halo')
        if kid and v == 0 and f >= 2:
            ball((1.2, -1.4, 5.3), [0, 0, 2, 4, 6.5, 1.5, 0.8][f], 'pink')
    if kid and v == 2:
        ball((7.5, [-6, -6, -3, 1, 5, 1, -3][f], 1), 3.6, 'ice')
    elif sleepy:
        ball((5, 3, 1), 1.1, 'sky')
        ball((6, 2 + f, 1), 1.8, 'sky')
    elif kid and v == 4:
        put((0, -2, 4.5), (6, 3.5, 1.1), 'ink')
        put((0, -2, 5), (3, 1.8, 0.4), 'ice')
    elif office and lift and v and not fallen:
        put((7, lift + 2, 2), (6 if v == 4 else 3.2, 3.6, 3), 'gold' if v == 1 else 'ink')
        put((7, lift + 3.7, 2), (3.3, 1.4, 3.2), 'ice')
    elif grip:
        with r.joint(grip, yaw(f * 0.19 - 0.4)):
            for j in range(-2, 3):
                if stone:
                    h = 5.9 - abs(j) * 0.9
                    put((j * (1.36 if f else 0.4), h / 2, 0), (1.28, h, 1.15), 'ice' if j % 2 else 'violet')
                    continue
                a = j * (0.36 if f else 0.09)
                limb(ZERO, (sin(a) * 5.5, cos(a) * 5.5, 0), 1.5, 'ice' if j % 2 else 'gold')
    elif role == 60:
        with r.joint((5, -3, 4.6), roll([1.14, 1.55, 2, 0.7, 0, -0.48][f])):
            limb(ZERO, (7, 0, 0), 1.25, 'ice')
            limb((0, -1.75, 0), (0, 1.75, 0), 1.15, 'gold')


def bow(r, f):
    grip, string = (3, 0, 0), ([6, 4, 2, 0, 7][f] - 8, 0, 0)
    for s in SIDES:
        end, bend = (-2, 5.8 * s, 0), (1.8, 3.4 * s, 0)
        r.limb(grip, bend, 1.2, 'gold')
        r.limb(bend, end, 1.1, 'gold')
        r.limb(end, string, 0.4, 'ice')
    r.limb((-5, -1.4, 0), grip, 1.6, r.base)
    if 1 <= f <= 3:
        tip = (string[0] + 11, 0, 1)
        r.limb(string, tip, 0.7, 'ice')
        r.ball(tip, 1.9, 'gold')


def robot(r, f):
    """Both suits fire toward local -X. ComboCrowd mirrors the left seat."""
    put, limb = r.put, r.limb
    winged = r.variant == 0
    armor = 'ice' if winged else 'lime'
    lift = [0, -0.4, 0.35, 0.7, 0.35, 0, 0.5][f] if winged else [0, 0.3, 0, -0.6, -0.8, 0, 0.4][f]
    r.origin.y = lift
    if r.stone:
        concrete.mecha(r, f)
    else:
        for s in SIDES:
            x = s * (4.15 if winged else 5)
            limb((s * 3, -3, 0), (x, -10, 0), 4.5 if winged else 6, armor, 'armor')
            put((x, -11, 0), (5.4 if winged else 7, 7, 6), armor, 'armor', roll(pi + s * 0.09))
            put((x, -9.4, 3), (3.9, 4.6, 2), 'ice' if winged else 'mint', 'armor')
            put((x, -14.3, 1), (6.1 if winged else 7.8, 2.9, 8), 'cobalt' if winged else 'deep', 'slab')
            put((s * 3.7, -3.8, 2), (5.3, 5.8, 4.3), armor, 'armor', roll(pi + s * 0.19))
            put((s * 8.9, 2, 0), (4, 8, 4.1), 'deep', 'slab', roll(s * -0.21))
            put((s * 9.6, -0.5, 0), (4.5, 5.8, 5.3), armor, 'armor')
            put((s * 9.6, -3, 0), (3.8, 3.5, 4), 'ink', 'slab')
        put((0, 0, 0), (9.5, 7, 7), 'deep', 'armor')
        put((0, 4.8, 0), (14, 7.5, 8.8), 'cobalt' if winged else 'ink', 'armor')
        put((0, -2, 4), (3.2, 3.2, 2), 'ruby' if winged else 'jade', 'armor')
        for s in SIDES:
            put((s * 4.2, 5, 4.3), (3.55, 3.1, 1), armor, 'slab', roll(s * 0.12))
            for j in (-0.6, 0.6):
                put((s * 4.2, 5 + j, 4.9), (2.8, 0.72, 0.42), 'ink', 'slab', roll(s * 0.12))
        if winged:
            gundam(r, f)
        else:
            zaku(r, f)

    # The horizontal muzzle projects onto the beam's row through recoil.
    firing = f >= 5
    pivot = (-8, (3.3 if winged else 2.85) - lift, 4.8) if firing else (-9, -1.5, 3.4)
    with r.joint(pivot, roll(0 if firing else 0.83)):
        put((-4, 0, 0), (10, 3.6, 3.1), armor, 'slab')
        put((-7.5, 0, 0.1), (6, 2.4, 2.6), 'deep', 'slab')
        put((-10.4 if winged else -9.7, 0, 0), (1.7, 2.9, 2.9), 'aqua' if winged else 'pink', 'slab')
        put((0, 0, 0), (3.6, 4, 4.2), 'ink', 'slab')


def gundam(r, f):
    put, limb = r.put, r.limb
    spread = [0.22, 0.3, 0.45, 0.54, 0.6, 0.26, 0.24][f]
    for s in SIDES:
        # Two blue flight vanes pivot behind each white shoulder.
        with r.joint((s * 6, 11, -4), roll(s * spread)):
            put((0, -7.9, 0), (6.4, 25.2, 3.5), 'cobalt', 'blade')
            put((s * 3, -9, -0.5), (3.8, 23.5, 2.6), 'ink', 'blade', roll(s * 0.09))
            put((s * 0.8, -4, 1.2), (4, 16.5, 1.6), 'sky', 'blade')
        put((s * 9, 7.6, 0), (6.8, 9, 6.7), 'ice', 'armor', roll(-s * 0.54))
        put((s * 10.8, 10.4, 2.9), (2.8, 1.2, 0.75), 'ruby', 'slab', roll(-s * 0.54))
        put((s * 9.3, 4.7, 2.6), (4, 4.8, 2), 'ice', 'blade', roll(s * 0.32))
    put((0, 6.8, 4.6), (6.8, 2.6, 1.85), 'ruby', 'armor')
    put((0, 10.3, 0.6), (8.8, 8.5, 7.6), 'ice', 'armor')
    put((0, 10.4, 4.3), (7.6, 2.65, 1.05), 'ink', 'armor')
    for s in SIDES:
        put((s * 1.85, 10.6, 4.93), (2.7, 0.88, 0.5), 'lemon', 'slab', roll(s * 0.24))
        put((s * 3.4, 9, 3.35), (1.7, 4.5, 2.5), 'ice', 'armor', roll(-s * 0.25))
        limb((s * 0.54, 11.4, 5.1), (s * 6.9, 16.3, 4.5), 1.65, 'ice', 'blade')
        limb((0, 11.7, 5), (s * 2.6, 16.45, 4.55), 1, 'lemon', 'blade')
    put((0, 12, 5.35), (2.2, 3, 1.85), 'ruby', 'armor')
    put((0, 8.8, 4.7), (4.1, 2.7, 1.65), 'ice', 'armor')
    put((0, 7.8, 5.15), (1.9, 2.05, 1.6), 'ruby', 'armor')
    with r.joint((11, 1, 4.3), roll(0.19)):
        put(ZERO, (6.2, 17, 3), 'ice', 'blade')
        put((0, 2, 1.5), (3.95, 12, 1.4), 'ruby', 'blade')
        put((0, 3, 2.12), (1.6, 9, 1), 'ink', 'blade')


def zaku(r, f):
    put, limb = r.put, r.limb
    put((0, 9.2, 0), (13.6, 11.7, 10.4), 'lime', 'mantle')
    put((0, 10, 3.7), (12.6, 3.7, 4.6), 'ink')
    put((0, 11.5, 0.7), (13.7, 7.4, 10.6), 'lime', 'cap')
    x = [0, -1.5, -3, -2, 1, -3, -3.6][f]
    r.ball((x, 10, 5.75), 2.48, 'pink')
    r.ball((x - 0.3, 10.3, 6.8), 0.74, 'ice')
    put((0, 7.35, 5.2), (5.1, 3.4, 3.8), 'jade', 'armor', roll(pi))
    for j in range(2):
        put((0, 6.8 + j, 7.12), (3.6, 0.42, 0.5), 'ink', 'slab')
    for s in SIDES:
        for j in range(5):
            r.ball((s * (2.35 + j * 0.84), 7.4 + j * 0.18, 5.3 - j * j * 0.21), 1.58, 'deep')
    put((-10, 6.2, 0), (10.3, 10.4, 10.4), 'lime')
    limb((-12, 8, 0), (-15, 15.1, 0), 3.4, 'mint', 'fang')
    put((9.6, 6.3, 0), (7.8, 6.2, 7), 'jade', 'armor')
    # Guard swings across the chest to block a hit.
    guard = [12, 12, 11, 8, 3.8, 12, 12][f]
    with r.joint((guard, 2, 5 if f < 3 or f > 4 else 8), roll(0.12)):
        put(ZERO, (9.1, 23, 3), 'ice', 'armor')
        put((0, 0.4, 1.5), (8, 21.4, 1.6), 'jade', 'armor')
        put((0, 4.25, 2.3), (7, 6, 1.4), 'deep', 'slab')
        for j in (-1, 0, 1):
            limb((j * 2, 4.1, 2.6), (j * 3 + 1.8, 7.6, 6.5), 2.45, 'mint', 'fang')

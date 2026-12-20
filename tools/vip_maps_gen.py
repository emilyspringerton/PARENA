#!/usr/bin/env python3
"""vip_maps_gen.py -- authors PROTECT THE VIP's maps and writes stdlib/shankpit/vip_maps.prn.

The maps are authored here as walls, rooms and props (the shapes a level designer thinks in); the .prn this writes is
the PARENA table SHANKPIT reads (packages/simulation/vip_maps.h turns it into a level). Edit a map here and rerun:

    python3 tools/vip_maps_gen.py            # from the PARENA root; rewrites stdlib/shankpit/vip_maps.prn

then scripts/gen_vip_rules.sh in SHANKPIT. Never hand-edit vip_maps.prn.

Coordinates: SHANKPIT world units, x east, z south, y up, the ground at y 0. A player is 6.5 tall and runs about 60
units a second; a brick cell is 3 units (packages/world/brick_fracture.h), so a 3-thick brick or wood wall is one cell
thick and a charge goes straight through it. Yaw: -90 faces east (+x), 90 west, 0 north (-z), 180 south.

THE MATERIAL LANGUAGE (every map speaks it, so a player learns it once):
  METAL     the skeleton. Indestructible: the map edge, containers, the monument, garage frames. It decides where the
            map can never open, so the flow always has a shape.
  CONCRETE  strong points. Destructible but absorbs half of every hit (cell 120 HP): a charge only craters it. Where a
            team holds.
  BRICK     the breach walls. Placed on purpose where a hole makes a new route: the embassy's side walls, the helipad's
            back wall, every house in OLD TOWN. Where a team breaks through.
  WOOD      soft cover. Cell 60 HP, absorbs a fifth: rifle fire chews through stalls and fences, so cover you hide behind
            for a whole round will not be there at the end of it.
  GLASS     sight without cover. Any shot breaks a cell: storefronts and the bank's front see the street.
"""
import os, sys

METAL, CONCRETE, BRICK, WOOD, GLASS = 0, 1, 2, 3, 4
T = {METAL: 4, CONCRETE: 4, BRICK: 3, WOOD: 3, GLASS: 2}   # default wall thickness by material


class Map:
    def __init__(self, name, half_x, half_z):
        self.name, self.half_x, self.half_z = name, half_x, half_z
        self.boxes = []          # (cx, cz, y0, w, d, h, mat) -- integer world units
        self.spawns = {0: [], 1: []}   # 0 escorts (VIP first), 1 assassins: (x, z, yaw)
        self.extracts = []       # (x, z, radius)
        self.breaches = []       # (wall x, wall z, team role 1 escort / 2 assassin, stand x, stand z)

    # ---- primitives ----
    def block(self, x0, z0, x1, z1, h, mat, y0=0):
        x0, x1 = min(x0, x1), max(x0, x1)
        z0, z1 = min(z0, z1), max(z0, z1)
        if x1 - x0 <= 0 or z1 - z0 <= 0 or h <= 0:
            return
        # centres must be whole units: widen odd extents by one rather than dropping a fraction
        if (x1 - x0) % 2: x1 += 1
        if (z1 - z0) % 2: z1 += 1
        self.boxes.append(((x0 + x1) // 2, (z0 + z1) // 2, y0, x1 - x0, z1 - z0, h, mat))

    def prop(self, cx, cz, w, d, h, mat, y0=0):
        self.block(cx - w // 2, cz - d // 2, cx - w // 2 + w, cz - d // 2 + d, h, mat, y0)

    def wall_x(self, z, x0, x1, h, mat, gaps=(), t=None, y0=0):
        """a wall along x at constant z, from x0 to x1, with doorway gaps (a, b)"""
        t = t or T[mat]
        cuts = sorted(gaps)
        x = x0
        for a, b in cuts:
            self.block(x, z - t // 2, a, z - t // 2 + t, h, mat, y0)
            x = b
        self.block(x, z - t // 2, x1, z - t // 2 + t, h, mat, y0)

    def wall_z(self, x, z0, z1, h, mat, gaps=(), t=None, y0=0):
        t = t or T[mat]
        cuts = sorted(gaps)
        z = z0
        for a, b in cuts:
            self.block(x - t // 2, z, x - t // 2 + t, a, h, mat, y0)
            z = b
        self.block(x - t // 2, z, x - t // 2 + t, z1, h, mat, y0)

    def segs_x(self, z, h, parts, y0=0):
        """a wall along x made of differently-built runs: parts = [(x0, x1, mat or None for a gap), ...]"""
        for x0, x1, mat in parts:
            if mat is not None:
                t = T[mat]
                self.block(x0, z - t // 2, x1, z - t // 2 + t, h, mat, y0)

    def segs_z(self, x, h, parts, y0=0):
        for z0, z1, mat in parts:
            if mat is not None:
                t = T[mat]
                self.block(x - t // 2, z0, x - t // 2 + t, z1, h, mat, y0)

    def room(self, x0, z0, x1, z1, h, mat, n=(), s=(), w=(), e=()):
        """four walls; n/s/w/e are doorway gaps on that side"""
        self.wall_x(z0, x0, x1, h, mat, n)
        self.wall_x(z1, x0, x1, h, mat, s)
        self.wall_z(x0, z0, z1, h, mat, w)
        self.wall_z(x1, z0, z1, h, mat, e)

    def boundary(self, h=40):
        hx, hz = self.half_x, self.half_z
        self.block(-hx - 4, -hz - 4, hx + 4, -hz, h, METAL)
        self.block(-hx - 4, hz, hx + 4, hz + 4, h, METAL)
        self.block(-hx - 4, -hz, -hx, hz, h, METAL)
        self.block(hx, -hz, hx + 4, hz, h, METAL)


# =================================================================================================================
# 0 EMBASSY -- the VIP is a diplomat walking out of a besieged embassy (west) to a helipad (north-east) or an
# underground garage (south-east). Three lanes run east: the AVENUE (north: long, open, the assassins' sniper lane),
# the PLAZA (middle: a metal monument and wooden market stalls that do not last), the CANAL ALLEY (south: tight,
# wooden fences). Two building rows divide them: the HOTEL (brick: breach straight through it) and the BANK (concrete
# with a glass front: a strong point that sees the avenue), the CAFES (brick, glass storefronts on the plaza) and the
# WAREHOUSE (wood: it will not stop a rifle). The embassy compound's only open exit is the east gate -- unless the
# escort blows one of the two brick sections in the north and south walls; the assassins can blow the same sections
# from outside to come in behind. The helipad's back wall is brick: a second way in for whoever breaches it. The garage
# door is wood: shoot it open, or go round to the side door.
# =================================================================================================================
def embassy():
    m = Map("EMBASSY", 360, 220)
    m.boundary()
    # the compound (escorts start): concrete, h 14, two brick breach sections, the east gate
    m.segs_x(-130, 14, [(-360, -262, CONCRETE), (-262, -222, BRICK), (-222, -170, CONCRETE)])
    m.segs_x(130, 14, [(-360, -262, CONCRETE), (-262, -222, BRICK), (-222, -170, CONCRETE)])
    m.wall_z(-170, -132, 132, 14, CONCRETE, gaps=[(-16, 16)])
    # the embassy: concrete, glass either side of its east door, side doors to the courtyard
    m.wall_x(-60, -322, -248, 26, CONCRETE, gaps=[(-294, -282)])
    m.wall_x(60, -322, -248, 26, CONCRETE, gaps=[(-294, -282)])
    m.wall_z(-320, -60, 60, 26, CONCRETE)
    m.segs_z(-250, 26, [(-60, -32, CONCRETE), (-32, -10, GLASS), (-10, 10, None), (10, 32, GLASS), (32, 60, CONCRETE)])
    # the courtyard: planters, the fountain, crates
    m.prop(-215, -72, 8, 8, 5, CONCRETE); m.prop(-215, 72, 8, 8, 5, CONCRETE)
    m.prop(-210, 0, 16, 16, 4, CONCRETE)
    m.prop(-190, -104, 6, 6, 6, WOOD); m.prop(-236, -100, 6, 6, 6, WOOD)
    m.prop(-190, 104, 6, 6, 6, WOOD); m.prop(-236, 100, 6, 6, 6, WOOD)
    # AVENUE (z -220..-130): concrete barriers, wooden stalls
    for x, z in ((-120, -176), (-40, -160), (40, -188), (110, -164)):
        m.prop(x, z, 16, 3, 4, CONCRETE)
    for x, z in ((-80, -198), (0, -172), (80, -200)):
        m.prop(x, z, 10, 10, 7, WOOD)
    # HOTEL (x -150..-30, z -130..-60): brick, a door each side, a party wall inside
    m.room(-150, -130, -30, -60, 24, BRICK, n=[(-100, -88)], s=[(-72, -60)], w=[(-102, -90)])
    m.wall_z(-90, -130, -60, 24, BRICK, gaps=[(-100, -88)])
    # BANK (x 30..150): concrete, the glass front on the avenue, a metal vault inside
    m.segs_x(-130, 24, [(30, 60, CONCRETE), (60, 120, GLASS), (120, 150, CONCRETE)])
    m.wall_x(-60, 30, 150, 24, CONCRETE, gaps=[(84, 96)])
    m.wall_z(30, -130, -60, 24, CONCRETE)
    m.wall_z(150, -130, -60, 24, CONCRETE, gaps=[(-102, -90)])
    m.prop(127, -78, 24, 14, 12, METAL)
    # PLAZA (z -60..60): the monument (metal), stalls (wood), barriers
    m.prop(0, 0, 20, 20, 12, METAL)
    for x, z in ((-110, -30), (-110, 30), (-60, 0), (60, 0), (110, -30), (110, 30)):
        m.prop(x, z, 10, 8, 7, WOOD)
    m.prop(-30, -44, 16, 3, 4, CONCRETE); m.prop(30, 44, 16, 3, 4, CONCRETE)
    # CAFES (x -150..-30, z 60..130): brick, a glass storefront on the plaza with a door in it
    m.segs_x(60, 20, [(-150, -130, BRICK), (-130, -96, GLASS), (-96, -84, None), (-84, -50, GLASS), (-50, -30, BRICK)])
    m.wall_x(130, -150, -30, 20, BRICK, gaps=[(-110, -98)])
    m.wall_z(-150, 60, 130, 20, BRICK)
    m.wall_z(-30, 60, 130, 20, BRICK)
    # WAREHOUSE (x 30..150, z 60..130): wood, crates
    m.room(30, 60, 150, 130, 18, WOOD, n=[(84, 100)], e=[(90, 104)])
    m.prop(60, 96, 8, 8, 8, WOOD); m.prop(120, 90, 8, 8, 8, WOOD)
    # CANAL ALLEY (z 130..220): wooden fences across it
    m.wall_z(-80, 142, 200, 8, WOOD, t=2)
    m.wall_z(40, 150, 220, 8, WOOD, t=2)
    m.wall_z(120, 140, 200, 8, WOOD, t=2)
    # the east plaza: the assassins' checkpoint, containers on the lanes, crates and barriers
    m.prop(228, 0, 4, 56, 5, CONCRETE)
    m.prop(196, -164, 30, 12, 12, METAL); m.prop(196, 164, 30, 12, 12, METAL)
    m.prop(212, -92, 16, 3, 4, CONCRETE); m.prop(212, 92, 16, 3, 4, CONCRETE)
    m.prop(244, -120, 6, 6, 6, WOOD); m.prop(244, 120, 6, 6, 6, WOOD)
    # HELIPAD (NE): concrete walls h 12, the entry on the west, a brick back wall on the south
    m.wall_z(276, -220, -140, 12, CONCRETE, gaps=[(-182, -164)])
    m.segs_x(-140, 12, [(274, 300, CONCRETE), (300, 330, BRICK), (330, 360, CONCRETE)])
    # GARAGE (SE): metal frame h 18, a wooden garage door on the west, a side door on the north
    m.segs_z(276, 18, [(140, 160, METAL), (160, 196, WOOD), (196, 220, METAL)])
    m.wall_x(140, 274, 360, 18, METAL, gaps=[(330, 346)])
    # spawns
    m.spawns[0] = [(-300, 0, -90), (-300, -24, -90), (-300, 24, -90), (-280, -38, -90), (-280, 38, -90),
                   (-268, -12, -90), (-268, 12, -90)]
    m.spawns[1] = [(272, -30, 90), (272, -10, 90), (272, 10, 90), (272, 30, 90), (296, -20, 90), (296, 20, 90)]
    m.extracts = [(322, -182, 16), (322, 182, 16)]
    m.breaches = [(-242, -130, 1, -242, -118), (-242, 130, 1, -242, 118),     # escorts: out of the compound
                  (315, -140, 1, 315, -126),                                  # escorts: into the helipad from the south
                  (-242, -130, 2, -242, -144), (-242, 130, 2, -242, 144)]     # assassins: into the compound
    return m


# =================================================================================================================
# 1 RAILYARD -- the VIP comes out of a brick engine depot (west) and must reach the locomotive (north-east) or the
# road gate (south-east). Rows of metal containers -- some stacked two high -- make four long lanes with cross-alleys
# that never move. In the middle stands the SIGNAL BOX: a hollow brick tower with doors east and west that every route
# wants to pass, and anyone can open its other two walls. A wooden goods shed on the north lane gives cover that will
# not last. The depot has doors only east; its north and south walls are brick. The road gate is behind a wooden
# fence: shoot it down anywhere.
# =================================================================================================================
def railyard():
    m = Map("RAILYARD", 380, 200)
    m.boundary()
    # the engine depot (escorts start): brick, doors east only
    m.wall_x(-60, -362, -280, 22, BRICK)
    m.wall_x(60, -362, -280, 22, BRICK)
    m.wall_z(-280, -60, 60, 22, BRICK, gaps=[(-42, -28), (28, 42)])
    m.prop(-330, 0, 10, 40, 6, METAL)      # an engine pit cover in the middle of the shed
    # container rows (metal, 36 x 10 x 11; a second one on top where the sightline must break)
    rows = {
        -120: [(-200, 0), (-130, 1), (-40, 0), (50, 1), (140, 0), (210, 0)],
        -40: [(-190, 0), (-100, 0), (70, 1), (160, 0)],
        40: [(-170, 0), (-80, 1), (100, 0), (190, 0)],
        120: [(-210, 0), (-120, 0), (-30, 1), (60, 0), (150, 1), (220, 0)],
    }
    for z, row in rows.items():
        for x, stacked in row:
            m.prop(x, z, 36, 10, 11, METAL)
            if stacked:
                m.prop(x, z, 36, 10, 11, METAL, y0=11)
    # containers ACROSS the lanes (10 x 30), staggered between rows: no lane is a straight shot for a sniper -- you
    # cross the yard in short legs, container to container
    for x, z in ((-150, -80), (40, -80), (190, -80), (-60, 80), (120, 80), (-230, 80), (130, -160), (-170, 160),
                 (60, 160), (220, 0), (-130, 0)):
        m.prop(x, z, 10, 30, 11, METAL)
    # the signal box: hollow brick, doors east and west
    m.room(-24, -14, 4, 14, 30, BRICK, w=[(-5, 5)], e=[(-5, 5)])
    # the goods shed (north lane): wood, doors at both ends, crates
    m.room(-60, -196, 60, -150, 18, WOOD, w=[(-180, -166)], e=[(-180, -166)])
    m.prop(-20, -172, 8, 8, 8, WOOD); m.prop(26, -178, 8, 8, 8, WOOD)
    # sleepers and crates for cover in the lanes
    for x, z in ((-100, -80), (-20, 80), (90, -80), (170, 80), (240, -80), (240, 80)):
        m.prop(x, z, 6, 6, 6, WOOD)
    for x, z in ((-220, 0), (100, 0), (180, -170), (-120, 176)):
        m.prop(x, z, 16, 3, 4, CONCRETE)
    # the train (north-east): five metal cars along z -176
    for x in (206, 248, 290, 332):
        m.prop(x, -178, 38, 12, 12, METAL)
    m.prop(366, -178, 26, 12, 16, METAL)   # the locomotive cab
    # the road gate (south-east): a wooden fence with a gate, a brick gatehouse
    m.wall_z(300, 96, 200, 10, WOOD, gaps=[(140, 158)])
    m.room(310, 96, 332, 118, 16, BRICK, w=[(103, 111)])
    # the assassins' barricade (east middle)
    m.prop(244, 0, 4, 60, 6, WOOD)
    m.spawns[0] = [(-320, 0, -90), (-320, -30, -90), (-320, 30, -90), (-300, -44, -90), (-300, 44, -90),
                   (-296, -16, -90), (-296, 16, -90)]
    m.spawns[1] = [(266, -30, 90), (266, -10, 90), (266, 10, 90), (266, 30, 90), (290, -20, 90), (290, 20, 90)]
    m.extracts = [(350, -150, 16), (350, 150, 16)]
    m.breaches = [(-320, -60, 1, -320, -48), (-320, 60, 1, -320, 48),        # escorts: out of the depot
                  (-10, -14, 1, -10, -26),                                    # escorts: the signal box's north wall
                  (-10, 14, 2, -10, 26), (60, -158, 2, 72, -158)]             # assassins: box south, shed east
    return m


# =================================================================================================================
# 2 OLD TOWN -- the VIP is at the inn in the south-west corner of a walled town of brick houses and must reach the
# harbour (north-east) or the east bridge. Every house is brick: the streets are the obvious way, and the obvious way
# is watched -- so the game is cutting through houses, a charge at a time (one each: spend it on the wall that
# matters). The church in the middle is concrete with metal pillars: the one place that holds. The market square is
# wooden stalls. The inn has one door, on the north.
# =================================================================================================================
def old_town():
    m = Map("OLD TOWN", 340, 240)
    m.boundary()
    # blocks between streets (streets 24 wide at x -200, -60, 80, 220 and z -120, 0, 120)
    xs = [(-340, -212), (-188, -72), (-48, 68), (92, 208), (232, 340)]
    zs = [(-240, -132), (-108, -12), (12, 108), (132, 240)]
    special = {(2, 1): "church", (2, 2): "square", (3, 2): "market", (0, 3): "inn", (4, 1): "assassins",
               (4, 0): "harbour", (4, 2): "bridge"}
    for i, (x0, x1) in enumerate(xs):
        for j, (z0, z1) in enumerate(zs):
            kind = special.get((i, j), "house")
            # a block against the town wall keeps that side open: the house fills it short of the wall
            bx0 = x0 + (8 if i == 0 else 0); bx1 = x1 - (8 if i == 4 else 0)
            bz0 = z0 + (8 if j == 0 else 0); bz1 = z1 - (8 if j == 3 else 0)
            cx = (bx0 + bx1) // 2; cz = (bz0 + bz1) // 2
            if kind == "house":
                # two houses per block with a passage between them; every house has two doors: one on its outer
                # street side (or north/south against the town wall) and one on a north or south street
                mid = cx
                d = [(cz - 6, cz + 6)]
                ns_w = [(bx0 + 20, bx0 + 32)]
                ns_e = [(bx1 - 32, bx1 - 20)]
                north = (i + j) % 2 == 0
                m.room(bx0 + 6, bz0 + 6, mid - 6, bz1 - 6, 20, BRICK,
                       n=ns_w if (north or i == 0) and j > 0 else (), s=ns_w if (not north or i == 0) and j < 3 else (),
                       w=d if i > 0 else ())
                m.room(mid + 6, bz0 + 6, bx1 - 6, bz1 - 6, 20, BRICK,
                       n=ns_e if (not north or i == 4) and j > 0 else (), s=ns_e if (north or i == 4) and j < 3 else (),
                       e=d if i < 4 else ())
            elif kind == "church":
                m.room(bx0 + 8, bz0 + 8, bx1 - 8, bz1 - 8, 30, CONCRETE, n=[(cx - 8, cx + 8)], s=[(cx - 8, cx + 8)])
                for px in (cx - 26, cx + 26):
                    for pz in (cz - 18, cz + 18):
                        m.prop(px, pz, 4, 4, 30, METAL)
            elif kind == "square":
                m.prop(cx, cz, 14, 14, 4, CONCRETE)
                m.prop(cx - 34, cz - 26, 16, 3, 4, CONCRETE); m.prop(cx + 34, cz + 26, 16, 3, 4, CONCRETE)
            elif kind == "market":
                for k, (dx, dz) in enumerate(((-36, -24), (0, -24), (36, -24), (-36, 24), (0, 24), (36, 24))):
                    m.prop(cx + dx, cz + dz, 12, 8, 7, WOOD)
            elif kind == "inn":
                m.room(bx0 + 6, bz0 + 6, bx1 - 6, bz1 - 6, 22, BRICK, n=[(cx - 8, cx + 8)])
            elif kind == "assassins":
                m.prop(bx0 + 10, cz, 4, 50, 6, WOOD)        # a barricade facing the town
            elif kind == "harbour":
                m.prop(cx + 20, cz - 30, 40, 10, 8, WOOD)   # a jetty shed wall
                m.prop(cx - 20, cz + 10, 8, 8, 6, WOOD)
            elif kind == "bridge":
                m.wall_x(bz0 + 4, bx0 + 8, bx1, 6, CONCRETE, t=3)   # the parapets
                m.wall_x(bz1 - 4, bx0 + 8, bx1, 6, CONCRETE, t=3)
    # street cover
    for x, z in ((-200, -60), (-60, 60), (80, -60), (220, 60), (-130, 0), (10, 120), (150, -120)):
        m.prop(x, z, 6, 6, 6, WOOD)
    # wooden barricades across the long streets, each leaving a gap at one side (alternating): the street is still a
    # way through, but never a sightline end to end -- the long way round is through the houses
    for k, x in enumerate((-130, 10, 150)):            # across the E-W streets at z -120, 0, 120
        for j, z in enumerate((-120, 0, 120)):
            gap_low = (k + j) % 2 == 0
            z0, z1 = (z - 12 + 9, z + 12) if gap_low else (z - 12, z + 12 - 9)
            m.block(x - 1, z0, x + 1, z1, 8, WOOD)
    for j, z in enumerate((-180, -60, 60, 180)):      # across the N-S streets at x -200, -60, 80, 220
        for k, x in enumerate((-200, -60, 80, 220)):
            if (j + k) % 2:
                continue
            gap_low = (j // 2 + k) % 2 == 0
            x0, x1 = (x - 12 + 9, x + 12) if gap_low else (x - 12, x + 12 - 9)
            m.block(x0, z - 1, x1, z + 1, 8, WOOD)
    m.spawns[0] = [(-276, 190, 180), (-300, 170, 180), (-252, 170, 180), (-300, 210, 180), (-252, 210, 180),
                   (-276, 160, 180), (-276, 220, 180)]
    # the inn faces north: yaw 0 is north, the escorts start facing the door
    m.spawns[0] = [(x, z, 0) for x, z, _ in m.spawns[0]]
    m.spawns[1] = [(270, -70, 90), (270, -50, 90), (270, -30, 90), (296, -70, 90), (296, -50, 90), (296, -30, 90)]
    m.extracts = [(300, -196, 16), (306, 60, 16)]
    m.breaches = [(-218, 186, 1, -230, 186),                                 # escorts: the inn's east wall
                  (-145, 102, 1, -145, 116),                                 # escorts: into a house on the way north
                  (60, -60, 2, 74, -60),                                     # assassins: the church's east wall
                  (-78, 40, 2, -64, 40)]                                     # assassins: a house on the square
    return m


# OLD TOWN is authored but out of the rotation (founder 2026-12-20, "just roll with the 2 maps that work"): bots on it
# won 13% of escort rounds -- the escort cannot get ahead of the VIP through the houses. Fix that, then add old_town()
# back here.
MAPS = [embassy(), railyard()]


# ---------------------------------------------------------------------------------------------------------------
def pick(vals):
    return "(vip-pick f " + " ".join(str(int(v)) for v in vals) + ")"


def chain(var, items, default="0"):
    """(if (= var 0) a (if (= var 1) b ... default)), written as a balanced tree of (< var k) tests so the depth stays
    small for long tables"""
    def rec(lo, hi):
        if hi - lo == 1:
            return items[lo]
        if hi - lo <= 4:
            s = default
            for k in range(hi - 1, lo - 1, -1):
                s = f"(if (= {var} {k}) {items[k]} {s})"
            return s
        mid = (lo + hi) // 2
        return f"(if (< {var} {mid}) {rec(lo, mid)} {rec(mid, hi)})"
    if not items:
        return default
    return rec(0, len(items))


STAND_OFF = 6   # a bot plants from this far off the wall's centre line (inside the 6.5 reach, clear of the jamb)


def check_and_place_breaches(mp):
    """every breach point must sit on a breakable wall (not a doorway, not metal); its stand point is put STAND_OFF
    units from the wall on the side the author pointed it"""
    out = []
    for (wx, wz, role, sx, sz) in mp.breaches:
        hit = None
        for (cx, cz, y0, w, d, h, mat) in mp.boxes:
            if abs(wx - cx) <= w / 2 + 0.5 and abs(wz - cz) <= d / 2 + 0.5 and y0 <= 5 <= y0 + h:
                hit = mat if hit is None or mat == METAL else hit
        if hit is None or hit == METAL:
            raise SystemExit(f"{mp.name}: breach at ({wx},{wz}) is not on a breakable wall (found {hit})")
        dx, dz = sx - wx, sz - wz
        n = (dx * dx + dz * dz) ** 0.5 or 1.0
        out.append((wx, wz, role, int(round(wx + dx / n * STAND_OFF)), int(round(wz + dz / n * STAND_OFF))))
    mp.breaches = out


def emit(path):
    for mp in MAPS:
        check_and_place_breaches(mp)
    out = []
    w = out.append
    w(";; stdlib/shankpit/vip_maps.prn -- PROTECT THE VIP's maps. GENERATED by tools/vip_maps_gen.py: edit the maps there")
    w(";; (and read its header for the material language every map speaks), then rerun it. Never hand-edit this file.")
    w(";;")
    w(";; Read by SHANKPIT packages/simulation/vip_maps.h, which builds each map into a level (the same boxes, materials and")
    w(";; collision every SHANKPIT level uses, so brick_world.h makes the brick, concrete, wood and glass destructible).")
    w(";; Box fields (vip-map-box m i f): 0 centre x, 1 centre z, 2 base y, 3 width (x), 4 depth (z), 5 height, 6 material")
    w(";; (0 metal 1 concrete 2 brick 3 wood 4 glass). Spawns (vip-map-spawn m side i f), side 0 escorts (entry 0 is the")
    w(";; VIP's) 1 assassins: 0 x 1 z 2 yaw. Extractions (vip-map-extract m k f): 0 x 1 z 2 radius. Breach points")
    w(";; (vip-map-breach m k f): 0 wall x 1 wall z 2 role (1 escort, 2 assassin) 3 stand x 4 stand z -- where a bot plants.")
    names = " ".join(f"{i} {mp.name}" for i, mp in enumerate(MAPS))
    w(f";; Maps: {names}.")
    w("(module shankpit/vip-maps)")
    w("(export vip-map-count vip-map-half-x vip-map-half-z vip-map-box-count vip-map-box vip-map-spawn-count vip-map-spawn")
    w("        vip-map-extract-count vip-map-extract vip-map-breach-count vip-map-breach)")
    w("")
    w("(defn vip-pick [(f : I32) (a : I32) (b : I32) (c : I32) (d : I32) (e : I32) (g : I32) (h : I32)] : I32")
    w("  (if (= f 0) a (if (= f 1) b (if (= f 2) c (if (= f 3) d (if (= f 4) e (if (= f 5) g h)))))))")
    w("")
    w(f"(defn vip-map-count [] : I32 {len(MAPS)})")
    w("(defn vip-map-half-x [(m : I32)] : I32 " + chain("m", [str(mp.half_x) for mp in MAPS]) + ")")
    w("(defn vip-map-half-z [(m : I32)] : I32 " + chain("m", [str(mp.half_z) for mp in MAPS]) + ")")
    w("(defn vip-map-box-count [(m : I32)] : I32 " + chain("m", [str(len(mp.boxes)) for mp in MAPS]) + ")")
    w("")
    disp = []
    for mi, mp in enumerate(MAPS):
        chunks = [mp.boxes[k:k + 24] for k in range(0, len(mp.boxes), 24)]
        names_c = []
        for ci, ch in enumerate(chunks):
            fn = f"vip-map-{mi}-boxes-{ci}"
            names_c.append(fn)
            w(f";; {mp.name}, boxes {ci * 24}..{ci * 24 + len(ch) - 1}")
            w(f"(defn {fn} [(i : I32) (f : I32)] : I32")
            w("  " + chain("i", [pick(b) for b in ch]) + ")")
        w(f"(defn vip-map-{mi}-box [(i : I32) (f : I32)] : I32")
        w("  " + chain("c", [f"({n} (- i {k * 24}) f)" for k, n in enumerate(names_c)]).replace("(= c ", "(= (/ i 24) ").replace("(< c ", "(< (/ i 24) ") + ")")
        w("")
        disp.append(f"(vip-map-{mi}-box i f)")
    w("(defn vip-map-box [(m : I32) (i : I32) (f : I32)] : I32 " + chain("m", disp) + ")")
    w("")
    # spawns
    w("(defn vip-map-spawn-count [(side : I32)] : I32 (if (= side 0) 7 6))")
    sp = []
    for mi, mp in enumerate(MAPS):
        sides = []
        for side in (0, 1):
            rows = [chain("f", [str(v) for v in s]) for s in mp.spawns[side]]
            sides.append(chain("i", rows))
        sp.append(f"(if (= side 0) {sides[0]} {sides[1]})")
    w("(defn vip-map-spawn [(m : I32) (side : I32) (i : I32) (f : I32)] : I32")
    w("  " + chain("m", sp) + ")")
    w("")
    w("(defn vip-map-extract-count [(m : I32)] : I32 " + chain("m", [str(len(mp.extracts)) for mp in MAPS]) + ")")
    ex = [chain("k", [chain("f", [str(v) for v in e]) for e in mp.extracts]) for mp in MAPS]
    w("(defn vip-map-extract [(m : I32) (k : I32) (f : I32)] : I32")
    w("  " + chain("m", ex) + ")")
    w("")
    w("(defn vip-map-breach-count [(m : I32)] : I32 " + chain("m", [str(len(mp.breaches)) for mp in MAPS]) + ")")
    br = [chain("k", [chain("f", [str(v) for v in b]) for b in mp.breaches]) for mp in MAPS]
    w("(defn vip-map-breach [(m : I32) (k : I32) (f : I32)] : I32")
    w("  " + chain("m", br) + ")")
    with open(path, "w") as fh:
        fh.write("\n".join(out) + "\n")
    for mp in MAPS:
        mats = [0] * 5
        for b in mp.boxes:
            mats[b[6]] += 1
        print(f"{mp.name}: {len(mp.boxes)} boxes (metal {mats[0]}, concrete {mats[1]}, brick {mats[2]}, wood {mats[3]},"
              f" glass {mats[4]}), {len(mp.extracts)} extractions, {len(mp.breaches)} breach points")


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    emit(sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "stdlib", "shankpit", "vip_maps.prn"))

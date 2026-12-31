#!/usr/bin/env python3
"""campus_plans.py -- drafts the floor plans of Newell University (BIG_O) and writes them as PARENA strings.

    python3 tools/campus_plans.py            writes stdlib/shankpit/bigo_campus_plans.prn
    python3 tools/campus_plans.py show 0 3   prints house 0, storey 3

A plan is letters, a cell of 4 x 4 units (2 x 2 m) each; walls run through the middles of their cells. What every letter is: bigo_campus_plans.prn's
own header. The .prn is what the game is made from and may be edited by hand; this is only quicker for a whole floor."""
import sys, os

HOUSES = {}      # number -> dict(name, i, j, w, d, lo, hi, front)
PLANS = {}       # (house, storey) -> rows

class F:
    def __init__(s, w, d, fill='.'):
        s.w, s.d = w, d; s.g = [[fill] * w for _ in range(d)]
    def put(s, x, y, c):
        assert 0 <= x < s.w and 0 <= y < s.d, (x, y, c); s.g[y][x] = c
    def text(s, x, y, t):
        for k, c in enumerate(t):
            if c != '.': s.put(x + k, y, c)              # . leaves what is there
    def fill(s, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1): s.put(x, y, c)
    def hwall(s, x0, x1, y, c='#'):
        for x in range(x0, x1 + 1): s.put(x, y, c)
    def vwall(s, x, y0, y1, c='#'):
        for y in range(y0, y1 + 1): s.put(x, y, c)
    def room(s, x0, y0, x1, y1, c='#', fill=None):
        if fill: s.fill(x0 + 1, y0 + 1, x1 - 1, y1 - 1, fill)
        s.hwall(x0, x1, y0, c); s.hwall(x0, x1, y1, c); s.vwall(x0, y0, y1, c); s.vwall(x1, y0, y1, c)
    def door(s, x, y, n=2, down=False):
        for k in range(n): s.put(x + (0 if down else k), y + (k if down else 0), 'D')
    def grid(s, x0, y0, x1, y1, dx, dy, c):
        for y in range(y0, y1 + 1, dy):
            for x in range(x0, x1 + 1, dx): s.put(x, y, c)
    def stamp(s, x, y, rows):
        for k, r in enumerate(rows): s.text(x, y + k, r)
    def outer(s, glass=2, pier=1, corner=1):
        """the walls round it: piers with windows between them. (A way in that is there already stays)"""
        doors = [(x, y) for y in range(s.d) for x in range(s.w) if (x in (0, s.w - 1) or y in (0, s.d - 1)) and s.g[y][x] == 'D']
        s.room(0, 0, s.w - 1, s.d - 1)
        for y in (0, s.d - 1):
            for x in range(corner, s.w - corner):
                if (x - corner) % (glass + pier) < glass: s.put(x, y, '=')
        for x in (0, s.w - 1):
            for y in range(corner, s.d - corner):
                if (y - corner) % (glass + pier) < glass: s.put(x, y, '=')
        for x, y in doors: s.put(x, y, 'D')
    def lamps(s, dx, dy, x0=2, y0=2):
        """a lamp over every so many cells, wherever there is plain floor under it"""
        for y in range(y0, s.d - 1, dy):
            for x in range(x0, s.w - 1, dx):
                for ox, oy in ((0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)):
                    if 0 < x + ox < s.w - 1 and 0 < y + oy < s.d - 1 and s.g[y + oy][x + ox] in '.,:;`': s.g[y + oy][x + ox] = '*'; break
    def pictures(s, x0, y0, x1, y1, every=3, side='nsew'):
        """a picture on every so-manieth stretch of plain wall round a room, looking in. It hangs on the wall; the letter is the floor before it"""
        def ok(x, y, wx, wy): return s.g[y][x] in '.,:;`*' and s.g[wy][wx] == '#'
        if 'n' in side:
            for x in range(x0 + 2, x1 - 1, every):
                if ok(x, y0 + 1, x, y0): s.put(x, y0 + 1, 'P')
        if 's' in side:
            for x in range(x0 + 2, x1 - 1, every):
                if ok(x, y1 - 1, x, y1): s.put(x, y1 - 1, 'P')
        if 'w' in side:
            for y in range(y0 + 2, y1 - 1, every):
                if ok(x0 + 1, y, x0, y): s.put(x0 + 1, y, 'P')
        if 'e' in side:
            for y in range(y0 + 2, y1 - 1, every):
                if ok(x1 - 1, y, x1, y): s.put(x1 - 1, y, 'P')
    def rows(s): return [''.join(r) for r in s.g]

def house(n, name, i, j, w, d, lo, hi, front): HOUSES[n] = dict(name=name, i=i, j=j, w=w, d=d, lo=lo, hi=hi, front=front)
def plan(n, s, f): PLANS[(n, s)] = f.rows()

# ---- 0 THE HELIX: 40 x 32, four floors that are on no plan of the building, the vault, and nine storeys. The court is x 14..25, y 10..19; the lifts stand either side of it --------------------------------------
house(0, 'THE HELIX', 58, 10, 40, 32, -5, 9, 2)
LIFTS = []       # (house, i, j, gate, bank): the middle of each shaft in cells of its house; which side its gate is on; which bank it is of
def bank(f, x, y, n, gate):
    """n lifts in a row down the page, 4 cells deep and 2n + 2 long, their gates to the right (1) or to the left (-1)"""
    f.room(x, y, x + 3, y + 2 * n + 1, '%', 'L'); f.vwall(x + 3 if gate > 0 else x, y + 1, y + 2 * n, 'X')
def bank_of(h, x, y, n, gate):
    b = 1 + max([l[4] for l in LIFTS], default=-1)
    for k in range(n): LIFTS.append((h, x + 2, y + 2 + 2 * k, gate, b))
bank_of(0, 8, 10, 4, 1); bank_of(0, 28, 10, 4, -1)                           # two rows of four, face to face over the court
# ---- the aquariums. Each: house, its corner and size in cells, from which height to which (units, from the ground), round or not, the rows of a way through it (0 0: none), who lives in it
TANKS = ((0, 16, 11, 8, 8, -14, 115, 1, 0, 0, 0),                            # up all of the Helix' court, round the thread: from the vault to the glass
         (3, 3, 14, 11, 13, 0, 26, 0, 19, 22, 1),                            # the sea of the hall of life, two storeys of it, and a glass tunnel through
         (0, 14, 29, 12, 2, 70, 83, 0, 0, 0, 2),                             # jellyfish, behind the dance floor of the lounge
         (6, 17, 20, 3, 7, 0, 13, 0, 0, 0, 3))                               # a reef, in the food court
PAIRS = ((1, 6, 32, 1), (2, 26, 15, -1), (3, 13, 27, 1), (4, 1, 11, 1), (5, 1, 14, 1), (6, 10, 9, 1))      # and two in every other house with a stair
def helix(court=True, fill='.', glass=2, lifts=True):
    f = F(40, 32, fill); f.outer(glass)
    if court: f.fill(14, 10, 25, 19, 'o')
    if lifts:
        for x, gate in ((8, 1), (28, -1)): bank(f, x, 10, 4, gate)
    return f
def stairs(f, s):
    """odd storeys go up on the west side, even ones on the east; the one below has left a hole on the other"""
    if s >= 1:
        x = 2 if s % 2 else 36
        if s < 8: f.fill(x, 10, x + 1, 17, 'v'); f.vwall(x + 2 if s % 2 else x - 1, 10, 17)
        y = 36 if s % 2 else 2
        if s >= 2: f.fill(y, 10, y + 1, 17, 'o'); f.vwall(y - 1 if s % 2 else y + 2, 10, 17)
    return f

f = helix(False, '.', 2, False)                                              # the lobby
f.fill(16, 11, 23, 18, 'o')                                                   # the tank goes on down
for x, gate in ((8, 1), (28, -1)): bank(f, x, 10, 4, gate)
f.fill(18, 21, 21, 28, '^')
f.door(17, 31, 6); f.door(1 - 1, 24, 2, True); f.door(39, 24, 2, True)
for x in (14, 25):
    for y in (9, 20): f.put(x, y, 'H')
for x in (5, 13, 26, 34):
    for y in (22, 28): f.put(x, y, 'H')
f.put(15, 29, 'R'); f.put(24, 29, 'R')
f.room(1 - 1, 0, 12, 8); f.door(12, 4, 2, True)                              # the bar
f.stamp(1, 1, ['BBBBBbbbb.', 'BBJ....1..', 'BBBBBkkkk.', '....uuuuu.', '..........', 'ct.sts.ctc'])      # its west end is a robot's: J, and a bar round it (bigo_barista_rules.prn)
f.room(27, 0, 39, 8); f.door(27, 4, 2, True)                                 # the cloakroom of the vault: a stair down, and who minds it
f.fill(36, 1, 38, 8, 'o'); f.vwall(35, 0, 8); f.stamp(28, 1, ['CCCC', '....', 'd.d.', 'c.c.'])
f.stamp(14, 2, ['kkkkkkkkkkkk', '..c..c..c...'][::-1])                       # reception
f.stamp(2, 23, ['sss', '.t.', 'sss']); f.stamp(35, 24, ['sss', '.t.', 'sss']); f.stamp(8, 23, ['s.s', 'sts']); f.stamp(29, 23, ['s.s', 'sts'])
for x, y in ((1, 29), (38, 29), (13, 1), (26, 1), (1, 10), (38, 12), (13, 30), (26, 30)): f.put(x, y, 'p')
f.put(6, 18, 'a'); f.put(33, 18, 'a'); f.put(4, 12, 'x'); f.put(35, 15, 'x')
f.lamps(5, 5); f.put(4, 2, '*'); f.pictures(12, 0, 27, 9, 4, 'n')
plan(0, 0, f)

f = F(40, 32, '.'); f.room(0, 0, 39, 31)                                      # the vault
f.fill(16, 11, 23, 18, 'Q')                                                   # where the thread comes up from, and the foot of the tank round it
for x, y, n in ((12, 9, 16), (12, 20, 16)): f.hwall(x, x + n - 1, y, '~')    # walls you go under
f.vwall(12, 9, 20, '~'); f.vwall(27, 9, 20, '~')
for x, y in ((12, 9), (27, 9), (12, 20), (27, 20)): f.put(x, y, 'H')
f.fill(36, 2, 38, 8, 'v'); f.vwall(35, 0, 8); f.put(35, 1, 'D')
for x, y in ((3, 13), (3, 16)): f.put(x, y, 'V')
f.stamp(16, 2, ['g1g.g2g']); f.stamp(16, 4, ['ggg.ggg'])                       # one lamp warm, one cold, and what grows between them
f.stamp(30, 12, ['Y.Y.Y', '.....', 'Y.a.Y', '.....', 'Y.Y.Y'])                 # gold
f.stamp(15, 24, ['V..V..V..V', '..........', 'q.q.q.q.q.']); f.stamp(3, 22, ['CCCCC', '.....', 'CCCCC', '.....', 'CCCCC']); f.stamp(31, 24, ['x.x.x', '.....', 'x.x.x'])
f.room(1 - 1, 0, 8, 7); f.door(8, 3, 2, True); f.stamp(2, 2, ['x.x.x', '.....', '..a..'])
f.lamps(6, 5, 3, 3)
f.fill(2, 27, 13, 30, '#'); f.fill(3, 28, 9, 30, 'o'); f.fill(10, 28, 12, 30, '.'); f.door(11, 27)      # and behind a door that is always shut, a stair down
plan(0, -1, f)
# ---- under the vault: THE LAB. Founder 2026-12-30: "make a whole lab facility underground", "there should be multiple underground floors". Four floors; the
# stair down is always at the other end from the one you came by, so each has to be crossed. Doors that ask for a pass, cameras, who walks where: lab_rules.prn
def under(fill='`'):
    f = F(40, 32, fill); f.room(0, 0, 39, 31); return f
def foot_sw(f): f.fill(3, 28, 9, 30, '>'); f.hwall(3, 10, 27); f.vwall(10, 27, 30)                    # you come down here, in the south west ...
def foot_ne(f): f.fill(30, 1, 36, 3, '<'); f.hwall(29, 36, 4); f.vwall(29, 1, 4)                      # ... or in the north east
def head_sw(f): f.fill(2, 27, 13, 30, '#'); f.fill(3, 28, 9, 30, 'o'); f.fill(10, 28, 12, 30, '`'); f.door(11, 27)      # and go on down there
def head_ne(f): f.fill(25, 1, 38, 4, '#'); f.fill(30, 1, 36, 3, 'o'); f.fill(26, 1, 29, 3, '`'); f.door(27, 4)
def desk(f, x, y): f.put(x, y, 'd'); f.put(x + 1, y, 'd'); f.put(x, y + 1, 'c')
# B2, security: a hall where they look at you, lockers, the glass office they look out of, a store with shelves to keep behind
f = under(); foot_sw(f); head_ne(f)
f.hwall(1, 13, 19); f.door(5, 19); f.hwall(4, 9, 22, 'k'); f.put(3, 24, 'H'); f.put(8, 24, 'H'); f.hwall(6, 9, 25, 'e')
f.room(13, 19, 25, 31); f.door(13, 23, 2, True); f.door(25, 28, 2, True); f.door(18, 19)
for y in (22, 28): f.hwall(16, 22, y, 'b')
f.hwall(16, 22, 25, 'e')
f.room(13, 7, 25, 16, '%'); f.door(18, 16); f.door(20, 7)
for x in (15, 21): desk(f, x, 9); desk(f, x, 12)
f.hwall(17, 20, 14, 'C')
for y in (3, 9, 12, 15): f.hwall(3, 9, y, 'C')
f.hwall(13, 21, 3, 'e')
for x, y0, y1 in ((28, 7, 11), (31, 6, 9), (34, 8, 13), (28, 14, 17), (31, 12, 16), (35, 16, 19)): f.vwall(x, y0, y1, 'b')
f.room(28, 21, 39, 31); f.door(31, 21); desk(f, 30, 24); desk(f, 34, 24); f.hwall(30, 36, 29, 'b'); f.put(37, 24, 'p')
f.lamps(6, 5, 2, 2); plan(0, -2, f)
# B3, the wet laboratories: rooms of glass with a corridor round each, and the office of whoever runs them
f = under(); foot_ne(f); head_sw(f)
for x, y in ((3, 4), (15, 4), (3, 14), (15, 14)): f.room(x, y, x + 9, y + 8, '%')
f.door(6, 12); f.door(12, 8, 2, True); f.door(18, 12); f.door(20, 4); f.door(6, 14); f.door(12, 18, 2, True); f.door(18, 22); f.door(20, 14)
f.hwall(5, 9, 6, 'q'); f.hwall(5, 9, 9, 'q'); f.put(10, 10, 'M')
f.hwall(17, 21, 7, 'q'); f.hwall(17, 19, 10, 'q'); f.put(22, 9, 'M'); f.put(22, 10, 'M')
f.hwall(5, 9, 16, 'q'); f.hwall(5, 9, 19, 'q'); f.put(10, 21, 'M')
f.put(17, 16, 'V'); f.put(19, 16, 'V'); f.put(22, 17, 'V'); f.hwall(17, 21, 19, 'q')
f.room(27, 7, 36, 14); f.door(30, 14); f.door(27, 10, 2, True); f.vwall(29, 9, 12, 'C'); f.vwall(32, 9, 12, 'C'); f.vwall(34, 9, 12, 'C')
f.room(27, 20, 39, 31); f.door(27, 23, 2, True); f.door(32, 20); f.hwall(29, 30, 22, 'b'); f.hwall(35, 37, 22, 'b'); desk(f, 33, 26); f.put(37, 29, 'p'); f.hwall(29, 31, 29, 's'); f.put(30, 28, 't')
f.hwall(16, 23, 25, 'e'); f.vwall(38, 8, 12, 'b'); f.hwall(30, 35, 17, 'C'); f.hwall(16, 23, 28, 'C')
f.lamps(6, 5, 2, 2); plan(0, -3, f)
# B4, the vats: a hall full of them, with the room they are run from in the middle
f = under(','); foot_sw(f); head_ne(f)
f.grid(4, 4, 10, 24, 3, 4, 'V'); f.grid(29, 8, 36, 28, 3, 4, 'V'); f.grid(14, 3, 22, 3, 4, 4, 'V'); f.grid(14, 25, 24, 29, 5, 4, 'V')
f.room(14, 9, 25, 20, '%'); f.door(14, 14, 2, True); f.door(25, 14, 2, True); f.hwall(17, 22, 11, 'C'); f.hwall(17, 22, 18, 'C'); desk(f, 17, 14); desk(f, 21, 14)
f.hwall(16, 21, 6, 'M'); f.hwall(16, 21, 23, 'M')
f.lamps(7, 6, 2, 2); plan(0, -4, f)
# B5, the quiet room: a ring in a ring, open at opposite ends, and what they keep in the middle
f = under('.'); foot_ne(f)
f.room(6, 7, 33, 27); f.door(6, 16, 2, True); f.room(13, 12, 26, 22); f.door(26, 16, 2, True); f.fill(14, 13, 25, 21, ';')
f.hwall(10, 14, 3, 'C'); f.hwall(18, 24, 3, 'C'); f.vwall(3, 8, 12, 'b'); f.vwall(3, 21, 25, 'b'); f.vwall(36, 8, 12, 'C'); f.vwall(36, 18, 23, 'C'); f.hwall(9, 13, 29, 'C'); f.hwall(18, 24, 29, 'C')
f.hwall(10, 14, 9, 'q'); f.hwall(20, 25, 9, 'q'); f.hwall(10, 14, 25, 'q'); f.hwall(20, 25, 25, 'q'); f.vwall(30, 10, 12, 'b'); f.vwall(30, 22, 24, 'b'); f.vwall(9, 12, 13, 'M'); f.vwall(9, 20, 21, 'M')
f.put(16, 14, 'V'); f.put(16, 20, 'V'); f.put(23, 14, 'V'); f.put(23, 20, 'V'); f.put(19, 17, 't')
f.lamps(7, 6, 2, 2); plan(0, -5, f)

f = stairs(helix(), 1)                                                        # the gallery over the lobby
f.fill(18, 21, 21, 28, 'o')
f.room(0, 0, 13, 8); f.door(6, 8); f.room(26, 0, 39, 8); f.door(32, 8)
f.stamp(4, 3, ['a..x..a']); f.stamp(30, 3, ['x..a..x'])
f.stamp(5, 25, ['a...a']); f.stamp(30, 25, ['a...a']); f.stamp(6, 22, ['ee']); f.stamp(32, 22, ['ee']); f.stamp(17, 4, ['a....a']); f.stamp(18, 7, ['eeee'])
f.vwall(12, 21, 30); f.door(12, 25, 2, True); f.vwall(27, 21, 30); f.door(27, 25, 2, True)
f.pictures(0, 0, 13, 8, 3); f.pictures(26, 0, 39, 8, 3); f.pictures(0, 20, 12, 31, 3, 'e'); f.pictures(27, 20, 39, 31, 3, 'w')
f.lamps(4, 5, 3, 3); plan(0, 1, f)

f = stairs(helix(), 2)                                                        # laboratories
for x0, x1, dx in ((0, 13, 6), (13, 26, 19), (26, 39, 32)): f.room(x0, 0, x1, 8, '#', '`'); f.door(dx, 8)
for x0, x1, dx in ((0, 13, 6), (13, 26, 19), (26, 39, 32)): f.room(x0, 22, x1, 31, '%', '`'); f.door(dx, 22)
f.outer(2)
f.stamp(2, 2, ['qqqq.qqqq', '.........', '..c...c..', 'qqqq.qqqq']); f.stamp(15, 2, ['V..V..V..V', '..........', '..........', 'qqq....qqq']); f.stamp(28, 2, ['qqqq.qqqq', '.........', '..c...c..', 'qqqq.qqqq'])
f.stamp(2, 25, ['qqqq.qqqq', '..c...c..', '.........', 'qqqq.qqqq']); f.stamp(15, 25, ['MM.qqqq.MM', '....c.....', '..........', 'MM.qqqq.MM']); f.stamp(28, 25, ['V..V..V.V', '.........', '.........', 'qqqq.qqqq'])
for x, y in ((6, 12), (33, 12), (13, 20), (26, 20)): f.put(x, y, 'p')
f.lamps(5, 4, 3, 3); plan(0, 2, f)

f = stairs(helix(), 3)                                                        # where they are taught
f.room(0, 21, 26, 31); f.door(24, 21); f.outer(2)                             # the big hall: seats, all of them looking at one wall
for x in range(9, 23, 2):
    f.vwall(x, 23, 25, 'A'); f.vwall(x, 27, 29, 'A')
f.vwall(2, 23, 29, 'S'); f.vwall(3, 23, 29, 'S'); f.put(3, 26, 'd'); f.put(1, 26, 'w'); f.put(1, 23, 'w'); f.put(1, 29, 'w')
for x0 in (0, 13, 26):
    f.room(x0, 0, x0 + 13, 8); f.door(x0 + 5, 8)
    f.put(x0 + 4, 1, 'w'); f.put(x0 + 8, 1, 'w'); f.stamp(x0 + 2, 3, ['c.c.cc.c.c', '..........', 'c.c.cc.c.c'])
f.outer(2)
for x0 in (0, 13, 26): f.vwall(x0 if x0 else 0, 1, 7, '#')
f.room(26, 21, 39, 31, '%'); f.door(31, 21); f.outer(2); f.stamp(28, 23, ['TTTT..TTTT', 'cccc..cccc', '..........', 'TTTT..TTTT', 'cccc..cccc'])
f.lamps(5, 4, 3, 3); plan(0, 3, f)

f = stairs(helix(fill=','), 4)                                                # offices
for k, x0 in enumerate((0, 8, 16, 24, 32)):
    x1 = x0 + 8 if k < 4 else 39
    f.room(x0, 0, x1, 7); f.door(x0 + 3, 7); f.stamp(x0 + 2, 2, ['bbbb'[:4], '..c.', '.dd.', '....'] if k % 2 else ['.c..', '.dd.', '....', 'p..b'])
for k, x0 in enumerate((0, 8, 24, 32)):
    x1 = x0 + 8 if x0 != 32 else 39
    f.room(x0, 24, x1, 31, '%'); f.door(x0 + 3, 24); f.stamp(x0 + 2, 26, ['.dd.', '..c.', '....', 'b..p'])
f.room(16, 22, 24, 31, '%'); f.door(19, 22); f.stamp(18, 25, ['.ccc.', '.TTT.', '.TTT.', '.ccc.'])
f.outer(2)
f.stamp(4, 19, ['sts']); f.stamp(33, 19, ['sts']); f.put(14, 21, 'f'); f.put(26, 21, 'f'); f.put(6, 11, 'p'); f.put(33, 11, 'p')
f.lamps(5, 4, 3, 4); plan(0, 4, f)

f = stairs(helix(fill=','), 5)                                                # the gaming lounge
f.fill(13, 22, 26, 29, ';')
for y in (2, 5): f.hwall(2, 11, y, 'm')
for y in (2, 5): f.hwall(28, 37, y, 'm')
f.stamp(14, 1, ['bbbbbbbbbbbb', '.....1......', 'kkkkkkkkkkkk', 'uuuuuuuuuuuu'])
f.stamp(5, 11, ['h']); f.stamp(33, 11, ['h']); f.stamp(4, 22, ['nn.nn', '.....', '.....', 'h..h.', '.....', '.....', 'sssss']); f.stamp(30, 22, ['.nn.nn', '......', '......', '.h..h.', '......', '......', '.sssss'])
f.put(1, 19, 'm'); f.put(38, 19, 'm'); f.lamps(5, 4, 3, 4); f.fill(14, 29, 25, 30, 'Q'); plan(0, 5, f)

f = stairs(helix(fill='`'), 6)                                                # the ring: something goes round and round in it
for x in range(2, 12, 3): f.vwall(x, 2, 6, 'C')
for x in range(28, 38, 3): f.vwall(x, 2, 6, 'C')
f.stamp(15, 2, ['MMM.MM.MMM', '..........', '..ddd.ddd.', '..ccc.ccc.'])
f.stamp(4, 23, ['MM..MM..MM', '..........', '..........', 'q.q.q.q.q.']); f.stamp(26, 23, ['MM..MM..MM', '..........', '..........', '.q.q.q.q.q']); f.stamp(16, 25, ['ddd.ddd', 'ccc.ccc'])
f.lamps(5, 4, 4, 4); plan(0, 6, f)

f = stairs(helix(fill=':'), 7)                                                # dinner, with the city under you
f.stamp(1, 1, ['KKKKKKKKK', '...3...3..', 'kkkkkkkkk.']); f.vwall(12, 0, 4); f.stamp(28, 2, ['bbbbbbbbbb', '....2.....', 'kkkkkkkkkk', 'uuuuuuuuuu'])
f.put(19, 4, 'y'); f.stamp(16, 2, ['SSSSSSSS'])
for y in (22, 25, 28):
    for x in range(3, 37, 5): f.stamp(x, y, ['ctc'])
f.put(1, 20, 'p'); f.put(38, 20, 'p'); f.put(13, 21, 'p'); f.put(26, 21, 'p'); f.put(5, 12, 'a'); f.put(34, 12, 'a')
f.lamps(5, 3, 4, 3); plan(0, 7, f)

f = stairs(helix(glass=5), 8)                                                 # the Glass Room: everything in it is
for x in (6, 12, 27, 33): f.vwall(x, 2, 6, '%'); f.vwall(x, 23, 28, '%')
for y in (8, 21): f.hwall(14, 25, y, '%'); f.door(19, y)
for y in (4, 26):
    for x in (3, 9, 17, 22, 30, 36): f.put(x, y, 'x')
for x in (9, 30): f.stamp(x, 24 if x == 9 else 24, ['x']); f.put(x, 28, 'x')
f.stamp(18, 24, ['R']); f.stamp(21, 24, ['R']); f.stamp(18, 28, ['cTTc']); f.lamps(5, 5, 4, 3)
for x, y in ((14, 2), (19, 2), (24, 2), (17, 6), (21, 6), (15, 29), (23, 29), (33, 19), (36, 19), (33, 9)): f.stamp(x, y, ['jj'])      # sheets of coloured glass
for x, y in ((15, 4), (24, 4), (15, 24), (24, 24), (33, 11), (36, 13), (33, 15), (6, 10), (6, 16), (37, 2), (2, 26)): f.stamp(x, y, ['j', 'j'])
plan(0, 8, f)

# ---- 1 THE LIBRARY: 34 x 40, three storeys round a reading room. Its door looks east -------------------------------------------------------------------------
house(1, 'THE LIBRARY', 10, 58, 34, 40, 0, 3, 1)
f = F(34, 40, ':'); f.outer(2)
f.door(33, 18, 4, True)
f.fill(26, 16, 32, 23, '.'); f.vwall(26, 1, 38); f.door(26, 18, 4, True)
f.stamp(27, 13, ['kkkkk']); f.stamp(28, 11, ['.4.c.']); f.stamp(28, 25, ['ss', 't.', 'ss']); f.put(32, 15, 'p'); f.put(32, 24, 'p')
f.hwall(26, 33, 9); f.door(29, 9); f.stamp(27, 1, ['bbbbb', '..1..', 'kkkkk', '.....', 'c.t.c', '.....', 'c.t.c'])       # coffee before you read
f.hwall(26, 33, 30); f.door(29, 30); f.stamp(28, 32, ['m.m', '...', 'd.d', 'c.c', '...', 'bbb'])
for y in range(3, 37, 4):                                                    # the stacks down the west side
    f.hwall(2, 7, y, 'b')
f.vwall(9, 1, 38, '.')
for y in (4, 8, 12, 16, 22, 26, 30, 34):
    f.stamp(12, y, ['ccccc', 'TTTTT', 'ccccc']) if y % 8 else f.stamp(19, y - 4, ['ccccc', 'TTTTT', 'ccccc'])
    f.stamp(12, y, ['ccccc', 'TTTTT', 'ccccc'])
f.fill(12, 18, 24, 21, '.'); f.put(17, 19, 'Z'); f.fill(24, 26 + 1, 25, 34, '^'); f.fill(23, 26, 23, 35, ':')
for x in (11, 24):
    for y in (2, 11, 20, 37): f.put(x, y, 'H')
f.lamps(5, 4, 4, 5); plan(1, 0, f)
for s in (1, 2):
    f = F(34, 40, ':'); f.outer(2); f.fill(11, 7, 21, 32, 'o')
    if s == 1: f.fill(24, 27, 25, 34, 'o'); f.fill(24, 5, 25, 12, 'v'); f.vwall(23, 26, 35, ':')
    else: f.fill(24, 5, 25, 12, 'o')
    for y in range(3, 37, 4): f.hwall(2, 7, y, 'b')
    for y in range(3, 37, 4):
        if s == 1 or y > 14: f.hwall(28, 31, y, 'b')
    f.hwall(12, 20, 2, 'b'); f.hwall(12, 20, 36, 'b'); f.stamp(13, 4, ['c.d.c.d']); f.stamp(13, 34, ['ss.t.ss'])
    if s == 2: f.room(26, 0, 33, 12); f.door(29, 12); f.outer(2); f.stamp(28, 2, ['x.x', '...', '.a.', '...', 'x.x', '...', 'bbb'])
    f.lamps(5, 5, 9, 3) ; f.lamps(8, 4, 2, 5); plan(1, s, f)

# ---- 2 THE REFECTORY: 36 x 40, looking west. The hall is as high as the house -----------------------------------------------------------------------------------
house(2, 'THE REFECTORY', 112, 58, 36, 40, 0, 2, 3)
f = F(36, 40, ':'); f.outer(2)
f.door(0, 18, 4, True); f.vwall(23, 0, 39); 
for y in (3, 11, 19, 27, 35): f.door(23, y, 3, True)
for x in (3, 8, 13, 18): f.vwall(x, 4, 16, 'T'); f.vwall(x - 1, 4, 16, 'e'); f.vwall(x + 1, 4, 16, 'e')
for x in (3, 8, 13, 18): f.vwall(x, 23, 35, 'T'); f.vwall(x - 1, 23, 35, 'e'); f.vwall(x + 1, 23, 35, 'e')
f.put(21, 2, 'p'); f.put(21, 37, 'p'); f.put(1, 2, 'p'); f.put(1, 37, 'p')
f.fill(24, 1, 34, 38, '`')
for n, y in ((2, 1), (3, 9), (9, 17), (5, 25), (6, 33)):                     # five counters, one after the other: what there is, over each
    f.hwall(26, 33, y + 4, 'k') if y < 33 else f.hwall(26, 33, y + 3, 'k'); f.hwall(27, 33, y, 'K'); f.put(29, y + 2, str(n)); f.put(32, y + 2, str(n))
f.fill(33, 30, 34, 37, '.') if False else None
f.pictures(0, 0, 23, 39, 4, 'e'); f.lamps(5, 5, 5, 3); plan(2, 0, f)
f = F(36, 40, ':'); f.outer(2); f.fill(1, 1, 21, 38, 'o'); f.fill(1, 18, 21, 21, 'o')
f.fill(22, 1, 34, 38, ':')
f.stamp(25, 3, ['bbbbbbbb', '...8....', 'kkkkkkkk', 'uuuuuuuu'])
for y in (11, 14, 17, 23, 26, 29, 32):
    f.stamp(25, y, ['ctc.ctc'])
f.fill(33, 30, 34, 37, 'o'); f.vwall(32, 30, 37); f.stamp(23, 36, ['ss.t.ss']); f.put(24, 20, 'y')
f.lamps(5, 4, 24, 3); plan(2, 1, f)
f = PLANS[(2, 0)]; g = F(36, 40); g.g = [list(r) for r in f]; g.fill(33, 30, 34, 37, '^'); g.vwall(32, 29, 37); g.put(32, 29, '`'); g.hwall(26, 31, 36, 'k'); g.hwall(26, 31, 33, 'K'); g.put(29, 35 - 1, '6'); g.put(27, 35 - 1, '6'); g.put(28, 31, '`')
for y in (30, 31): g.put(33, 29, '`'); g.put(34, 29, '`')
plan(2, 0, g)

# ---- 3 THE HALL OF LIFE: 38 x 36, looking south. Glass, mostly: a sea on the left, a wood on the right, and the laboratories behind ----------------------------------
house(3, 'THE HALL OF LIFE', 110, 10, 38, 36, 0, 2, 2)
f = F(38, 36, '.'); f.outer(4)
f.door(17, 35, 4); f.hwall(0, 37, 11); f.door(8, 11, 2); f.door(26, 11, 2); f.vwall(19, 0, 11); f.door(19, 5, 2, True); f.outer(4)
f.fill(1, 1, 18, 10, '`'); f.fill(20, 1, 36, 10, '`')
f.stamp(2, 2, ['V..V..V..V..V.', '..............', '..............', '..............', 'V..V..V..V..V.', '..............', '..............', 'qqqq..qqqq....'])       # what is grown here
f.stamp(21, 2, ['qqqq.qqqq.qqqq', '..............', '..c....c....c.', '..............', 'MMM..qqqq..CCC', '..............', '..............', 'dcd..dcd..dcd.'])
f.fill(3, 14, 13, 18, 'Q'); f.fill(3, 22, 13, 26, 'Q')                        # the sea, and the way through it
f.stamp(3, 28, ['ee..ee..ee']); f.stamp(2, 31, ['x..x..x']); f.put(1, 13, 'p'); f.put(16, 13, 'a')
f.vwall(16, 28, 34, '.')
for x0, y0, x1, y1 in ((21, 14, 26, 18), (30, 14, 35, 18), (21, 22, 26, 26), (30, 22, 35, 26), (21, 30, 26, 32), (30, 30, 35, 32)): f.fill(x0, y0, x1, y1, 'g')
f.stamp(27, 20, ['F']); f.stamp(22, 28, ['ee..ct.tc']); f.stamp(33, 28, ['kk']); f.put(34, 27, '1') if False else None
f.fill(15, 13, 16, 20, '^'); f.put(16, 21, '.'); f.put(15, 21, '.'); f.put(16, 12, '.')
f.lamps(5, 4, 4, 4); plan(3, 0, f)
f = F(38, 36, '.'); f.outer(4); f.fill(2, 14, 14, 26, 'o'); f.fill(20, 13, 36, 34, 'o'); f.fill(15, 13, 16, 20, 'o'); f.fill(15, 21, 19, 21, '.')
f.hwall(0, 37, 11); f.door(16, 11, 2); f.outer(4)
f.stamp(3, 2, ['dcd.dcd.dcd.dcd', '...............', '...............', 'TTTT.TTTT.TTTTT', 'cccc.cccc.ccccc']); f.stamp(20, 2, ['bbbbbbb', '...7...', 'kkkkkkk', '.......', 'ctc.ctc', '.......', 'ctc.ctc'])      # tea, over the trees
f.stamp(30, 3, ['ss.ss', '.t.t.', 'ss.ss']); f.stamp(3, 29, ['a...x...a', '.........', '.........', 'ee..ee..ee'])
f.lamps(5, 4, 4, 4); plan(3, 1, f)

# ---- 4 THE OBSERVATORY: 36 x 36, looking south. A hall with a pendulum, a room full of stars, and the telescope over both ------------------------------------------------
house(4, 'THE OBSERVATORY', 10, 10, 36, 36, 0, 2, 2)
f = F(36, 36, '.'); f.outer(2)
f.door(16, 35, 4); f.put(17, 27, 'Z')                                          # the pendulum
f.hwall(0, 35, 19); f.door(17, 19, 2)
f.vwall(8, 19, 35); f.door(8, 26, 2, True); f.vwall(27, 19, 35); f.door(27, 26, 2, True)
f.stamp(1, 21, ['bbbbbb', '..1...', 'kkkkk.', '......', 'ct.tc.', '......', 'ct.tc.', '......', 'ct.tc.'])                      # coffee, on the dark side
f.stamp(29, 21, ['x..x.x', '......', '......', 'x....x', '......', '......', 'x..x.x', '......', '.a..a.'])
for k in range(4):                                                             # seats in rings, all of them looking up
    a = 3 + k * 2; f.hwall(17 - a, 18 + a, 1 + 2, '.')
import math
for r in (4, 6, 8):
    for t in range(0, 360, 18 if r == 4 else 12 if r == 6 else 9):
        if 74 < t < 106 or 254 < t < 286 or t < 13 or t > 347 or 167 < t < 193: continue
        x, y = round(17.5 + r * math.cos(math.radians(t))), round(10 + r * math.sin(math.radians(t)))
        if 0 < x < 35 and 0 < y < 18: f.put(x, y, 'A')
f.put(17, 10, 'Y'); f.put(18, 10, '.'); f.vwall(3, 1, 18, '.'); f.vwall(32, 1, 18, '.')
f.fill(1, 2, 2, 9, '^'); f.put(1, 1, '.'); f.put(2, 1, '.')
for x, y in ((10, 21), (25, 21), (10, 33), (25, 33)): f.put(x, y, 'H')
f.put(11, 33, 'p'); f.put(24, 33, 'p'); f.pictures(8, 19, 27, 35, 4, 'ew'); f.lamps(6, 5, 5, 4); plan(4, 0, f)
f = F(36, 36, '.'); f.outer(2); f.fill(1, 2, 2, 9, 'o'); f.put(17, 11, 'E'); f.hwall(0, 35, 23); f.door(17, 23, 2)
f.stamp(8, 5, ['dcd']); f.stamp(25, 5, ['dcd']); f.stamp(8, 17, ['CCC']); f.stamp(25, 17, ['CCC']); f.stamp(4, 26, ['ss.t.ss..U...U...U..ss.t.ss']); f.stamp(6, 30, ['a.....x.....x.....x.....a']); f.outer(2)
f.lamps(6, 6, 5, 4); plan(4, 1, f)

# ---- 5 THE ARTS: 36 x 28, looking east -----------------------------------------------------------------------------------------------------------------------------------------
house(5, 'THE ARTS', 9, 110, 36, 28, 0, 2, 1)
f = F(36, 28, ':'); f.outer(2, 2)
f.door(35, 12, 4, True); f.vwall(24, 0, 27); f.door(24, 12, 4, True); f.vwall(12, 0, 27); f.door(12, 6, 3, True); f.door(12, 19, 3, True); f.outer(2, 2)
f.room(0, 0, 0, 0)
f.stamp(4, 4, ['a....a']); f.stamp(4, 13, ['ee..ee']); f.stamp(4, 22, ['a....a']); f.fill(16, 11, 20, 16, '.'); f.put(18, 13, 'Y'); f.stamp(15, 5, ['x..a..x']); f.stamp(15, 22, ['x..a..x'])
f.stamp(26, 2, ['bbbbbb', '..1...', 'kkkkkk', '......', 'ctc.ct', '......', 'ctc.ct']); f.fill(32, 17, 33, 24, '^'); f.vwall(31, 17, 25); f.put(31, 25, ':') ; f.stamp(26, 19, ['ss', 't.', 'ss']); f.put(33, 11, 'p'); f.put(33, 16, 'p')
f.pictures(0, 0, 12, 27, 3); f.pictures(12, 0, 24, 27, 3); f.pictures(24, 0, 35, 27, 4, 'w'); f.lamps(4, 4, 3, 3); plan(5, 0, f)
f = F(36, 28, ':'); f.outer(2, 3); f.fill(15, 9, 21, 18, 'o'); f.fill(32, 17, 33, 24, 'o'); f.vwall(31, 17, 24)
f.vwall(12, 0, 27); f.door(12, 13, 2, True); f.vwall(24, 0, 27); f.door(24, 13, 2, True); f.outer(2, 3)
f.stamp(2, 3, ['SSSSSSSSS', 'S.y....eS', '.........', 'ccccccccc', '.........', 'ccccccccc', '.........', 'ccccccccc'])                      # music
f.stamp(3, 20, ['l.a.l.a.l', '.........', 'd.d.d.d.d', 'c.c.c.c.c']); f.stamp(27, 4, ['a..a..a', '.......', 'q.q.q.q', 'c.c.c.c']); f.stamp(16, 4, ['ee.a.ee']); f.stamp(16, 22, ['ee.a.ee'])
f.pictures(12, 0, 24, 27, 3); f.pictures(24, 0, 35, 16, 3); f.pictures(0, 14, 12, 27, 3, 'e'); f.lamps(4, 4, 3, 3); plan(5, 1, f)

# ---- 6 THE UNION: 38 x 30, looking west ----------------------------------------------------------------------------------------------------------------------------------------
house(6, 'THE UNION', 110, 110, 38, 30, 0, 2, 3)
f = F(38, 30, ':'); f.outer(3)
f.door(0, 13, 4, True); f.door(16, 0, 3)
f.stamp(1, 1, ['bbbbbbbbbb..', '...1...1....', 'kkkkkkkkkk..'])                                                                                     # HALF-LIFE COFFEE
for x in (2, 7): f.stamp(x, 6, ['ctc', '...', 'ctc'])
f.stamp(2, 11, ['ss..ss'])
f.vwall(25, 0, 29); f.door(25, 13, 4, True); f.outer(3)
for n, y in ((2, 1), (3, 7), (9, 19), (8, 25)):
    f.hwall(29, 36, y, 'K'); f.put(31, y + 1, str(n)); f.put(34, y + 1, str(n)); f.hwall(29, 36, y + 2, 'k')
f.fill(26, 1, 28, 28, '`')
for y in (4, 5, 10, 11, 12, 13, 14, 15, 16, 17, 22, 23): f.hwall(29, 36, y, '`')
for y in (20, 23, 26):
    for x in (3, 8, 13): f.stamp(x, y, ['ctc'])
f.stamp(14, 8, ['TTTT', 'cccc']); f.stamp(18, 2, ['bbbbbb', '......', 'bbbbbb', '......', 'bbbbbb']); f.fill(22, 19, 23, 26, '^'); f.vwall(21, 19, 27); f.put(21, 27, ':'); f.put(13, 16, 'a'); f.stamp(33, 13, ['ff']); f.fill(17, 20, 19, 26, 'Q')
f.pictures(0, 0, 25, 29, 4, 'e'); f.lamps(5, 5, 4, 4); plan(6, 0, f)
f = F(38, 30, ','); f.outer(3); f.fill(22, 19, 23, 26, 'o'); f.vwall(21, 19, 26)
f.stamp(3, 3, ['mmmmmmm', '.......', '.......', 'mmmmmmm']); f.stamp(3, 10, ['h..h..h', '.......', '.......', 'h..h..h']); f.stamp(3, 18, ['nn.nn.nn']); f.stamp(3, 22, ['ss.t.ss', '.......', 'ss.t.ss'])
f.fill(13, 12, 24, 17, ';'); f.stamp(14, 2, ['SSSSSSSSS', 'S..y..lSS', '.........', '.ccccccc.', '.ccccccc.'])
f.vwall(27, 0, 29); f.door(27, 5, 2, True); f.door(27, 22, 2, True); f.hwall(27, 37, 14); f.outer(3); f.stamp(29, 3, ['TTTT', 'cccc', '....', 'TTTT', 'cccc']); f.stamp(35, 2, ['b', 'b', 'b', 'b', 'b']); f.stamp(29, 17, ['bbbbbb', '..8...', 'kkkkkk', 'uuuuuu', '......', 'ctc.ct', '......', 'ctc.ct'])
f.lamps(5, 5, 4, 4); plan(6, 1, f)

# ---- 7, 8 two kiosks on the lawn ------------------------------------------------------------------------------------------------------------------------------------------------------
house(7, 'THE KIOSK', 60, 86, 9, 8, 0, 1, 0)
f = F(9, 8, '`'); f.outer(2); f.door(3, 0, 3); f.stamp(1, 5, ['kkkkkk.', '..1.1..'][0:2]); f.stamp(1, 2, ['c.....c']); f.put(4, 3, '*'); plan(7, 0, f)
house(8, 'THE ICE HOUSE', 87, 86, 9, 8, 0, 1, 0)
f = F(9, 8, '`'); f.outer(2); f.door(3, 0, 3); f.stamp(1, 5, ['kkkkkk.', '..5.5..'][0:2]); f.stamp(1, 2, ['c.....c']); f.put(4, 3, '*'); plan(8, 0, f)

for h, x, y, gate in PAIRS:
    bank_of(h, x, y, 2, gate)
    for s in range(HOUSES[h]['lo'], HOUSES[h]['hi']):
        f = F(1, 1); f.g = [list(r) for r in PLANS[(h, s)]]; f.d, f.w = len(f.g), len(f.g[0]); bank(f, x, y, 2, gate); PLANS[(h, s)] = f.rows()

HEADER = open(__file__.replace('campus_plans.py', 'campus_plans_header.txt')).read()
def write(path):
    out = [HEADER]
    names = []
    for (h, s), rows in sorted(PLANS.items()):
        H = HOUSES[h]; assert len(rows) == H['d'] and all(len(r) == H['w'] for r in rows), (h, s)
        fn = 'cp-%d-%s' % (h, 'b%d' % -s if s < 0 else s); names.append((h, s, fn))
        out.append(';; %s, storey %d\n(defn %s [(j : I32)] : String\n  (case j\n%s\n    ""))\n' % (H['name'], s, fn, '\n'.join('    %d "%s"' % (k, r) for k, r in enumerate(rows))))
    out.append(';; row j of storey s of house h, west to east; "" there is none\n(defn campus-row [(h : I32) (s : I32) (j : I32)] : String\n  (case (+ (* 16 h) (+ s 5))\n%s\n    ""))\n' % '\n'.join('    %d (%s j)' % (16 * h + s + 5, fn) for h, s, fn in names))
    out.append(';; houses, and of each: 0, 1 its north-west corner in cells of the campus, 2, 3 its size in cells, 4, 5 its storeys from .. up to (not with), 6 the side its door is on: 0 north 1 east 2 south 3 west\n(defn campus-houses [] : I32 %d)\n(defn campus-house [(h : I32) (what : I32)] : I32\n  (case h\n%s\n    0))\n' % (len(HOUSES), '\n'.join('    %d (case what 0 %d 1 %d 2 %d 3 %d 4 %d 5 %d 6 %d 0)' % (n, H['i'], H['j'], H['w'], H['d'], H['lo'], H['hi'], H['front']) for n, H in sorted(HOUSES.items()))))
    out.append('(defn campus-house-name [(h : I32)] : String\n  (case h\n%s\n    ""))\n' % '\n'.join('    %d "%s"' % (n, H['name']) for n, H in sorted(HOUSES.items())))
    out.append(';; the lifts, and of each: 0 its house, 1, 2 the middle of its shaft in cells of the house, 3 the side its gate is on along u (1 or -1), 4 its bank\n(defn campus-lifts [] : I32 %d)\n(defn campus-lift [(k : I32) (what : I32)] : I32\n  (case k\n%s\n    0))\n' % (len(LIFTS), '\n'.join('    %d (case what %s 0)' % (k, ' '.join('%d %s' % (e, v if v >= 0 else '(- 0 %d)' % -v) for e, v in enumerate(l))) for k, l in enumerate(LIFTS))))
    out.append(';; the aquariums, and of each: 0 its house, 1, 2 its corner and 3, 4 its size in cells of the house, 5, 6 from which height to which, 7 it is round, 8, 9 the rows of the way through it, from .. up to (not with), 0 0: none, 10 who lives in it: 0 what swims round the thread 1 a sea 2 jellyfish 3 a reef\n(defn campus-tanks [] : I32 %d)\n(defn campus-tank [(k : I32) (what : I32)] : I32\n  (case (+ (* 16 k) what)\n%s\n    0))\n' % (len(TANKS), '\n'.join('    %d %d' % (16 * k + w, v) for k, t in enumerate(TANKS) for w, v in enumerate(t) if v)))
    open(path, 'w').write('\n'.join(out))
if __name__ == '__main__':
    if len(sys.argv) > 3 and sys.argv[1] == 'show':
        for r in PLANS[(int(sys.argv[2]), int(sys.argv[3]))]: print(r)
    else:
        write(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'stdlib', 'shankpit', 'bigo_campus_plans.prn')); print(len(PLANS), 'floors,', sum(len(r) for r in PLANS.values()), 'rows')

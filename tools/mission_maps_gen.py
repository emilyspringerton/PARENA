#!/usr/bin/env python3
"""mission_maps_gen.py -- authors the BIG_O mission levels and writes stdlib/shankpit/mission_maps.prn.

Act I, Mission 1, "Clean Up Your Math" (BIG_O docs/a1m1.md): Dr. Thorne's night-shift heist. The level is authored here
as rooms, walls and props, with the same Map primitives and material language as PROTECT THE VIP (vip_maps_gen.py);
the .prn this writes is the PARENA table SHANKPIT reads (packages/simulation/mission_maps.h builds it into a level and
packages/simulation/mission_director.h runs the mission on it). Edit here and rerun:

    python3 tools/mission_maps_gen.py        # from the PARENA root; rewrites stdlib/shankpit/mission_maps.prn

then scripts/gen_mission_rules.sh in SHANKPIT. Never hand-edit mission_maps.prn.

Founder real-time, 2026-12-20: "we have a sandbox world but we don't have anything that's going on in it right now. We
have missions, but we need to wire them all up" -- this is the first one wired into the world, and the template.

THE BUILDING (x east, z south, units as SHANKPIT's: a player is 6.5 tall and runs about 60 a second):
  OFF-BOOKS BASEMENT  your own lab, sealed, off to the east. You start here, at the terminal the brief came in on. The
                      service elevator takes you up; the centrifuge terminal is where the stolen data goes.
  MAINTENANCE HALLWAY the south strip. The laundry chute (the Level-2 smock) at its west end, the janitor's cart (a mop)
                      at its east end, the service elevator in the middle. Witness zone GENERATOR: janitors only, but
                      nobody works here at night.
  SECTOR-2 FLOOR      smock-only, through the one door from the hallway. Rows of lab benches, fume hoods, three lab
                      techs on the night shift: the witnesses.
  ROOM 404            behind a glass wall (the techs see in): the air-gapped terminal, the supervisor at it.
  BREAK ROOM          where the supervisor goes on his break -- through the door from Room 404.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vip_maps_gen import Map, chain, pick, METAL, CONCRETE, BRICK, WOOD, GLASS, T  # noqa: E402

# witness zones (SHANKPIT witness_sim.h)
Z_PUBLIC, Z_LAB, Z_EXEC, Z_GENERATOR, Z_VAULT = 0, 1, 2, 3, 4

# named points (mission_maps.h MIS_PT_*): x, z, and a yaw (stand points) or an interaction radius
PT_NAMES = ["LAUNDRY_CHUTE", "MOP", "ELEVATOR_TOP", "ELEVATOR_BOTTOM", "TERMINAL", "CENTRIFUGE", "SUP_DESK",
            "SUP_COUCH", "ARRIVE_TOP", "ARRIVE_BOTTOM", "SECTOR2_DOOR", "BRIEF_TERMINAL"]


def sector2():
    mp = Map("SECTOR-2", 260, 120)
    mp.points = {}
    mp.zones = []
    mp.techs = []
    mp.boundary(h=30)
    H = 22
    # ---- the building shell, sealed: the only ways in are the elevators ----
    mp.room(-120, -80, 120, 80, H, CONCRETE)
    # hallway / Sector-2 wall, the one smock-only door
    mp.wall_x(50, -120, 120, H, CONCRETE, gaps=[(-72, -58)])
    # Room 404's glass front (the floor sees in) with its door, then the break room's concrete wall and door
    mp.segs_z(40, H, [(-80, -22, GLASS), (-22, -8, None), (-8, 0, GLASS)])
    mp.wall_z(40, 0, 50, H, CONCRETE, gaps=[(22, 36)])
    # Room 404 / break room, the supervisor's door
    mp.wall_x(0, 40, 120, H, CONCRETE, gaps=[(94, 108)])

    # ---- maintenance hallway ----
    mp.prop(-100, 76, 10, 6, 9, METAL)                  # the laundry chute
    mp.points["LAUNDRY_CHUTE"] = (-100, 70, 10)
    mp.prop(100, 75, 6, 4, 3, WOOD)                     # the janitor's cart
    mp.prop(108, 76, 4, 4, 5, METAL)                    # the mop bucket's shelf
    mp.points["MOP"] = (102, 70, 10)
    mp.prop(-11, 77, 4, 6, H, METAL)                    # the service elevator's frame
    mp.prop(11, 77, 4, 6, H, METAL)
    mp.prop(0, 79, 18, 2, H, METAL)                     # its doors
    mp.points["ELEVATOR_TOP"] = (0, 71, 10)
    mp.points["ARRIVE_TOP"] = (0, 64, 0)                # out of the car, facing the hallway's north wall
    mp.points["SECTOR2_DOOR"] = (-65, 50, 8)
    mp.zones.append((-120, 50, 120, 80, Z_GENERATOR))

    # ---- Sector-2 floor: benches in rows, aisles between, fume hoods on the north wall ----
    for z in (-55, -30, -5, 20):
        for x0 in (-110, -70, -30):
            mp.block(x0, z - 2, x0 + 30, z + 3, 4, METAL)
    mp.block(-110, -78, -70, -74, 11, METAL)            # fume hoods
    mp.block(-50, -78, -10, -74, 11, METAL)
    mp.prop(25, 38, 8, 8, 5, WOOD)                      # a supply crate by the door
    mp.zones.append((-120, -80, 40, 50, Z_LAB))
    mp.techs = [(-100, -42), (-35, -42), (10, -17), (-75, -17), (-100, 8), (-35, 8), (10, 34), (-62, 38),
                (25, -60), (-60, -66)]

    # ---- Room 404: the terminal against the east wall, server racks on the north ----
    mp.prop(113, -50, 6, 14, 4, METAL)                  # the air-gapped terminal's desk
    mp.points["TERMINAL"] = (106, -50, 9)
    mp.points["SUP_DESK"] = (104, -50, -90)             # where he stands logged in, facing the screen (east)
    mp.block(56, -78, 100, -72, 14, METAL)              # server racks
    mp.zones.append((40, -80, 120, 0, Z_LAB))

    # ---- break room ----
    mp.prop(100, 44, 20, 6, 3, WOOD)                    # the couch
    mp.prop(66, 24, 10, 10, 3, WOOD)                    # a table
    mp.points["SUP_COUCH"] = (100, 34, 180)
    mp.zones.append((40, 0, 120, 50, Z_LAB))

    # ---- the off-books basement ----
    mp.room(170, -40, 250, 40, H, CONCRETE)
    mp.prop(238, 0, 8, 8, 6, METAL)                     # the centrifuge
    mp.points["CENTRIFUGE"] = (231, 0, 9)
    mp.prop(186, -34, 14, 5, 4, WOOD)                   # the desk the brief came in on
    mp.points["BRIEF_TERMINAL"] = (186, -28, 8)
    mp.prop(199, 37, 4, 6, H, METAL)                    # the elevator, basement end
    mp.prop(221, 37, 4, 6, H, METAL)
    mp.prop(210, 39, 18, 2, H, METAL)
    mp.points["ELEVATOR_BOTTOM"] = (210, 31, 10)
    mp.points["ARRIVE_BOTTOM"] = (210, 24, 0)
    mp.zones.append((170, -40, 250, 40, Z_PUBLIC))
    mp.spawns = [(196, -8, 180), (210, -8, 180), (224, -8, 180), (203, -20, 180)]
    return mp


MAPS = [sector2()]


def emit(path):
    out = []
    w = out.append
    w(";; stdlib/shankpit/mission_maps.prn -- BIG_O's mission levels. GENERATED by tools/mission_maps_gen.py: edit there and")
    w(";; rerun it. Never hand-edit this file.")
    w(";;")
    w(";; Read by SHANKPIT packages/simulation/mission_maps.h (builds the level) and mission_director.h (runs the mission).")
    w(";; Box fields (mis-map-box m i f): 0 centre x, 1 centre z, 2 base y, 3 width, 4 depth, 5 height, 6 material")
    w(";; (0 metal 1 concrete 2 brick 3 wood 4 glass). Points (mis-map-point m k f): 0 x 1 z 2 yaw or radius; k is")
    w(";; " + " ".join(f"{i} {n}" for i, n in enumerate(PT_NAMES)) + ".")
    w(";; Zones (mis-map-zone m k f): 0 x0 1 z0 2 x1 3 z1 4 witness zone (0 public 1 lab 2 exec 3 generator 4 vault).")
    w(";; Spawns (mis-map-spawn m i f): 0 x 1 z 2 yaw. Tech waypoints (mis-map-tech m k f): 0 x 1 z.")
    w(";; Maps: " + " ".join(f"{i} {mp.name}" for i, mp in enumerate(MAPS)) + ".")
    w("(module shankpit/mission-maps)")
    w("(export mis-map-count mis-map-half-x mis-map-half-z mis-map-box-count mis-map-box mis-map-point-count mis-map-point")
    w("        mis-map-zone-count mis-map-zone mis-map-spawn-count mis-map-spawn mis-map-tech-count mis-map-tech)")
    w("")
    w("(defn vip-pick [(f : I32) (a : I32) (b : I32) (c : I32) (d : I32) (e : I32) (g : I32) (h : I32)] : I32")
    w("  (if (= f 0) a (if (= f 1) b (if (= f 2) c (if (= f 3) d (if (= f 4) e (if (= f 5) g h)))))))")
    w("")
    w(f"(defn mis-map-count [] : I32 {len(MAPS)})")
    w("(defn mis-map-half-x [(m : I32)] : I32 " + chain("m", [str(mp.half_x) for mp in MAPS]) + ")")
    w("(defn mis-map-half-z [(m : I32)] : I32 " + chain("m", [str(mp.half_z) for mp in MAPS]) + ")")
    w("(defn mis-map-box-count [(m : I32)] : I32 " + chain("m", [str(len(mp.boxes)) for mp in MAPS]) + ")")
    w("")
    disp = []
    for mi, mp in enumerate(MAPS):
        chunks = [mp.boxes[k:k + 24] for k in range(0, len(mp.boxes), 24)]
        names_c = []
        for ci, ch in enumerate(chunks):
            fn = f"mis-map-{mi}-boxes-{ci}"
            names_c.append(fn)
            w(f";; {mp.name}, boxes {ci * 24}..{ci * 24 + len(ch) - 1}")
            w(f"(defn {fn} [(i : I32) (f : I32)] : I32")
            w("  " + chain("i", [pick(b) for b in ch]) + ")")
        w(f"(defn mis-map-{mi}-box [(i : I32) (f : I32)] : I32")
        w("  " + chain("c", [f"({n} (- i {k * 24}) f)" for k, n in enumerate(names_c)]).replace("(= c ", "(= (/ i 24) ").replace("(< c ", "(< (/ i 24) ") + ")")
        w("")
        disp.append(f"(mis-map-{mi}-box i f)")
    w("(defn mis-map-box [(m : I32) (i : I32) (f : I32)] : I32 " + chain("m", disp) + ")")
    w("")
    w(f"(defn mis-map-point-count [] : I32 {len(PT_NAMES)})")
    pts = []
    for mp in MAPS:
        missing = [n for n in PT_NAMES if n not in mp.points]
        if missing:
            raise SystemExit(f"{mp.name}: points missing: {missing}")
        pts.append(chain("k", [chain("f", [str(v) for v in mp.points[n]]) for n in PT_NAMES]))
    w("(defn mis-map-point [(m : I32) (k : I32) (f : I32)] : I32")
    w("  " + chain("m", pts) + ")")
    w("")
    w("(defn mis-map-zone-count [(m : I32)] : I32 " + chain("m", [str(len(mp.zones)) for mp in MAPS]) + ")")
    zs = [chain("k", [chain("f", [str(v) for v in z]) for z in mp.zones]) for mp in MAPS]
    w("(defn mis-map-zone [(m : I32) (k : I32) (f : I32)] : I32")
    w("  " + chain("m", zs) + ")")
    w("")
    w("(defn mis-map-spawn-count [(m : I32)] : I32 " + chain("m", [str(len(mp.spawns)) for mp in MAPS]) + ")")
    ss = [chain("i", [chain("f", [str(v) for v in s]) for s in mp.spawns]) for mp in MAPS]
    w("(defn mis-map-spawn [(m : I32) (i : I32) (f : I32)] : I32")
    w("  " + chain("m", ss) + ")")
    w("")
    w("(defn mis-map-tech-count [(m : I32)] : I32 " + chain("m", [str(len(mp.techs)) for mp in MAPS]) + ")")
    ts = [chain("k", [chain("f", [str(v) for v in t]) for t in mp.techs]) for mp in MAPS]
    w("(defn mis-map-tech [(m : I32) (k : I32) (f : I32)] : I32")
    w("  " + chain("m", ts) + ")")
    # vip_maps.prn has its own vip-pick: both modules link into one binary, so this one is mis-pick
    text = "\n".join(out).replace("vip-pick", "mis-pick")
    with open(path, "w") as fh:
        fh.write(text + "\n")
    for mp in MAPS:
        mats = [0] * 5
        for b in mp.boxes:
            mats[b[6]] += 1
        print(f"{mp.name}: {len(mp.boxes)} boxes (metal {mats[0]}, concrete {mats[1]}, brick {mats[2]}, wood {mats[3]},"
              f" glass {mats[4]}), {len(mp.points)} points, {len(mp.zones)} zones, {len(mp.techs)} tech waypoints")


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    emit(sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "stdlib", "shankpit", "mission_maps.prn"))

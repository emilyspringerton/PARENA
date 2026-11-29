# TERRAIN: biome ground you can dig, blow up and mine

Founder, 2026-11-29:

> we want to make it biome based go ahead and ensure we have biomes sketched out for all of these we want to integrate with the OG
> shankpit maps system and that system needs to be upgraded with terrains the terrain needs to be destructable via digging explosions
> mining etc so im not sure if we need to bring in PAPERCRAFT tech or what

> how can we get the real game to come to life use the primatives nock tools gives you feel free to create new materials etc

Earlier the same day: the world is **server authoritative** ("we need the server to be the one to do it not the client"), it plays
**like a roguelike to start**, and "it's really all one thing": GoblinFoxDragon (the server), SURVIVAL / the Kikoryu GUI (the client),
SHANKPIT_OG (the C engine) and NOCK (IDUNA's level, material and texture tools).

## What exists already (checked 2026-11-29)

| piece | where | what it gives terrain |
|---|---|---|
| biomes | `stdlib/shankpit_survival/sv_biome.prn`, `BIOMES.md` | 14 looks (floor, sky, fog, trees) for SURVIVAL's zones; the zone -> biome map was name matching in the page host |
| NOCK level materials | `SHANKPIT/packages/world/level_boxes.h`, IDUNA `internal/nock` | a level's materials array: name, shader, friction, density (kg/m^3); the look is a PARENA texture `shankpit-material-<name>` in NOCK's library (tile, plaster, marble, three woods) |
| OG SHANKPIT destruction | `SHANKPIT/packages/world/brick_rigid.h` | geometry that breaks off and falls, mass from the NOCK material's density |
| PAPERCRAFT's Paper Engine | `PAPERCRAFT/packages/common/papercraft_worldobjects.h` + its PARENA material toughness rules | punchable props and walls that crack into fragments, damage persisted on the server |
| GFD worldapi | `GoblinFoxDragon/server/worldapi` | the old Minecraft-style block chunks (too slow as the live backend, per the founder) |
| server-authoritative mobs | `wm_mobsync.prn`, GFD `apps2/mud/svmobs.go` | the pattern: PARENA rules compiled into the server with BURROW, a text stream to the client, the client only draws |

## The decision

**Ground is new: columns with strata. Buildings and props are PAPERCRAFT's Paper Engine.** Do not bring PAPERCRAFT in for the ground,
and do not go back to voxels.

- A zone's ground is a grid of **columns**, one cell = 1 GFD unit = 10 SURVIVAL units (the mob-sync scale). Each column has a surface
  height and, under it, the **strata** of its biome: top material, sub material, deep material with ore veins, bedrock 8 cells down.
  Digging lowers a column by one cell and shows what is under it; an explosion lowers every column it reaches by what breaks; mining
  is digging an ore cell with a pickaxe, and the cell goes to your bag. That is cheap to store (one height and a few edits per column),
  cheap to send (deltas), and SHANKPIT's box renderer can draw it (a column is a box). PAPERCRAFT's own rule is "not voxels", and so is
  this.
- **Buildings, walls and props** keep the destruction they have or are about to get: SHANKPIT's `brick_rigid` (pieces fall away) and
  PAPERCRAFT's Paper Engine (cracks, fragments, persisted damage). The Paper Engine's material toughness should read the same material
  table as the ground (TERR-6), so a brick wall and a brick column break the same way.
- **Materials are NOCK materials** with three new numbers: **hardness** (hits to dig one cell), **blast resistance**, and **yield** (what
  a removed cell drops). 22 materials (`data/materials.tsv`): turf, dirt, sand, clay, gravel, stone, bedrock, peat, mud, snow, ice,
  salt, coal, copper ore, iron ore, geode (crystal shards: the telecrystal economy), paving, concrete, brick, redrock, planks, air.
  Each one gets a NOCK texture the same way the municipal six did.
- **The server decides every change.** `wm_terrain.prn` is the rules (strata, ore, tool power, dig hits, blast falloff, loose ground),
  compiled into GoblinFoxDragon with BURROW (`apps2/mud/internal/burrowgen/wm_terrain_gen.go`, drift-tested) and into the clients with
  PARENA. The server rolls the dice and passes the rolls; the rules have no RNG.

## The sketch: every GFD zone has a biome (`data/zones.tsv`, `data/biomes.tsv`)

| biome | ground (top / sub / deep, ore) | relief | GFD zones |
|---|---|---|---|
| 0 city | concrete / dirt / stone, coal, iron | flat | the TYLER city districts 200-207 (SHANKPIT's CITY) |
| 1 meadow | turf / dirt / stone, coal 3%, copper 1% | gentle | Meadow, Fledgling Field |
| 2 swamp | mud (2) / peat / clay, a little coal | flat | Swampville, Pellet Marsh, Cormorant Marsh |
| 3 hills | turf / gravel / stone, coal 5%, copper 2% | rolling | Hills |
| 4 salt flats | salt / sand / stone | flat | Salt Flats |
| 5 coast | sand (2) / sand / stone | low | Handington Docks, Open Balance Quay, Tidepool Fields, Sunken Chapel Coast, Foreclosure Anchorage |
| 6 moor | peat / dirt / stone, coal 4% | gentle | Footnote Moor |
| 7 ridge | stone / stone / stone, iron 3%, copper 2% | steep | Wren's Perch, Observation Tor, Eastwind Ridge, Protocol Wall |
| 8 terraces | turf / clay / stone, copper 2% | stepped | Pilgrim's Terraces, Shrine Stair of a Thousand Gates |
| 9 forest | turf / dirt / stone, coal 3% | rolling | Tanuki Council Road, The Wellspring of Tides |
| 10 snow | snow / dirt / stone, iron 2% | hilly | seed only (no named zone yet) |
| 11 town | paving / dirt / stone | flat | New Handington |
| 12 badlands | redrock (2) / clay / stone, copper 4%, iron 1% | steep | Web Cliffs |
| 13 hollow | stone / stone / stone, iron 3%, geode 2% | cave floor | Caves, Roost Deeps, Cataloguer's Stacks, Geode Mines and its rooms, the Sunken Chapel and Tide Vault rooms, every dungeon room (208..) |
| 14 deck (new) | planks | flat | Aboard the Open Balance |

Any zone not listed is 255: the zone's seed picks a biome, as SURVIVAL does today.

## The cards (kanban TERR-*)

1. **TERR-1, done**: materials, biomes, the zone map and the rules in PARENA (`wm_terrain.prn` + `data/*.tsv` + `tools/wm_terrain_gen.py`),
   vendored into GoblinFoxDragon with a drift test and hand-worked contract checks.
2. **TERR-2, GFD server terrain**: per-zone column grid generated from biome + zone seed (relief from `wt-amp-tenths`, ore rolled per deep
   cell at generation), edits persisted (`var/terrain/<zone>`, LZ4), `dig <x> <z>` with the equipped tool, explosions from grenades /
   rockets / dynamite, ore into the bag with mining XP, `SVTERR` (the whole grid on arrival, deltas after) on the mob-sync connection.
3. **TERR-3, SURVIVAL draws and walks the terrain**: columns near the hero as boxes in their material colours, ground height under the
   hero and the puppets, a dig / mine action and thrown explosives that ask the server (never decide).
4. **TERR-4, OG SHANKPIT maps get terrain**: a `terrain` block in the level format (`level_boxes.h` and WORLDMAP's `CONTRACT.md`): grid,
   biome, heights, edits; the C client draws and collides with it, and `brick_rigid` throws blast debris.
5. **TERR-5, NOCK materials**: hardness, blast resistance and yield on NOCK's material editor; the 16 new materials registered with
   PARENA textures (`shankpit-material-<name>`), the way the municipal six were.
6. **TERR-6, the Paper Engine in GFD zones**: buildings and walls as PAPERCRAFT props, their toughness read from the same material table.
7. **TERR-7, SURVIVAL biome by zone id**: SURVIVAL picks its biome from `wt-zone-biome` (the server's zone id arrives in `SVMOBS`)
   instead of matching zone names; the new deck biome gets its look.
8. **Later**: water and rivers, loose sand and gravel sliding (`wt-slides` is ready), caves you dig into, biomes that blend between
   neighbouring rooms, the Knock level tools as the editor for all of it (KNOCK-LVL).

## Honest status

TERR-1 only. Nothing draws terrain yet, the server has no terrain grid, and the numbers (hardness, blast power, ore chances) are first
guesses to tune once a person digs with them.

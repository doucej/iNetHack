#!/usr/bin/env python3
"""
generate_tile_remap.py — build a NetHack 5.0 tileidx -> legacy tileset slot remap.

Background:
  The tileset PNG sheets shipped with iNetHack (1280x1184 px = 40x37 grid of
  32px tiles = 1480 slots) were authored against NetHack 3.6.7's tile layout:
      [0,393]  monsters   (monsters.txt entries, 394 tiles)
      [394,849] objects   (objects.txt entries, 456 tiles)
      [850,1081] other    (other.txt entries, 232 tiles)
      [1082,1479] padding (unused/blank in the sheets)

  NetHack 5.0's generated src/tile.c reorganized the layout (2303 tiles):
      [0,788]    monsters  (789 entries; per-sex male/female variants)
      [789,1271] objects   (483 entries)
      [1272,1514] other    (243 entries)
      [1515,2302] generated (statues / piletops / bodies)

  Rendering 5.0 glyphmap[].tileidx against the old sheets yields out-of-range
  and misaligned indices ("wonky" tiles). This script matches tiles by NAME
  between the two versions' win/share/*.txt files and emits a C table that
  TileSet.m can consult at render time.

Inputs:
  --old-tree  path to a NetHack 3.6.7 tree (default: git worktree at /tmp/nh367)
  --new-tree  path to the iNetHack vendored 5.0 tree (default: repo nethack/)

Output:
  Classes/TileRemap.h  (int tile_remap[] table + metadata)

Usage:
  python3 tools/generate_tile_remap.py > Classes/TileRemap.h   # or -o
"""
import argparse
import json
import os
import re
import sys

# 5.0 region bases (monsters/objects/other tileidx ranges start here;
# generated region starts after other).
OLD_REGIONS = ("monsters", "objects", "other")
NEW_REGIONS = ("monsters", "objects", "other")

ZAP_TYPE_NAMES = {  # 5.0 zap_texts[] ordering == 3.6.7 abstype numbering
    "missile": 0, "fire": 1, "frost": 2, "sleep": 3,
    "death": 4, "lightning": 5, "poison gas": 6, "acid": 7,
}
# 3.6.7 zap glyph numbering is identical (abstype = abs(type) % 10).
OLD_ZAP_NAMES = {f"zap {t} {d}": (t, d) for t in range(8) for d in range(4)}

EXPLOSION_TYPES = ["dark", "noxious", "muddy", "wet", "magical", "fiery", "frosty"]
EXPLOSION_POSITIONS = ["top left", "top center", "top right",
                       "middle left", "middle center", "middle right",
                       "bottom left", "bottom center", "bottom right"]


def parse_txt(path):
    """Return ordered list of names from '# tile N (name)' comment lines."""
    names = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.match(r"#\s*tile\s+(\d+)\s*\((.*)\)\s*$", line)
            if m:
                names.append(m.group(2).strip())
    return names


def load_regions(tree):
    return {r: parse_txt(os.path.join(tree, "win", "share", f"{r}.txt"))
            for r in OLD_REGIONS}


def region_bases(counts, regions):
    bases, off = {}, 0
    for r in regions:
        bases[r] = off
        off += counts[r]
    return bases, off


def strip_sex(name):
    return re.sub(r",\s*(male|female|nogender)$", "", name)


# ---------------------------------------------------------------- monsters --
def map_monsters(old_names, new_names):
    """Map by exact name; both sexes of a 5.0 species share the old tile.
    Falls back to curated equivalents for 5.0-only species."""
    old_index = {}
    for i, n in enumerate(old_names):
        old_index.setdefault(n, i)

    # curated fallbacks for monsters that exist only in 5.0 (or were renamed)
    fallbacks = {
        "displacer beast": "couatl",          # similar shape
        "dwarf leader": "dwarf lord",
        "dwarf ruler": "dwarf king",
        "kobold leader": "kobold lord",
        "gnome leader": "gnome lord",
        "gnome ruler": "gnome king",
        "ogre leader": "ogre lord",
        "ogre tyrant": "ogre king",
        "genetic engineer": "student",         # no closer match in 3.6.7
        "vampire leader": "vampire lord",
        "elf-noble": "elf-lord",
        "elven monarch": "Elvenking",
        "aligned cleric": "aligned priest",
        "cleric": "priest",
        "high cleric": "high priest",
        "amorous demon": "succubus",
        "cave dweller": "caveman",
        "baby gold dragon": "baby orange dragon",
        "gold dragon": "orange dragon",
        "invisible monster": "invisible monster",
    }

    mapping = {}
    unmatched = []
    for i, n in enumerate(new_names):
        key = strip_sex(n)
        if key in old_index:
            mapping[i] = old_index[key]
        elif key in fallbacks and fallbacks[key] in old_index:
            mapping[i] = old_index[fallbacks[key]]
        else:
            unmatched.append((i, n))
    return mapping, unmatched


# ----------------------------------------------------------------- objects --
def map_objects(old_names, new_names):
    """Match by exact name; then normalized (drop generic suffix); then
    curated fallbacks for 5.0-only items."""
    old_index = {}
    for i, n in enumerate(old_names):
        old_index.setdefault(n, i)

    def norm(name):
        # 5.0 uses "X / generic Y" placeholders; old sheets have no such tiles.
        n = re.sub(r"\s*/\s*generic\b.*$", "", name)
        # 5.0 doubled some prefixes: "splash of venom / splash of blinding venom"
        n = re.sub(r"^(splash of venom) / splash of ", r"\1 / ", n)
        return n.strip()

    fallbacks = {
        # 5.0 "generic" placeholder entries (unknown item classes):
        "strange / generic strange": "strange object",
        "weapon / generic weapon": "dagger",
        "armor / generic armor": "leather armor",
        "ring / generic ring": "wire / invisibility",
        "amulet / generic amulet": "circular / amulet of ESP",
        "tool / generic tool": "towel",
        "food / generic food": "cram ration",
        "potion / generic potion": "purple-red / healing",
        "scroll / generic scroll": "KERNOD WEL / identify",
        "spellbook / generic spellbook": "parchment / dig",
        "coin / generic coin": "gold piece",
        "gem / generic gem": "white / diamond",
        "large rock / generic large rock": "rock",
        "iron ball / generic iron ball": "heavy iron ball",
        "venom / generic venom": "splash of venom / blinding venom",
        # wand: the legacy sheets contain no wand art; left blank on purpose
        "silver mace": "mace",
        "crystal helmet / helm of brilliance": "etched helmet / helm of brilliance",
        "etched helmet / helm of caution": "visored helmet / helm of telepathy",
        "gold dragon scale mail": "orange dragon scale mail",
        "gold dragon scales": "orange dragon scales",
        "wooden shield / small shield": "small shield",
        "wooden shield / shield of drain resistance": "small shield",
        "wooden shield / shield of shock resistance": "small shield",
        "perforated / amulet of guarding": "hexagonal / amulet of reflection",
        "cubical / amulet of flying": "square / amulet of change",
        "grappling hook": "iron hook / grappling hook",
        "enormous meatball": "huge chunk of meat",
        "checkered / chain lightning": "curved / lightning",
        "redwood / stasis": "pine / wishing",  # 3.6.7 had no stasis book art
        "splash of venom / blinding venom": "splash of venom / blinding venom",
        "splash of venom / acid venom": "splash of venom / acid venom",
    }

    mapping = {}
    unmatched = []
    for i, n in enumerate(new_names):
        if n in old_index:
            mapping[i] = old_index[n]
            continue
        nn = norm(n)
        if nn in old_index:
            mapping[i] = old_index[nn]
            continue
        if n in fallbacks and fallbacks[n] in old_index:
            mapping[i] = old_index[fallbacks[n]]
            continue
        unmatched.append((i, n))
    return mapping, unmatched


# ------------------------------------------------------------------- other --
def map_other(old_names, new_names):
    """The 'other' region was reorganized in 5.0; map by curated rules."""
    old_index = {}
    for i, n in enumerate(old_names):
        old_index.setdefault(n, i)

    mapping = {}
    notes = []

    def put(new_i, old_name, why):
        if old_name in old_index:
            mapping[new_i] = old_index[old_name]
            notes.append(f"other[{new_i}] {new_names[new_i]!r} -> {old_name!r} ({why})")
        else:
            notes.append(f"other[{new_i}] {new_names[new_i]!r} -> MISSING old {old_name!r}")

    # rooms/walls: 5.0[0] is the 'stone' placeholder; 1..11 renamed walls
    put(0, "dark part of a room", "stone placeholder")
    for new_i, old_name in [
        (1, "vertical wall"), (2, "horizontal wall"), (3, "top left corner wall"),
        (4, "top right corner wall"), (5, "bottom left corner wall"),
        (6, "bottom right corner wall"), (7, "cross wall"), (8, "tuwall"),
        (9, "tdwall"), (10, "tlwall"), (11, "trwall"),
    ]:
        put(new_i, old_name, "renamed")

    # 12..20 identical names (no door .. dark part of a room)
    for new_i in range(12, 21):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]

    put(21, "floor of a room", "engraving in a room: reuse room floor")
    put(22, "corridor", "renamed position")
    put(23, "lit corridor", "renamed position")
    put(24, "corridor", "engraving in a corridor: reuse corridor")
    put(25, "staircase up", "shifted")
    put(26, "staircase down", "shifted")
    put(27, "ladder up", "shifted")
    put(28, "ladder down", "shifted")
    # 29..32 branch stairs/ladders: 5.0-only; reuse normal counterparts
    put(29, "staircase up", "branch variant")
    put(30, "staircase down", "branch variant")
    put(31, "ladder up", "branch variant")
    put(32, "ladder down", "branch variant")
    # 33..37 altars (5.0 splits altar into 5 tiles); old sheet has 1 'altar'
    for new_i in range(33, 38):
        put(new_i, "altar", "altar variants")
    # 38..44 same names (grave, throne, sink, fountain, pool, ice, molten lava)
    for new_i in range(38, 45):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]
    put(45, "molten lava", "wall of lava: reuse lava")
    # 46..75 identical names (drawbridges .. vibrating square)
    for new_i in range(46, 76):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]
    # 76..77 trapped door / trapped chest: 5.0-only; reuse magic trap art
    put(76, "magic trap", "trapped door")
    put(77, "magic trap", "trapped chest")
    # 78..109 missile/fire/frost/sleep/death/lightning/poison/acid zaps
    # NOTE: the number in the 5.0 name is 1-based; the old "zap N" glyphs are
    # 0-based (abstype), hence the -1.
    zap_re = re.compile(r"^([\w ]+?) zap (\d) (\d)$")
    for new_i in range(78, 110):
        m = zap_re.match(new_names[new_i])
        if not m:
            notes.append(f"other[{new_i}] {new_names[new_i]!r} UNPARSED zap")
            continue
        t = ZAP_TYPE_NAMES[m.group(1)]
        assert t == int(m.group(2)) - 1, f"zap type mismatch {new_names[new_i]}"
        put(new_i, f"zap {t} {m.group(3)}", "renamed zap")
    # 110..119 identical names (dig beam .. valid position)
    for new_i in range(110, 120):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]
    # 120..127 swallow identical
    for new_i in range(120, 128):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]
    # 128..190 explosions: 3x3 grid per type, renamed
    for new_i in range(128, 191):
        m = re.match(r"^explosion (\w+) (\w+ \w+)$", new_names[new_i])
        if not m or m.group(1) not in EXPLOSION_TYPES:
            notes.append(f"other[{new_i}] {new_names[new_i]!r} UNPARSED")
            continue
        tidx = EXPLOSION_TYPES.index(m.group(1))
        pos = EXPLOSION_POSITIONS.index(m.group(2))
        # dark explosions use bare positional names in 3.6.7 (prefixed with
        # "explosion"), with British "centre" spelling for top-centre only
        if tidx == 0:
            old_exp = f"explosion {m.group(2).replace('center', 'centre')}"
            if old_exp not in old_index:
                old_exp = f"explosion {m.group(2)}"
            put(new_i, old_exp, "dark explosion")
        else:
            # other types use 'explosion <type> <0..8>' row-major
            put(new_i, f"explosion {m.group(1)} {pos}", "renamed explosion")
    # 191..196 warnings
    for new_i in range(191, 197):
        if new_names[new_i] in old_index:
            mapping[new_i] = old_index[new_names[new_i]]
    # 197 unexplored, 198 nothing: 5.0-only -> blank (leave unmapped)
    notes.append("other[197] 'unexplored' and other[198] 'nothing' left blank (5.0-only)")
    # 199..242 substitute wall sets: 11 tiles each, same order as old 'sub X walls 0..10'
    wall_sets = {199: "mine", 210: "gehennom", 221: "knox", 232: "sokoban"}
    for base, name in wall_sets.items():
        for k in range(11):
            put(base + k, f"sub {name} walls {k}", "renamed substitute set")
    return mapping, notes


# ------------------------------------------------------------------ output --
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--old-tree", default="/tmp/nh367/nethack",
                    help="NetHack 3.6.7 tree (git worktree)")
    ap.add_argument("--new-tree",
                    default=os.path.join(os.path.dirname(__file__), "..", "nethack"),
                    help="vendored NetHack 5.0 tree")
    ap.add_argument("-o", "--output", default=None)
    args = ap.parse_args()

    old = load_regions(args.old_tree)
    new = load_regions(args.new_tree)

    old_bases, _ = region_bases({k: len(v) for k, v in old.items()}, OLD_REGIONS)
    new_bases, gen_base = region_bases({k: len(v) for k, v in new.items()}, NEW_REGIONS)
    total = gen_base + 788  # 788 = last generated tileidx (2302 = gen_base+787)

    mon_map, mon_un = map_monsters(old["monsters"], new["monsters"])
    obj_map, obj_un = map_objects(old["objects"], new["objects"])
    oth_map, oth_notes = map_other(old["other"], new["other"])

    # region-relative -> absolute 5.0 tileidx
    remap = {}
    for rel, m in (("monsters", mon_map), ("objects", obj_map), ("other", oth_map)):
        base = new_bases[rel]
        for new_i, old_i in m.items():
            remap[base + new_i] = old_bases[rel] + old_i

    # generated region: statues/piletops/bodies -> old 'statue' tile (objects[451])
    statue_tile = old["objects"].index("statue") + old_bases["objects"]

    print(f"/* tileidx coverage: monsters {len(mon_map)}/{len(new['monsters'])}, "
          f"objects {len(obj_map)}/{len(new['objects'])}, "
          f"other {len(oth_map)}/{len(new['other'])} */", file=sys.stderr)
    if mon_un:
        print("unmatched monsters:", mon_un, file=sys.stderr)
    if obj_un:
        print("unmatched objects:", obj_un, file=sys.stderr)
    unmapped_other = [i for i in range(len(new["other"])) if i not in oth_map]
    if unmapped_other:
        print("unmapped other:", [(i, new["other"][i]) for i in unmapped_other],
              file=sys.stderr)
    for n in oth_notes:
        if "MISSING" in n or "NO MATCH" in n or "UNPARSED" in n:
            print("NOTE:", n, file=sys.stderr)

    out = []
    w = out.append
    w("//")
    w("//  TileRemap.h")
    w("//  iNetHack — GENERATED FILE: do not edit by hand.")
    w("//")
    w("//  Regenerate with:  python3 tools/generate_tile_remap.py -o Classes/TileRemap.h")
    w("//")
    w("//  Maps NetHack 5.0 tileidx values (glyphmap[].tileidx) to tile positions")
    w("//  in the legacy 3.6.7-era tileset PNG sheets shipped in Tilesets/.")
    w("//  Unmapped entries are -1 (render a blank tile).")
    w("//")
    w("#ifndef TILE_REMAP_H")
    w("#define TILE_REMAP_H")
    w("")
    w(f"#define TILE_REMAP_SIZE {total}")
    w(f"#define TILE_REMAP_GENERATED {statue_tile} /* old 'statue' object tile */")
    w("")
    w("static const short tile_remap[TILE_REMAP_SIZE] = {")
    row = []
    for t in range(total):
        if t >= gen_base:
            v = statue_tile
        else:
            v = remap.get(t, -1)
        row.append(f"{v},")
        if len(row) == 12:
            w("    " + " ".join(row))
            row = []
    if row:
        w("    " + " ".join(row))
    w("};")
    w("")
    w("#endif /* TILE_REMAP_H */")
    w("")

    text = "\n".join(out)
    if args.output:
        with open(args.output, "w") as f:
            f.write(text)
        print(f"wrote {args.output}", file=sys.stderr)
    else:
        print(text)


if __name__ == "__main__":
    main()
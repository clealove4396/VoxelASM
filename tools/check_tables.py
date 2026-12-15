#!/usr/bin/env python3
"""check_tables.py - static size/consistency checks for the block/item tables.

The M57 review found the classic duplicated-length bug: `census[]` was declared
with 14 entries while world_census cleared/counted 16, so block ids 14 and 15
counted into the next globals (`written`, `saveSelBlock`).  Block ids 14/15 were
added in ~20 places; the declaration was the one place missed and the selftest
still passed because both census snapshots happened to agree.  The M61 review
then showed the sibling declaration `censusA` was not checked either.

This script is the cheap build-time guard for that class of drift: it reads the
sources as text, strips `;` comments (so checks are about instructions and data,
not prose) and cross-checks declarations, the loops that write them, and the
bounds that guard them.  It is intentionally static (no assembly).

Run from the repo root or pass another root as argv[1]:
    python tools\\check_tables.py
Exit code 0 = all checks passed; 1 = at least one mismatch (printed).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if len(sys.argv) > 1:
    ROOT = os.path.abspath(sys.argv[1])

# ---- the contract these checks enforce (keep in one place) -----------------
BLOCK_MAX = 15          # block ids 0..15
ITEM_MAX = 22           # item ids 16..22 (blocks and items share the id space)
MAX_ID = 22
FIRST_ITEM = 16
CENSUS_N = BLOCK_MAX + 1
TILE_N = 24             # tiles 0..23
ID_N = MAX_ID + 1       # rows in tileIndex / blockDef / blockNames

fails = []
notes = []


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return strip(f.read())


def strip(text):
    """Drop ';' comments line by line; checks then never depend on prose."""
    return "\n".join(line.split(";")[0].rstrip() for line in text.splitlines())


def check(cond, name, detail=""):
    if cond:
        notes.append("OK   " + name)
    else:
        fails.append("FAIL " + name + ((" - " + detail) if detail else ""))


def section(text, start, end):
    """The lines between a label matching `start` and the next `end`."""
    m = re.search(start, text, re.M)
    if not m:
        return None
    rest = text[m.end():]
    m2 = re.search(end, rest, re.M)
    return rest[: m2.start()] if m2 else rest


def bound_in(text, label, reg, want, what, end=r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:"):
    """In the function starting at `label`, the first `cmp reg, N` equals `want`."""
    body = section(text, r"^" + label + r":", end)
    if body is None:
        check(False, what + " label found")
        return
    m = re.search(r"cmp\s+" + reg + r",\s*(\d+)", body)
    check(m is not None and int(m.group(1)) == want,
          f"{what} bound is {want}",
          "found: " + (m.group(0).strip() if m else "no cmp " + reg))


def bound_has(text, label, reg, want, what, end=r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:"):
    """In the function starting at `label`, some `cmp reg, N` equals `want`."""
    body = section(text, r"^" + label + r":", end)
    if body is None:
        check(False, what + " label found")
        return
    vals = re.findall(r"cmp\s+" + reg + r",\s*(\d+)", body)
    check(str(want) in vals,
          f"{what} bound is {want}",
          "found: " + repr(vals))


def ints_in(s):
    return [int(x) for x in re.findall(r"-?\d+", s)]


world = read("src/world.asm")
main = read("src/main.asm")
entity = read("src/entity.asm")
player = read("src/player.asm")
net = read("src/net.asm")

# ============================================================================
# census storage: declaration vs clear/count loops vs copy loops vs snapshots
# ============================================================================
m = re.search(r"^census times (\d+) dd 0", world, re.M)
check(m is not None and int(m.group(1)) == CENSUS_N,
      f"census[] declared with {CENSUS_N} entries",
      "found: " + (m.group(0) if m else "no 'census times N dd 0'"))

wc = section(world, r"^world_census:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
if wc is None:
    check(False, "world_census label found")
else:
    m = re.search(r"mov\s+ecx,\s*(\d+)", wc)
    check(m is not None and int(m.group(1)) == CENSUS_N,
          f"world_census clears {CENSUS_N} counters",
          "found: " + (m.group(0).strip() if m else "no mov ecx"))
    m = re.search(r"cmp\s+eax,\s*(\d+)", wc)
    check(m is not None and int(m.group(1)) == BLOCK_MAX,
          f"world_census counts ids <= {BLOCK_MAX}",
          "found: " + (m.group(0).strip() if m else "no cmp eax bound"))

m = re.search(r"^censusA times (\d+) resd 1", main, re.M)
check(m is not None and int(m.group(1)) == CENSUS_N,
      f"censusA[] declared with {CENSUS_N} entries",
      "found: " + (m.group(0) if m else "no 'censusA times N resd 1'"))

copies = re.findall(r"lea\s+rdi,\s*\[censusA\]\s*\n\s*mov\s+ecx,\s*(\d+)", main)
check(copies == [str(CENSUS_N)] * 2,
      f"both censusA snapshots copy {CENSUS_N} entries",
      "found: " + repr(copies))

# ============================================================================
# world.asm: block bounds, tables and the tileBase bound
# ============================================================================
bound_in(world, "world_set_block", "r9d", BLOCK_MAX, "world_set_block")
bound_in(world, "emit_quad", "eax", BLOCK_MAX, "emit_quad")
bound_in(world, "world_load", "ebx", BLOCK_MAX, "world_load RLE clamp")

wl = section(world, r"^world_load:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
if wl is None:
    check(False, "world_load label found")
else:
    sel = re.findall(r"cmp\s+eax,\s*(\d+)", wl)
    check(sel.count(str(BLOCK_MAX)) >= 2,
          f"world_load clamps selected/bag block ids to {BLOCK_MAX}",
          "found: " + repr(sel))
    check(str(MAX_ID) in sel,
          f"world_load clamps bag/item ids to {MAX_ID}",
          "found: " + repr(sel))

# tileBase: TILE_N entries, bound must be TILE_N * 4 (world_make_atlas)
tb = section(world, r"^tileBase:", r"^tileIndex:")
if tb is None:
    check(False, "tileBase label found")
else:
    entries = [l for l in tb.splitlines() if re.match(r"\s*db\s+[\d,\s]+$", l)]
    check(len(entries) == TILE_N, f"tileBase has {TILE_N} tile colours", f"found {len(entries)}")
bound_in(world, "world_make_atlas", "eax", TILE_N * 4, "tileBase fallback")

# tileIndex: ID_N rows of 16 bytes (two rows are split: grass and log use a
# top/bottom/side layout, so expand every `times N db` / `db a,b,...` to bytes)
ti = section(world, r"^tileIndex:", r"^blockDef:")
if ti is None:
    check(False, "tileIndex label found")
else:
    stream = []
    for line in ti.splitlines():
        m = re.match(r"\s*times\s+(\d+)\s+db\s+(\d+)\s*$", line)
        if m:
            stream.extend([int(m.group(2))] * int(m.group(1)))
            continue
        m = re.match(r"\s*db\s+([\d,\s]+)$", line)
        if m:
            stream.extend(ints_in(m.group(1)))
    rows = [stream[i:i + 16] for i in range(0, len(stream), 16)]
    check(len(stream) == ID_N * 16 and all(len(r) == 16 for r in rows),
          f"tileIndex has {ID_N} rows of 16 bytes",
          f"found {len(stream)} bytes = {len(rows)} rows")
    if len(rows) == ID_N:
        check(rows[14][0] == 22 and rows[15][0] == 23,
              "tileIndex rows 14/15 -> tiles 22/23",
              f"found {rows[14][0]}/{rows[15][0]}")
        check(rows[22][0] == 21, "tileIndex row 22 (leather tunic) -> tile 21",
              "found " + str(rows[22][0]))
        bad = [i for i, r in enumerate(rows) if max(r) >= TILE_N]
        check(not bad, "every tileIndex tile id is < 24", f"rows {bad}")

# blockDef: ID_N rows; blocks 1..5 and 8..15 are solid, 0/6/7 are not
bd = section(world, r"^blockDef:", r"^quarterUV|^oneF")
if bd is None:
    check(False, "blockDef label found")
else:
    rows = [ints_in(l) for l in bd.splitlines() if re.match(r"\s*db\s+[\d,\s]+$", l)]
    check(len(rows) == ID_N, f"blockDef has {ID_N} rows", f"found {len(rows)}")
    if len(rows) == ID_N:
        bad = [i for i, r in enumerate(rows) if len(r) != 4]
        check(not bad, "blockDef rows have 4 fields", f"rows {bad}")
        want_solid = {i: 1 for i in (1, 2, 3, 4, 5, 8, 9, 10, 11, 12, 13, 14, 15)}
        bad = [i for i in range(16) if (rows[i][0] & 0xFF) != want_solid.get(i, 0)]
        check(not bad, "blockDef solid flags match the block set", f"rows {bad}")
        bad = [i for i in range(16, ID_N) if any(rows[i][:3])]
        check(not bad, "item rows (16..22) are not solid/liquid/replaceable", f"rows {bad}")

# ============================================================================
# main.asm: inventory/recipe tables and command/place bounds
# ============================================================================
def define(text, name):
    m = re.search(r"^%define\s+" + name + r"\s+(\d+)", text, re.M)
    return int(m.group(1)) if m else None


inv_cells = define(main, "INVCELLS")
inv_grid = define(main, "INVGRID")
n_recipe = define(main, "NRECIPE")
check(inv_cells == BLOCK_MAX, f"INVCELLS is {BLOCK_MAX} (placeable blocks 1..15)", f"found {inv_cells}")
check(n_recipe is not None and n_recipe > 0, "NRECIPE defined")
check(inv_grid is not None and inv_grid >= inv_cells, "INVGRID covers INVCELLS")

m = re.search(r"^invItems\s+dd\s+([\d,\s]+)", main, re.M)
items = ints_in(m.group(1)) if m else []
check(items == list(range(1, BLOCK_MAX + 1)),
      f"invItems lists block ids 1..{BLOCK_MAX}", f"found {items}")

for arr in ("recipeIn", "recipeIn2", "recipeInN", "recipeIn2N",
            "recipeOut", "recipeOutN", "recipeNeedWb"):
    m = re.search(r"^" + arr + r"\s+dd\s+([\d,\s]+)", main, re.M)
    vals = ints_in(m.group(1)) if m else []
    check(m is not None and len(vals) == n_recipe,
          f"{arr} has NRECIPE={n_recipe} entries", f"found {len(vals)}")
    if arr in ("recipeIn", "recipeIn2", "recipeOut"):
        bad = [v for v in vals if v > MAX_ID]
        check(not bad, f"{arr} ids <= {MAX_ID}", f"found {bad}")
    if arr in ("recipeInN", "recipeIn2N", "recipeOutN"):
        bad = [v for v in vals if v < 1]
        check(not bad, f"{arr} counts >= 1", f"found {bad}")

# mineTable: one float hardness per block id 0..15
m = re.search(r"^mineTable\s+dd\s+([^;\n]+)", main, re.M)
mine = [t.strip() for t in m.group(1).split(",") if t.strip()] if m else []
check(len(mine) == CENSUS_N, f"mineTable has {CENSUS_N} entries", f"found {len(mine)}")

# blockNames: one pointer per id 0..22
bn = section(main, r"^blockNames:", r"^fontGlyphs:")
if bn is None:
    check(False, "blockNames label found")
else:
    ptrs = re.findall(r"\bsz[0-9A-Za-z_]+", bn)
    check(len(ptrs) == ID_N, f"blockNames has {ID_N} pointers", f"found {len(ptrs)}")

# hotbar name lookup: the cmp right before `jbe .hb_name_ok` is the table bound
m = re.search(r"cmp\s+eax,\s*(\d+)\s*\n\s*jbe\s+\.hb_name_ok", main)
check(m is not None and int(m.group(1)) == MAX_ID,
      f"hotbar name lookup bound is {MAX_ID}",
      "found: " + (m.group(0).splitlines()[0].strip() if m else "not found"))

# inventory footer: items are named through blockNames only for ids < 16
m = re.search(r"cmp\s+eax,\s*(\d+)\s*\n\s*jae\s+\.di_foot_skip", main)
check(m is not None and int(m.group(1)) == FIRST_ITEM,
      f"inventory footer name bound is {FIRST_ITEM}",
      "found: " + (m.group(0).splitlines()[0].strip() if m else "not found"))

bound_has(main, "place_selected", r"dword\s+\[selBlock\]", BLOCK_MAX, "place_selected block")
ce = section(main, r"^chat_exec:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
if ce is None:
    check(False, "chat_exec label found")
else:
    m = re.search(r"cmp\s+ebx,\s*(\d+)\s*\n\s*ja\s+\.ce_bad_block", ce)
    check(m is not None and int(m.group(1)) == BLOCK_MAX,
          f"/give block bound is {BLOCK_MAX}",
          "found: " + (m.group(0).splitlines()[0].strip() if m else "not found"))

# ============================================================================
# entity/player/net: cross-module block/item bounds; mob array vs probe snapshot
# ============================================================================
m = re.search(r"^%define\s+MAXMOBS\s+(\d+)", entity, re.M)
max_mobs = int(m.group(1)) if m else None
check(max_mobs is not None and max_mobs > 0, "MAXMOBS defined", f"found {max_mobs}")
m = re.search(r"probeZHp times (\d+) resd 1", main)
check(m is not None and int(m.group(1)) == max_mobs,
      f"probeZHp snapshot matches MAXMOBS={max_mobs}",
      "found: " + (m.group(0) if m else "no probeZHp declaration"))
bound_in(entity, "pig_solid_at", "eax", BLOCK_MAX + 1, "entity solid block")
bound_has(entity, "entity_load_from", "eax", MAX_ID, "entity item clamp")
m = re.search(r"^mobMax\s+dd\s+MAXMOBS", entity, re.M)
check(m is not None, "mobMax is MAXMOBS")

p_bounds = re.findall(r"cmp\s+eax,\s*(\d+)", player)
check(p_bounds.count(str(BLOCK_MAX + 1)) == 3,
      f"player has three block bounds of {BLOCK_MAX + 1}",
      "found: " + repr(p_bounds))
check(re.search(r"cmp\s+r9d,\s*" + str(BLOCK_MAX) + r"\b", net) is not None,
      f"net block bound is {BLOCK_MAX}")

# ============================================================================
# report
# ============================================================================
for n in notes:
    print(n)
for f in fails:
    print(f)
total = len(notes) + len(fails)
print(f"\n{total} checks: {len(notes)} OK, {len(fails)} FAIL", end="")
if fails:
    print(" -> table sizes are inconsistent")
    sys.exit(1)
print(" -> OK")

#!/usr/bin/env python3
"""check_tables.py - static size/consistency checks for the block/item tables.

The M57 review found the classic duplicated-length bug: `census[]` was declared
with 14 entries while world_census cleared/counted 16, so block ids 14 and 15
counted into the next globals (`written`, `saveSelBlock`).  Block ids 14/15 were
added in ~20 places; the declaration was the one place missed and the selftest
still passed because both census snapshots happened to agree.  The M61 review
then showed the sibling declaration `censusA` was not checked either.

M105 adds wool: a real block at shared id 23 (items keep ids 16..22).  Real
world blocks are therefore the sparse set {0..15, 23}; every "is this a block"
bound is checked as a pair (<=15 or ==23), so 16..22 and 24+ stay rejected.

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
import ast

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if len(sys.argv) > 1:
    ROOT = os.path.abspath(sys.argv[1])

# ---- the contract these checks enforce (keep in one place) -----------------
BLOCK_MAX = 15          # contiguous legacy block ids 0..15
WOOL_ID = 23            # M105: real block at shared id 23
ITEM_MAX = 22           # item ids 16..22 (never world blocks)
MAX_ID = 23             # shared ids 0..23
FIRST_ITEM = 16
CENSUS_N = MAX_ID + 1   # 24 counters indexed by id
TILE_N = 25             # tiles 0..24 (tile 24 = wool)
ID_N = MAX_ID + 1       # 24 rows in tileIndex / blockDef / blockNames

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


def has_sparse_bound(body, reg):
    """Verify the real instruction pair/direction for the sparse set {0..15, 23}.

    Accepted shapes (comments already stripped, blank lines ignored):
      A) cmp REG,15 / jbe L_OK / cmp REG,B_WOOL|23 / jne L_REJ / L_OK:
         (<=15 jumps to OK; !=23 jumps to the reject path; otherwise fallthrough OK)
      B) cmp REG,15 / jbe L_OK / cmp REG,B_WOOL|23 / je L_OK / xor REG,REG / ... / L_OK:
         (<=15 and ==23 both jump to OK; the fallthrough rejects by zeroing REG)

    Reversed/other condition codes (ja, jb, jae, je on the 15 cmp, jne to L_OK,
    etc.) or mismatched targets do not match.
    """
    if body is None:
        return False
    lines = [ln.strip() for ln in body.splitlines() if ln.strip()]
    r = re.escape(reg)
    cmp15 = re.compile(rf"cmp\s+{r}\s*,\s*{BLOCK_MAX}\b")
    cmpw = re.compile(rf"cmp\s+{r}\s*,\s*(?:B_WOOL|{WOOL_ID})\b")
    jok = re.compile(r"jbe\s+([A-Za-z_.$][\w.$]*)")
    j2 = re.compile(r"(je|jne)\s+([A-Za-z_.$][\w.$]*)")
    xorr = re.compile(rf"xor\s+{r}\s*,\s*{r}\b")
    for i in range(len(lines) - 4):
        if not cmp15.fullmatch(lines[i]):
            continue
        m1 = jok.fullmatch(lines[i + 1])
        if not m1:
            continue
        ok_label = m1.group(1)
        if not cmpw.fullmatch(lines[i + 2]):
            continue
        m2 = j2.fullmatch(lines[i + 3])
        if not m2:
            continue
        op, tgt = m2.group(1), m2.group(2)
        if op == "jne":
            if tgt != ok_label and i + 4 < len(lines) and lines[i + 4] == ok_label + ":":
                return True
        elif tgt == ok_label:
            reject = []
            j = i + 4
            while j < len(lines) and lines[j] != ok_label + ":":
                reject.append(lines[j])
                j += 1
            if j < len(lines) and any(xorr.fullmatch(x) for x in reject):
                return True
    return False


def py_calls_tile(src, func_name, tile):
    """True when parsed Python code really calls func_name(data, <tile int>, ...).
    ast.parse ignores comments and docstrings, so prose like 'tile 24' cannot pass."""
    try:
        tree = ast.parse(src)
    except SyntaxError:
        return False
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call) or not isinstance(node.func, ast.Name):
            continue
        if node.func.id != func_name or len(node.args) < 2:
            continue
        a0, a1 = node.args[0], node.args[1]
        if (isinstance(a0, ast.Name) and a0.id == "data"
                and isinstance(a1, ast.Constant) and type(a1.value) is int
                and a1.value == tile):
            return True
    return False


def ints_in(s):
    return [int(x) for x in re.findall(r"-?\d+", s)]


world = read("src/world.asm")
main = read("src/main.asm")
entity = read("src/entity.asm")
player = read("src/player.asm")
net = read("src/net.asm")
particles = read("src/particles.asm")
with open(os.path.join(ROOT, "tools/make_item_tiles.py"), encoding="utf-8") as f:
    mine_tiles_src = f.read()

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
    check(m is not None and int(m.group(1)) == MAX_ID,
          f"world_census counts ids <= {MAX_ID}",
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
wsb = section(world, r"^world_set_block:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(has_sparse_bound(wsb, "r9d"),
      "world_set_block accepts blocks 0..15 and wool 23 (rejects 16..22, 24+)")
eq = section(world, r"^emit_quad:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(has_sparse_bound(eq, "eax"),
      "emit_quad tile lookup accepts blocks 0..15 and wool 23")

wl = section(world, r"^world_load:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
if wl is None:
    check(False, "world_load label found")
else:
    check(re.search(r"cmp\s+ebx,\s*15\b", wl) is not None
          and re.search(r"cmp\s+ebx,\s*B_WOOL\b", wl) is not None,
          "world_load RLE clamp accepts blocks 0..15 and wool 23")
    sel = re.findall(r"cmp\s+eax,\s*(\d+)", wl)
    sel_new = re.findall(r"cmp\s+eax,\s*(?:(\d+)|(B_WOOL))\b", wl)
    n_new = sum(1 for a, b in sel_new if a == str(MAX_ID) or b == "B_WOOL")
    check(n_new >= 2,
          f"world_load clamps selection and bag ids to {MAX_ID}",
          "found: " + repr(sel))
    # the old-save MCASM3/4 item remap must still be there (historical ids 12..15)
    check(sel.count(str(BLOCK_MAX)) >= 2,
          "world_load keeps the old-id remap bound 12..15",
          "found: " + repr(sel))

# tileBase: TILE_N entries, bound must be TILE_N * 4 (world_make_atlas)
tb_world = world.replace("B_WOOL", str(WOOL_ID))
tb = section(tb_world, r"^tileBase:", r"^tileIndex:")
if tb is None:
    check(False, "tileBase label found")
else:
    entries = [l for l in tb.splitlines() if re.match(r"\s*db\s+[\d,\s]+$", l)]
    check(len(entries) == TILE_N, f"tileBase has {TILE_N} tile colours", f"found {len(entries)}")
bound_in(tb_world, "world_make_atlas", "eax", TILE_N * 4, "tileBase fallback")

# tileIndex: ID_N rows of 16 bytes (two rows are split: grass and log use a
# top/bottom/side layout, so expand every `times N db` / `db a,b,...` to bytes)
ti = section(tb_world, r"^tileIndex:", r"^blockDef:")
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
        check(rows[23][0] == 24, "tileIndex row 23 (wool) -> tile 24",
              "found " + str(rows[23][0]))
        bad = [i for i, r in enumerate(rows) if max(r) >= TILE_N]
        check(not bad, f"every tileIndex tile id is < {TILE_N}", f"rows {bad}")

# blockDef: ID_N rows; blocks 1..5, 8..15 and wool 23 are solid, 0/6/7 are not
bd_world = world.replace("B_WOOL", str(WOOL_ID))
bd = section(bd_world, r"^blockDef:", r"^quarterUV|^oneF")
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
        bad = [i for i in range(16, WOOL_ID) if any(rows[i][:3])]
        check(not bad, "item rows (16..22) are not solid/liquid/replaceable", f"rows {bad}")
        check(rows[WOOL_ID] == [1, 0, 0, 255],
              "blockDef row 23 is solid, opaque, non-replaceable wool",
              f"found {rows[WOOL_ID]}")

# ============================================================================
# main.asm: inventory/recipe tables and command/place bounds
# ============================================================================
def define(text, name):
    m = re.search(r"^%define\s+" + name + r"\s+(\d+)", text, re.M)
    return int(m.group(1)) if m else None


inv_cells = define(main, "INVCELLS")
inv_grid = define(main, "INVGRID")
n_recipe = define(main, "NRECIPE")
check(inv_cells == 16, "INVCELLS is 16 (blocks 1..15 + wool 23 fill 4x4)", f"found {inv_cells}")
check(n_recipe is not None and n_recipe > 0, "NRECIPE defined")
check(inv_grid is not None and inv_grid >= inv_cells and inv_grid == 16,
      "INVGRID is 16 and covers INVCELLS", f"found {inv_grid}")

m = re.search(r"^invItems\s+dd\s+([\d,\s]+)", main, re.M)
items = ints_in(m.group(1)) if m else []
check(items == list(range(1, 16)) + [WOOL_ID],
      "invItems lists blocks 1..15 and wool 23", f"found {items}")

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

# mineTable: one float hardness per shared id 0..23
m = re.search(r"^mineTable\s+dd\s+([^;\n]+(?:\n\s+dd\s+[^;\n]+)?)", main, re.M)
if m:
    mine_src = re.sub(r"\bdd\b", ",", m.group(1))
    mine = [t.strip() for t in mine_src.split(",") if t.strip()]
else:
    mine = []
check(len(mine) == CENSUS_N, f"mineTable has {CENSUS_N} entries", f"found {len(mine)}")
if len(mine) == CENSUS_N:
    check(float(mine[WOOL_ID]) > 0.0, "mineTable[23] (wool) has a positive hand time",
          "found " + mine[WOOL_ID])

# blockNames: one pointer per id 0..23, with WOOL at 23
bn = section(main, r"^blockNames:", r"^fontGlyphs:")
if bn is None:
    check(False, "blockNames label found")
else:
    ptrs = re.findall(r"\bsz[0-9A-Za-z_]+", bn)
    check(len(ptrs) == ID_N, f"blockNames has {ID_N} pointers", f"found {len(ptrs)}")
    check(len(ptrs) == ID_N and ptrs[WOOL_ID] == "szBlkWool",
          "blockNames[23] is szBlkWool (WOOL)",
          "found " + (ptrs[WOOL_ID] if len(ptrs) > WOOL_ID else "missing"))

# hotbar name lookup: the cmp right before `jbe .hb_name_ok` is the table bound
m = re.search(r"cmp\s+eax,\s*(\d+)\s*\n\s*jbe\s+\.hb_name_ok", main)
check(m is not None and int(m.group(1)) == MAX_ID,
      f"hotbar name lookup bound is {MAX_ID}",
      "found: " + (m.group(0).splitlines()[0].strip() if m else "not found"))

# inventory footer: names blocks 0..15 and wool 23, skips item ids 16..22
m = re.search(
    r"cmp\s+eax,\s*23\s*\n\s*ja\s+\.di_foot_skip\s*\n\s*cmp\s+eax,\s*16\s*\n\s*jb\s+\.di_foot_show"
    r"\s*\n\s*cmp\s+eax,\s*B_WOOL\s*\n\s*jne\s+\.di_foot_skip",
    main)
check(m is not None,
      "inventory footer shows names for blocks 0..15 and wool 23, skips items 16..22")

ps = section(main, r"^place_selected:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(ps is not None
      and re.search(r"cmp\s+dword\s+\[selBlock\],\s*15\b", ps) is not None
      and re.search(r"cmp\s+dword\s+\[selBlock\],\s*B_WOOL\b", ps) is not None,
      "place_selected accepts blocks 1..15 and wool 23")
ce = section(main, r"^chat_exec:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
if ce is None:
    check(False, "chat_exec label found")
else:
    give_src = ce.replace("\r", "")
    give_parse = re.search(
        r"lea\s+rcx,\s*\[r12\+5\][^\n]*\n"
        r"\s*mov\s+edx,\s*1\s*\n"
        r"\s*mov\s+r8d,\s*B_WOOL\s*\n"
        r"\s*xor\s+r9d,\s*r9d\s*\n"
        r"\s*call\s+chat_arg_uint\s*\n"
        r"\s*jc\s+\.ce_bad_block\s*\n"
        r"\s*mov\s+ebx,\s*eax\s*\n"
        r"\s*mov\s+edx,\s*1\s*\n"
        r"\s*mov\s+r8d,\s*GIVEMAX\s*\n"
        r"\s*mov\s+r9d,\s*1\s*\n"
        r"\s*call\s+chat_arg_uint\s*\n"
        r"\s*jnc\s+\.ce_give_count_ok",
        give_src)
    give_sparse = re.search(r"cmp\s+ebx,\s*(?:15|16|22)\b", give_src) is not None
    check(give_parse is not None and not give_sparse,
          "/give accepts every item/block id 1..23 (range max B_WOOL, no sparse 16..22 reject; count 1..GIVEMAX)")

# ============================================================================
# entity/player/net/particles: cross-module block/item bounds; mob arrays
# ============================================================================
m = re.search(r"^%define\s+MAXMOBS\s+(\d+)", entity, re.M)
max_mobs = int(m.group(1)) if m else None
check(max_mobs == 16, "MAXMOBS is 16 (12 start + 4 night zombies)", f"found {max_mobs}")
m = re.search(r"probeZHp times (\d+) resd 1", main)
check(m is not None and int(m.group(1)) == max_mobs,
      f"probeZHp snapshot matches MAXMOBS={max_mobs}",
      "found: " + (m.group(0) if m else "no probeZHp declaration"))
psa = section(entity, r"^pig_solid_at:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(has_sparse_bound(psa, "eax"),
      "pig_solid_at accepts blocks 0..15 and wool 23")
el = section(entity, r"^entity_load_from:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(el is not None and re.search(r"cmp\s+eax,\s*23\b", el) is not None,
      "entity_load_from clamps dropped item ids to 23")
m = re.search(r"^mobMax\s+dd\s+MAXMOBS", entity, re.M)
check(m is not None, "mobMax is MAXMOBS")

check(len(re.findall(r"cmp\s+eax,\s*B_WOOL\b", player)) == 3,
      "player has three sparse block bounds (0..15 or wool 23)",
      "found: " + repr(re.findall(r"cmp\s+eax,\s*(?:15|B_WOOL)\b", player)))
check(len(re.findall(r"cmp\s+eax,\s*15\b", player)) == 3,
      "player checks legacy block bound 15 three times",
      "found: " + repr(re.findall(r"cmp\s+eax,\s*(?:15|B_WOOL)\b", player)))
na = section(net, r"^net_apply_block:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(has_sparse_bound(na, "r9d"),
      "net_apply_block accepts blocks 0..15 and wool 23")

# M105: wool tile 24 exists in the atlas painter (opaque 16x16 tile) and the
# particle colour table covers ids 0..23.
check(py_calls_tile(mine_tiles_src, "clear", 24)
      and py_calls_tile(mine_tiles_src, "put", 24),
      "make_item_tiles.py paints wool tile 24 (real clear/put calls on data)")
pc = section(particles, r"^p_spawn:", r"^; -{6,}|^[A-Za-z_][A-Za-z0-9_]*:")
check(pc is not None and re.search(r"cmp\s+r14d,\s*23\b", pc) is not None,
      "particle colour table covers ids 0..23")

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

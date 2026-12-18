"""make_item_tiles.py - draw the item icons into the baked atlas.

Sticks and tools are not blocks, so there is no 1.7.10 PNG for them. The atlas
has 64 tiles in an 8x8 grid and only 12 are used by blocks, so tiles 12..24
are painted procedurally: stick, picks, workbench, apple, stone bricks, leather,
porkchop, sandstone, the leather tunic, mossy cobblestone, chiseled sandstone
and (M105) tile 24: opaque cream/grey wool for block 23. Run after
make_atlas.ps1; a missing atlas is not an error (the game falls back to its
procedural atlas, which uses tileBase's wool colour for tile 24).

usage:  python tools/make_item_tiles.py [atlas.bin]
"""
import sys
from pathlib import Path

SIZE = 128
TILE = 16
GRID = 8


def put(px, tile, x, y, colour):
    if not (0 <= x < TILE and 0 <= y < TILE):
        return
    ox = (tile % GRID) * TILE
    oy = (tile // GRID) * TILE
    i = ((oy + y) * SIZE + ox + x) * 4
    px[i:i + 4] = bytes(colour)


def clear(px, tile):
    for y in range(TILE):
        for x in range(TILE):
            put(px, tile, x, y, (0, 0, 0, 0))


def main(argv):
    root = Path(__file__).resolve().parent.parent
    atlas = Path(argv[1]) if len(argv) > 1 else root / "assets" / "atlas.bin"
    if not atlas.exists():
        print(f"no atlas at {atlas}; item tiles skipped")
        return 0
    data = bytearray(atlas.read_bytes())
    if len(data) != SIZE * SIZE * 4:
        print(f"atlas is {len(data)} bytes, expected {SIZE * SIZE * 4}; skipped")
        return 1
    HANDLE = (150, 105, 55, 255)
    HANDLE_D = (120, 82, 42, 255)
    HEAD = (175, 142, 88, 255)
    HEAD_D = (150, 118, 70, 255)

    # 12: stick, a two-pixel diagonal
    clear(data, 12)
    for y in range(2, 14):
        x = 3 + round((y - 2) * 0.7)
        put(data, 12, x, y, HANDLE)
        put(data, 12, x + 1, y, HANDLE_D)

    # 13: wooden pick, handle along the same diagonal plus a head across the top
    clear(data, 13)
    for y in range(4, 15):
        x = 3 + round((y - 4) * 0.65)
        put(data, 13, x, y, HANDLE)
        put(data, 13, x + 1, y, HANDLE_D)
    for x in range(3, 13):
        yy = 3 - int(abs(x - 8) * 0.35)
        put(data, 13, x, yy, HEAD)
        put(data, 13, x, yy + 1, HEAD_D)

    # 15: workbench: a wooden table with a dark border and a 4x4 grid
    clear(data, 15)
    WOOD = (162, 130, 78, 255)
    WOOD_D = (118, 92, 52, 255)
    for y in range(TILE):
        for x in range(TILE):
            put(data, 15, x, y, WOOD)
    for i in range(TILE):
        put(data, 15, i, 0, WOOD_D)
        put(data, 15, i, TILE - 1, WOOD_D)
        put(data, 15, 0, i, WOOD_D)
        put(data, 15, TILE - 1, i, WOOD_D)
    for x in range(1, TILE - 1, 4):
        for y in range(1, TILE - 1):
            put(data, 15, x, y, WOOD_D)
    for y in range(1, TILE - 1, 4):
        for x in range(1, TILE - 1):
            put(data, 15, x, y, WOOD_D)

    # 14: stone pick, same handle with a grey head
    clear(data, 14)
    for y in range(4, 15):
        x = 3 + round((y - 4) * 0.65)
        put(data, 14, x, y, HANDLE)
        put(data, 14, x + 1, y, HANDLE_D)
    for x in range(3, 13):
        yy = 3 - int(abs(x - 8) * 0.35)
        put(data, 14, x, yy, (128, 128, 128, 255))
        put(data, 14, x, yy + 1, (98, 98, 98, 255))

    # 16: apple (M45): red body with a dark right/bottom shade, a highlight,
    # a brown stem and a green leaf; transparent around it like the tools.
    clear(data, 16)
    APPLE = (198, 40, 36, 255)
    APPLE_D = (146, 26, 28, 255)
    APPLE_L = (244, 132, 102, 255)
    STEM = (108, 72, 38, 255)
    LEAF = (62, 140, 58, 255)
    widths = {5: 3, 6: 4, 7: 5, 8: 5, 9: 5, 10: 5, 11: 5, 12: 4, 13: 3}
    for y, w in widths.items():
        for x in range(8 - w, 8 + w):
            c = APPLE
            if x >= 9 or y >= 11:
                c = APPLE_D
            put(data, 16, x, y, c)
    for y in range(6, 9):
        for x in range(5, 7):
            put(data, 16, x, y, APPLE_L)
    for y in range(2, 5):
        put(data, 16, 8, y, STEM)
    put(data, 16, 9, 3, LEAF)
    put(data, 16, 10, 3, LEAF)
    put(data, 16, 11, 4, LEAF)

    # 17: stone bricks (M49 block 12): grey bricks with dark mortar lines
    clear(data, 17)
    BRICK = (134, 134, 134, 255)
    BRICK_HI = (150, 150, 150, 255)
    MORTAR = (74, 74, 74, 255)
    for y in range(TILE):
        for x in range(TILE):
            put(data, 17, x, y, BRICK)
    for y in range(TILE):
        for x in range(TILE):
            if y % 4 == 0:
                put(data, 17, x, y, MORTAR)
            elif (y // 4) % 2 == 0:
                if x % 8 == 0:
                    put(data, 17, x, y, MORTAR)
            else:
                if x % 8 == 4:
                    put(data, 17, x, y, MORTAR)
    for y in range(1, TILE, 4):
        for x in range(1, TILE, 8):
            put(data, 17, x, y, BRICK_HI)

    # 18: leather (M51): a brown hide with a darker border and a pale crease
    clear(data, 18)
    HIDE = (150, 100, 55, 255)
    HIDE_D = (112, 74, 38, 255)
    HIDE_L = (186, 136, 86, 255)
    for y in range(3, 14):
        w = 5 if 4 <= y <= 12 else 4
        for x in range(8 - w, 8 + w):
            if (x in (8 - w, 8 + w - 1)) and (y in (3, 13)):
                continue
            put(data, 18, x, y, HIDE)
    for i in range(3, 13):
        put(data, 18, 3, i, HIDE_D)
        put(data, 18, 12, i, HIDE_D)
    for i in range(4, 12):
        put(data, 18, i, 2, HIDE_D)
        put(data, 18, i, 13, HIDE_D)
    put(data, 18, 6, 6, HIDE_L)
    put(data, 18, 7, 6, HIDE_L)
    put(data, 18, 8, 7, HIDE_L)
    put(data, 18, 9, 7, HIDE_L)

    # 19: porkchop (M51): pink meat with a pale fat rim and a bone nub
    clear(data, 19)
    MEAT = (228, 132, 132, 255)
    MEAT_D = (186, 96, 100, 255)
    FAT = (246, 214, 204, 255)
    BONE = (240, 236, 220, 255)
    for y in range(5, 13):
        for x in range(3, 13):
            if (x - 7.5) ** 2 / 26.0 + (y - 8.5) ** 2 / 12.0 <= 1.0:
                put(data, 19, x, y, MEAT)
    for y in range(6, 12):
        for x in range(4, 12):
            if (x - 7.5) ** 2 / 26.0 + (y - 8.5) ** 2 / 12.0 <= 1.0:
                if y >= 10 or x >= 10:
                    put(data, 19, x, y, MEAT_D)
    for x in range(5, 10):
        put(data, 19, x, 5, FAT)
    for x in range(6, 8):
        put(data, 19, x, 4, FAT)
    for x in range(11, 14):
        put(data, 19, x, 8, BONE)
        put(data, 19, x, 9, BONE)

    # 20: sandstone (M53): a pale sand-coloured block with darker strata
    # bands, a lighter top row and a few grain speckles
    clear(data, 20)
    SANDSTONE = (214, 196, 150, 255)
    SAND_D = (190, 170, 122, 255)
    SAND_L = (232, 218, 178, 255)
    for y in range(TILE):
        for x in range(TILE):
            put(data, 20, x, y, SANDSTONE)
    for x in range(TILE):
        put(data, 20, x, 0, SAND_L)
        put(data, 20, x, 5, SAND_D)
        put(data, 20, x, 6, SAND_D)
        put(data, 20, x, 10, SAND_D)
        put(data, 20, x, 14, SAND_D)
    for x in range(2, 14, 5):
        put(data, 20, x, 2, SAND_D)
        put(data, 20, x + 1, 8, SAND_D)
        put(data, 20, x, 12, SAND_L)
        put(data, 20, x + 1, 3, SAND_L)
    for i in range(TILE):
        put(data, 20, i, 0, SAND_L)
        put(data, 20, i, TILE - 1, SAND_D)

    # 21: leather tunic (M56): brown chestplate, shoulder straps, dark collar,
    # lighter chest panel and two lacing marks
    clear(data, 21)
    TUNIC = (150, 100, 55, 255)
    TUNIC_D = (112, 74, 38, 255)
    TUNIC_L = (186, 136, 86, 255)
    for y in range(5, 14):
        for x in range(4, 12):
            put(data, 21, x, y, TUNIC)
    for x in (2, 3, 4, 5, 10, 11, 12, 13):
        for y in (3, 4):
            put(data, 21, x, y, TUNIC)
    for x in range(6, 10):
        put(data, 21, x, 3, (0, 0, 0, 0))     # collar cut-out
        put(data, 21, x, 4, (0, 0, 0, 0))
    for y in range(5, 14):
        put(data, 21, 11, y, TUNIC_D)
    for x in range(4, 12):
        put(data, 21, x, 13, TUNIC_D)
    for y in range(5, 12):
        put(data, 21, 6, y, TUNIC_L)
        put(data, 21, 7, y, TUNIC_L)
    for y in (7, 9, 11):
        put(data, 21, 6, y, TUNIC_D)
        put(data, 21, 7, y, TUNIC_D)

    # 22: mossy cobblestone (M57): grey cobble stones with green moss patches
    clear(data, 22)
    COBBLE = (132, 132, 132, 255)
    COBBLE_D = (96, 96, 96, 255)
    MOSS = (92, 142, 70, 255)
    MOSS_D = (66, 108, 48, 255)
    for y in range(TILE):
        for x in range(TILE):
            c = COBBLE if (x + y) % 3 else COBBLE_D
            if ((x // 4) + (y // 4)) % 2:
                c = COBBLE_D if (x * 3 + y) % 5 < 2 else COBBLE
            put(data, 22, x, y, c)
    for (x, y) in ((1, 2), (2, 2), (3, 3), (4, 3), (5, 4), (4, 4), (5, 5),
                   (6, 6), (7, 6), (8, 7), (9, 7), (10, 8), (11, 8), (12, 9),
                   (2, 9), (3, 10), (4, 10), (3, 11), (10, 2), (11, 3), (12, 3),
                   (13, 4), (13, 11), (12, 12), (11, 12), (1, 13), (2, 13)):
        put(data, 22, x, y, MOSS)
    for (x, y) in ((2, 3), (4, 5), (7, 7), (11, 9), (3, 11), (12, 4), (11, 12), (2, 13)):
        put(data, 22, x, y, MOSS_D)
    for (x, y) in ((6, 1), (7, 1), (8, 1), (6, 2), (14, 7), (14, 8), (13, 8),
                   (0, 5), (0, 6), (1, 6)):
        put(data, 22, x, y, MOSS)

    # 23: chiseled sandstone (M57): paler sandstone with a carved border and a
    # diamond-and-cross motif in the middle
    clear(data, 23)
    SAND = (222, 206, 164, 255)
    SAND_D = (188, 168, 120, 255)
    SAND_L = (240, 228, 192, 255)
    for y in range(TILE):
        for x in range(TILE):
            put(data, 23, x, y, SAND)
    for i in range(TILE):
        put(data, 23, i, 0, SAND_D)
        put(data, 23, i, 1, SAND_L)
        put(data, 23, i, 14, SAND_D)
        put(data, 23, i, 15, SAND_D)
        put(data, 23, 0, i, SAND_D)
        put(data, 23, 1, i, SAND_L)
        put(data, 23, 14, i, SAND_D)
        put(data, 23, 15, i, SAND_D)
    for i in range(3, 13):
        put(data, 23, i, 3, SAND_D)
        put(data, 23, i, 12, SAND_D)
        put(data, 23, 3, i, SAND_D)
        put(data, 23, 12, i, SAND_D)
    for i in range(4):
        put(data, 23, 7 - i, 7 - i, SAND_D)
        put(data, 23, 8 + i, 7 - i, SAND_D)
        put(data, 23, 7 - i, 8 + i, SAND_D)
        put(data, 23, 8 + i, 8 + i, SAND_D)
    put(data, 23, 7, 7, SAND_L)
    put(data, 23, 8, 7, SAND_L)
    put(data, 23, 7, 8, SAND_L)
    put(data, 23, 8, 8, SAND_L)

    # 24: wool (M105 block 23): opaque cream base, pale grey horizontal fibres
    # and a soft lighter/darker fluffy border. Every pixel has alpha 255.
    clear(data, 24)
    WOOL = (226, 220, 205, 255)
    WOOL_L = (240, 235, 222, 255)
    WOOL_D = (196, 190, 176, 255)
    for y in range(TILE):
        for x in range(TILE):
            c = WOOL
            if y % 4 == 3:
                c = WOOL_D
            elif y % 4 == 0 and (x + y // 4) % 3 != 0:
                c = WOOL_L
            if (x * 5 + y * 3) % 17 == 0:
                c = WOOL_D
            if (x + y * 2) % 19 == 0:
                c = WOOL_L
            if x in (0, TILE - 1) or y in (0, TILE - 1):
                c = WOOL_D if (x + y) % 3 == 0 else WOOL_L
            put(data, 24, x, y, c)

    atlas.write_bytes(bytes(data))
    print(f"item tiles written into {atlas} (tiles 12..24: items, bricks, leather, porkchop, sandstone, tunic, mossy, chiseled, wool)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

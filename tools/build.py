#!/usr/bin/env python3
"""Builds build/end-of-the-world.a26 (4K) and build/names.txt. Uses the VCS Emulator's assembler."""
import math, pathlib, re, sys

HERE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE.parent / "vcs-emulator" / "tools"))
from asm import Assembler


def palette():
    """The emulator's NTSC colours (vcs/video.odin)."""
    out = []
    for i in range(128):
        hue, luma = i >> 3, i & 7
        y, u, v = .02 + luma * .13, 0, 0
        if hue:
            a = math.radians(180 - (hue - 1) * 26.2)
            y, u, v = .16 + luma * .105, .2 * math.cos(a), .2 * math.sin(a)
        elif not luma: y = 0
        out.append([min(1, max(0, c)) * 255 for c in (y + 1.14 * v, y - .395 * u - .581 * v, y + 2.032 * u)])
    return out


PALETTE = palette()
split = lambda rgb: (rgb >> 16, rgb >> 8 & 255, rgb & 255)
def nearest(want, among=range(128)):
    return 2 * min(among, key=lambda i: sum((a - b) ** 2 for a, b in zip(PALETTE[i], want)))
color = lambda rgb: nearest(split(rgb))
mix = lambda a, b, t: [x + (y - x) * t for x, y in zip(a, b)]

# The original's colours (src/web/web.odin and its sprites), as near as they come
FIELD = 0x90  # a dark blue, for 1a1c2c
WHITE, YELLOW, GREY, AMBER = color(0xf4f4f4), color(0xffec27), color(0x94b0c2), color(0xf4b41b)
INK = dict(S=0xffcd75, C=0x73eff7, T=0x257179, P=0xff77a8, U=0x7a3a78, O=0xffa300, B=0xb06a40, Y=0xffec27, W=0xf4f4f4, L=0x41a6f6)

# top line first: 8 pixels and the line's colour
ART = dict(
YOU="""
..####.. S
.######. S
.#.##.#. S
.######. S
..####.. S
.######. C
########
########
#.####.#
..####..
..####..
..#..#.. T
..#..#..
.##..##.""",
HUG="""
..####.. S
.######. S
.#.##.#. S
.######. S
..####.. S
..####.. P
########
########
########
..####..
..####..
..#..#.. U
..#..#..
.##..##.""",
DOG="""
........ B
.....#.# B
.....### O
.....#.#
#....###
#....###
########
#######.
######..
######..
######..
##..##..
##..##..
##..##.. B""",
CAKE="""
...##... Y
...##... W
...##...
.######. P
.######.
.######. S
.######.
.######.
.######. P
.######.
.######. S
.######.
.######.
######## W""",
SKY="""
...###.. Y
..##....
.##.....
.##...#.
##......
##...#..
##......
##......
##......
.##.....
.##....#
..##..##
...####.
........""",
CALL="""
.######. L
########
#......#
#......#
#.#..#.#
#.####.#
#.####.#
#..##..#
#......#
########
##.##.##
########
##.##.##
.######.""")
ITEMS = ["HUG", "DOG", "CAKE", "SKY", "CALL"]
# where the original has them, and the line of the field their middle is on; the cake is a line high, to leave time
# for the telephone
PLACES = dict(HUG=(170, 90, 79), DOG=(50, 60, 53), CAKE=(60, 150, 131), SKY=(200, 30, 27), CALL=(215, 170, 149))
HOLD = dict(HUG=1.5, DOG=1, CAKE=2, SKY=1, CALL=1.5)
COLORS = dict(HUG=0xff77a8, DOG=0xffa300, CAKE=0xffec27, SKY=0x29adff, CALL=0xe06a78)
FPS = 3579545 / 3 / 76 / 262
LINES = 168

FONT = {
    "0": "### #.# #.# #.# ###", "2": "### ..# ### #.. ###", " ": ". . . . .", ".": ". . . . #",
    "A": ".#. #.# ### #.# #.#", "B": "##. #.# ##. #.# ##.", "C": "### #.. #.. #.. ###", "D": "##. #.# #.# #.# ##.",
    "E": "### #.. ##. #.. ###", "F": "### #.. ##. #.. #..", "G": "### #.. #.# #.# ###", "H": "#.# #.# ### #.# #.#",
    "I": "# # # # #", "K": "#.# #.# ##. #.# #.#", "L": "#.. #.. #.. #.. ###", "M": "#...# ##.## #.#.# #...# #...#",
    "N": "#..# ##.# #.## #..# #..#", "O": "### #.# #.# #.# ###", "P": "### #.# ### #.. #..", "R": "##. #.# ##. #.# #.#",
    "S": "### #.. ### ..# ###", "T": "### .#. .#. .#. .#.", "U": "#.# #.# #.# #.# ###", "V": "#.# #.# #.# #.# .#.",
    "W": "#...# #...# #.#.# ##.## #...#", "Y": "#.# #.# .#. .#. .#."}

# words, colour, how many times each line of the letters is there, blank lines above
HEAD = [("THE END OF", WHITE, 2, 0), ("THE WORLD", WHITE, 2, 0), ("WAS NICE", YELLOW, 2, 0)]
CARD = [("THE END OF", WHITE, 1, 0), ("THE WORLD", WHITE, 1, 0), ("WAS NICE.", WHITE, 1, 0)]
NAMES = dict(HUG="HUG SOMEONE", DOG="PET THE DOG", CAKE="EAT THE CAKE", SKY="WATCH THE SKY", CALL="CALL MUM")
LINES_OF = dict(HUG=("THEY HUGGED", "YOU BACK."), DOG=("A VERY", "GOOD DOG."), CAKE=("THE CAKE WAS", "SO GOOD."),
                SKY=("THE SKY WAS", "LOVELY."), CALL=("MUM PICKED", "UP AT ONCE."))
NONE = ["YOU WATCHED", "IT COME AND", "THAT WAS", "NICE TOO."]

# frames, voice << 4 | volume, pitch: the original's three tunes, on one voice
def fall(voice, pitch, frames, loud, quiet):
    steps = loud - quiet + 1
    return [(max(1, round(frames / steps)) - 1, voice << 4 | v, pitch) for v in range(loud, quiet - 1, -1)]
SFX = dict(DONE=[(3, 0x46, 29), (3, 0x46, 23), (3, 0x46, 19)] + fall(4, 14, 10, 6, 2),
           METEOR=fall(8, 30, 30, 12, 9) + fall(8, 26, 30, 9, 6) + fall(8, 31, 30, 6, 1),
           EPILOGUE=fall(12, 19, 40, 7, 3) + fall(12, 15, 40, 7, 3) + fall(12, 12, 40, 7, 3) + fall(12, 9, 80, 7, 1))


def table(name, values):
    values = [v & 255 for v in values]
    return f"{name}:\n" + "".join("\t.byte " + ", ".join(map(str, values[i:i + 16])) + "\n" for i in range(0, len(values), 16))


def art(name):
    """bottom line first: pixels, colours, colours when done"""
    rows, ink = [], None
    for line in ART[name].strip().splitlines():
        bits, *new = line.split()
        ink = new[0] if new else ink
        rows.append((int(bits.replace("#", "1").replace(".", "0"), 2), INK[ink]))
    assert len(rows) == 14, name
    dim = [nearest(mix(split(0x1a1c2c), split(c), .5)) for _, c in rows]
    return [r[0] for r in rows][::-1], [color(r[1]) for r in rows][::-1], dim[::-1]


def words(text, times):
    """48 pixels wide, as six columns, each from the bottom line up"""
    for space in 2, 1:
        rows = ["", "", "", "", ""]
        for c in text:
            for r, bits in enumerate(FONT[c].split()): rows[r] += "." * space if c == " " else bits + "."
        width = len(rows[0]) - 1
        if width <= 48: break
    else: sys.exit(f"too wide: {text} is {width}")
    rows = [r[:width].rjust(width + (48 - width) // 2, ".").ljust(48, ".") for r in rows for _ in range(times)][::-1]
    return [int(r[c * 8:c * 8 + 8].replace("#", "1").replace(".", "0"), 2) for c in range(6) for r in rows]


def body():
    return ("\tlda (p0+2),y\n\tsta GRP1\n\tlda (p0+4),y\n\tsta GRP0\n\tlda (p0+6),y\n\tsta tmp\n\tlda (p0+8),y\n\ttax\n"
            "\tlda (p0+10),y\n\ttay\n\tlda tmp\n\tsta GRP1\n\tstx GRP0\n\tsty GRP1\n\tsta GRP0\n")


def word_kernels():
    """Two lines to a row of the picture, or one: 75 of the 76 cycles, so neither loop may cross a page."""
    first = "\tldy cnt\n\tlda (p0),y\n\tsta GRP0\n\tsta WSYNC\n"
    end = "\tdec cnt\n\tbpl {0}\n{0}_end:\n\tlda #0\n\tsta GRP0\n\tsta GRP1\n\tsta GRP0\n\trts\n"
    return "two:\n" + first + body() + first + body() + end.format("two") + "one:\n" + first + body() + end.format("one")


def wait(cycles):
    assert cycles >= 2 or not cycles, cycles
    if cycles >= 14 or cycles == 12: return "\tjsr nothing\n" + wait(cycles - 12)
    return "\tbit tmp\n" * (cycles % 2) + "\tnop\n" * ((cycles - 3 * (cycles % 2)) // 2)


count, EVEN = 0, []
def you(even=False):
    """What to show of you on the next line, in A and X: 32 cycles if even."""
    global count
    count += 1
    pad = wait(16) if even else ""
    if even: EVEN.append(count)
    return (f"\tdey\n\ttya\n\tsec\n\tsbc pbot\n\tcmp #14\n\tbcs out{count}\nfrom{count}:\n\ttax\n\tlda YOU_C,x\n\tsta tc\n\tlda YOU_G,x\n\tldx tc\n"
            f"\tbcc in{count}\nout{count}:\n\tlda #0\n{pad}in{count}:\n")


# the cycle in which player 1 is put in place, for each thing
STROBE = dict(HUG=57, DOG=31, CAKE=33, SKY=64, CALL=67)
def kernel(skips):
    """The field: LINES lines, counted down in Y. Each thing is put in place on the line above it."""
    show = "\tsta WSYNC\n\tsta GRP0\n\tstx COLUP0\n"
    blank = "\tlda #0\n\tsta GRP1\n"
    global count
    count, EVEN[:] = 0, []
    out, y = f"\tldy #{LINES}\n" + you(), LINES - 1
    def skip(n):  # that many bytes, in 3 cycles or so
        bytes = skips.get(n, 0)
        return "\tnop\n" * bytes if bytes < 3 else f"\tjmp over{n}\n" + "\t.byte 0\n" * (bytes - 3) + f"over{n}:\n"
    def gap(to, n=9):
        nonlocal y
        text = f"gap{to}:\n" + show + blank + skip(n) + you() + f"\tcpy #{to}\n\tbne gap{to}\n"
        y = to
        return text
    for n, item in enumerate(sorted(ITEMS, key=lambda i: PLACES[i][2])):
        top = LINES - 1 - (PLACES[item][2] - 7)
        low = top - 13
        if y > top + 1: out += gap(top + 1, n)
        assert y == top + 1, item
        at = STROBE[item]
        out += show + blank
        if at < 40: out += wait(at - 3 - 11) + "\tsta RESP1\n" + you(True)
        else: out += you(True) + wait(at - 3 - 43) + "\tsta RESP1\n"
        i = ITEMS.index(item)
        out += (f"item{i}:\n{show}\tlda {item}_G-{low},y\n\tsta GRP1\n\tlda (cp+{2 * i}),y\n\tsta COLUP1\n" + you() + f"\tcpy #{low - 2}\n\tbne item{i}\n"
                + f"bar{i}:\n{show}\tlda bars+{i}\n\tsta GRP1\n\tlda #PROGRESS\n\tsta COLUP1\n" + (skip(n + 1) if item == "CAKE" else "") + you() + f"\tcpy #{low - 4}\n\tbne bar{i}\n")
        y = low - 4
    return out + gap(255)


def main():
    rows, names = [], {}
    def add(name, some):
        names["ROW_" + name] = len(rows)
        rows.extend(some)
    add("HEAD_BIG", HEAD)
    add("HEAD", CARD)
    add("TITLE", [("YOU HAVE", GREY, 1, 5), ("20 SECONDS.", GREY, 1, 0), ("CAST", 0, 0, 7), ("PRESS FIRE", AMBER, 1, 8)])
    add("ENDINGS", [(t, color(COLORS[i]), 1, 0 if n else 4) for i in ITEMS for n, t in enumerate(LINES_OF[i])])
    add("NONE", [(t, WHITE, 1, 0 if n else 8) for n, t in enumerate(NONE)])
    add("AGAIN", [("PRESS FIRE", GREY, 1, 7)])
    add("NAMES", [(NAMES[i], color(COLORS[i]), 1, 0) for i in ITEMS] + [("HOLD FIRE", GREY, 1, 0)])

    # Pieces that may not cross a page, put where they fit.
    pieces, where = [], {}
    for text, _, times, _ in rows:
        key = f"{text}/{times}"
        if key in where: continue
        where[key] = f"W{len(where)}"
        if text == "CAST":  # the pictures of the field themselves, each with an empty line under it
            pieces.append((90, f"{where[key]}:\n" + "".join(f"\t.byte 0\n" + table(a + "_G", art(a)[0]) for a in ART)))
        else:
            data = words(text, times)
            pieces.append((len(data), table(where[key], data)))
    pieces.append((14, table("YOU_C", art("YOU")[1])))
    loose = ""
    lows = {i: LINES - 1 - (PLACES[i][2] - 7) - 13 for i in ITEMS}
    for i in ITEMS:
        _, c, d = art(i)
        loose += table(i + "_C", c) + table(i + "_D", d)
    for name, kind in ("COL", "C"), ("DIM", "D"):
        for half, sign in ("LOW", "<"), ("HIGH", ">"):
            loose += f"{name}_{half}:\n\t.byte " + ", ".join(f"{sign}({i}_{kind}-{lows[i]})" for i in ITEMS) + "\n"
    about = "ROW_LOW:\n" + "".join(f"\t.byte <({where[f'{t}/{n}']}+{5 * (5 * n or 15)})\n" for t, _, n, _ in rows)
    about += "ROW_HIGH:\n" + "".join(f"\t.byte >{where[f'{t}/{n}']}\n" for t, _, n, _ in rows)
    about += table("ROW_COLOR", [c or color(INK["O"]) for _, c, _, _ in rows]) + table("ROW_COLOR2", [c or color(INK["P"]) for _, c, _, _ in rows])
    about += table("ROW_TALL", [5 * n or 15 for _, _, n, _ in rows]) + table("ROW_GAP", [g for _, _, _, g in rows])
    pieces.append((6 * len(rows), about))  # in one page, for time
    title = [names["ROW_HEAD_BIG"] + i for i in range(3)] + [names["ROW_TITLE"] + i for i in range(4)] + [255]
    loose += table("TITLE_LIST", title)
    sounds = [0]
    for name, notes in SFX.items():
        names["SFX_" + name] = len(sounds)
        sounds += [b for note in notes for b in note] + [0]
    assert len(sounds) < 256
    loose += table("SFX", sounds)
    loose += table("ITEM_X", [PLACES[i][0] for i in ITEMS]) + table("ITEM_Y", [PLACES[i][1] for i in ITEMS])
    frames = [math.ceil(HOLD[i] * FPS) for i in ITEMS]
    loose += table("HOLD", frames) + table("FILL_STEP", [8 * 256 // f for f in frames])
    loose += table("BAR", [255 << 8 - i & 255 for i in range(9)])
    loose += table("REACH", [int(math.sqrt(112 ** 2 - d * d)) for d in range(113)])
    step = [round(36 / FPS * 65536), round(36 * math.sqrt(.5) / FPS * 65536)]
    loose += table("STEP_LOW", step) + table("STEP_HIGH", [s >> 8 for s in step]) + table("MOST", [236, 0, 0, 188])
    half = lambda n, first, bits: sum(1 << b for i, b in enumerate(bits) if first + i < n)
    loose += table("FILL0", [half(n, 0, range(4, 8)) for n in range(21)])
    loose += table("FILL1", [half(n, 4, range(7, -1, -1)) for n in range(21)]) + table("FILL2", [half(n, 12, range(8)) for n in range(21)])
    # The flash: the original's, 60% of the way to a warm white in a quarter of a second, then a slow fade
    flash = []
    length = math.ceil(1.5 * FPS)
    for f in range(length // 2 + 1):
        t = 2 * f / FPS
        a = .6 * (t / .25 if t < .25 else max(0, (1.5 - t) / 1.25))
        flash.append(FIELD if a < .06 else nearest(mix(split(0x1a1c2c), split(0xfff1e8), a), list(range(1, 8)) + list(range(16, 32))))
    loose += table("FLASH", flash)
    loose += table("TOPS", [23, 38, 53, 38, 23, 8, 6])

    names |= dict(RUN=math.ceil(20 * FPS), FLASH_FRAMES=length, TITLE_ROWS=len(title), FIELD=FIELD, BAR_COLOR=AMBER, PROGRESS=color(0x38b764))
    names |= {k: int(v) for k, v in (l.split() for l in open(HERE / "tools/fills.txt"))}
    source = "".join(f"{k} = {v}\n" for k, v in names.items()) + (HERE / "src/cart.asm").read_text()
    skips = {}

    def assemble(data, before=""):
        a = Assembler(source.replace(";KERNEL\n", kernel(skips)).replace(";WORDS\n", before + word_kernels()).replace(";DATA\n", data))
        try: return a, a.run()
        except ValueError as e: sys.exit(f"too big for 4K? {e}")
    # Once to see where the code ends, then again with the pieces in place. A branch to another page takes a cycle more,
    # which would move a thing 3 clocks when you are level with it: skip some bytes in the loop before, if so.
    a, _ = assemble("".join(p for _, p in pieces) + loose)
    page = lambda label: a.names[label] >> 8
    for n in range(5):
        at, out, into = (f"{part}{EVEN[n]}" for part in ("from", "out", "in"))
        if not page(at) == page(out) == page(into):
            skips[n] = -a.names[at] & 255
            a, _ = assemble("".join(p for _, p in pieces) + loose)
        if not page(at) == page(out) == page(into): sys.exit("a branch in the kernel crosses a page")
    before = ""
    if any(a.names[k] >> 8 != a.names[k + "_end"] >> 8 for k in ("two", "one")):
        before = f".org ${(a.names['two'] | 255) + 1:04X}\n"
        a, _ = assemble("".join(p for _, p in pieces) + loose, before)
    for k in "two", "one":
        if a.names[k] >> 8 != a.names[k + "_end"] >> 8: sys.exit(f"{k} crosses a page")
    if a.names["place15"] >> 8 != a.names["place15"] + 4 >> 8: sys.exit("place crosses a page")
    here, text, left = a.names["code_end"], "", sorted(pieces, reverse=True)
    loose_parts = re.split(r"(?m)^(?=\w+:)", loose)[1:]
    size = lambda p: p.count(",") + p.count(".byte")
    loose_parts.sort(key=size, reverse=True)
    while left:
        room = 256 - here % 256
        fits = next((p for p in left if p[0] <= room), None)
        if fits: left.remove(fits)
        else:  # nothing whole fits: use the rest of the page for tables
            part = next((p for p in loose_parts if size(p) <= room), None)
            if part: loose_parts.remove(part); fits = (size(part), part)
            else: fits = (room, f".org ${here + room:04X}\n")
        text += fits[1]
        here += fits[0]
    a, image = assemble(text + "".join(loose_parts), before)
    top = max(k for k in image if k < 0xFFFC)
    if min(image) < 0xF000 or top >= 0xFFFC: sys.exit("outside the cartridge")
    (HERE / "build").mkdir(exist_ok=True)
    (HERE / "build/end-of-the-world.a26").write_bytes(bytes(image.get(i, 0xFF) for i in range(0xF000, 0x10000)))
    (HERE / "build/names.txt").write_text("".join(f"{k} {v}\n" for k, v in a.names.items()))
    print(f"{len(image)} of 4096 bytes used, up to ${top:04X}")


main()

// Plays the cartridge in the VCS Emulator beside the real game's rules (../tggd-20seconds/src/game) and compares the two
// after every frame: the clock, where you are, what is in reach, what is held and for how long, and what is done. It also
// works out every pixel of the field from that and compares it with the screen.
// play RUNS SEED [folder for pictures]; with seed 0, one run for each number of things done, 0 to 5
package main

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:os"
import "core:strconv"
import "tggd:game"
import "vcs:vcs"

FPS :: 3579545.0 / 3 / 76 / 262
c: vcs.Console
g: game.Game
names: map[string]int
folder: string
frames_bad, checks, screens, finished, runs, cards: int
most_done: int
low_sp: u8 = 255
seen: [6]bool
ITEMS := [5]string{"HUG", "DOG", "CAKE", "SKY", "CALL"}
MIDDLE := [5]int{79, 53, 131, 27, 149} // the line of the field each is on (tools/build.py)

at :: proc(name: string, i := 0) -> int {return int(c.riot.ram[names[name] - 0x80 + i])}
rom :: proc(name: string, i := 0) -> int {return int(c.cart.rom[names[name] - 0xF000 + i])}

frame :: proc(stick: vcs.Joystick = {}) {
	c.input.joy[0] = stick
	// Stops late in overscan: the stick has been read, and c.picture shows the field as it was before that.
	start, sp_seen := c.frames, c.frames > 2
	for c.frames == start || c.tia.since_frame < 257 {
		vcs.run_lines(&c, 1)
		if sp_seen {low_sp = min(low_sp, c.cpu.sp)}
		if c.cpu.jammed {fail("the processor stopped")}
	}
	c.audio_count = 0
	if c.frames > 3 && c.frame_lines != 262 {
		frames_bad += 1
		if frames_bad < 9 {fmt.println("frame", c.frames, "has", c.frame_lines, "lines, mode", at("mode"))}
	}
}

fail :: proc(what: ..any) {
	fmt.println(..what)
	picture("wrong")
	os.exit(1)
}

picture :: proc(name: string) {
	if folder == "" {return}
	c.frame = c.picture
	pixels: [vcs.VIEW_MAX * vcs.WIDTH]u32
	h := vcs.render(&c, pixels[:], .NTSC)
	file: [dynamic]u8
	append(&file, fmt.tprintf("P6 %d %d 255\n", vcs.WIDTH, h))
	for p in pixels[:h * vcs.WIDTH] {append(&file, u8(p), u8(p >> 8), u8(p >> 16))}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", folder, name), file[:])
}

// The field as it should be drawn in the next frame.
Shown :: struct {
	x, y:   int, // you
	done:   [5]bool,
	target: int,
	bar:    int,
	back:   int,
	blocks: int,
}
now :: proc() -> (s: Shown) {
	s.x = clamp(at("xh") * 171 / 256 - 4, 0, 152)
	s.y = at("yh") - at("yh") / 8
	for i in 0 ..< 5 {s.done[i] = at("done", i) != 0}
	s.target, s.bar, s.blocks = at("target"), at("fill", 1), at("blocks")
	s.back = names["FIELD"] if at("mode") == 1 else rom("FLASH", at("after") / 2)
	return
}

first_line: int
// Bottom line first, read from the cartridge once: the five things, then you
art_g, art_c, art_d: [6][14]int
load_art :: proc() {
	for i in 0 ..< 6 {
		name := ITEMS[i] if i < 5 else "YOU"
		for r in 0 ..< 14 {
			art_g[i][r] = rom(fmt.tprintf("%s_G", name), r)
			art_c[i][r] = rom(fmt.tprintf("%s_C", name), r)
			if i < 5 {art_d[i][r] = rom(fmt.tprintf("%s_D", name), r)}
		}
	}
}
item_left: [5]int // where each is drawn, found the first time

check_screen :: proc(s: Shown) {
	if first_line == 0 {
		for l in 20 ..< 60 {if int(c.picture[l][0]) == names["BAR_COLOR"] && int(c.picture[l + 1][0]) != names["BAR_COLOR"] {first_line = l + 2; break}}
		for i in 0 ..< 5 {
			// the lowest line of each has pixels; find where they start
			row, left := first_line + MIDDLE[i] + 4, 999
			bits := art_g[i][2]
			for x in 24 ..< 160 {if int(c.picture[row][x]) == art_c[i][2] {left = x; break}}
			for b := 7; b >= 0 && bits >> uint(b) & 1 == 0; b -= 1 {left -= 1}
			item_left[i] = left
			want := f64(game.ITEM_DEFS[game.Item_Kind(i)].x) * 2 / 3 - 4
			fmt.printfln("%s is drawn at %d, for %.1f", ITEMS[i], left, want)
			if abs(f64(left) - want) > 1.6 {fail("too far off")}
		}
	}
	bar, progress := rom("BAR", s.bar), names["PROGRESS"]
	for y in 0 ..< 168 {
		line: [160]int
		for &p in line {p = s.back}
		for i in 0 ..< 5 {
			r := y - (MIDDLE[i] - 7)
			bits, ink := 0, 0
			if r >= 0 && r < 14 {
				bits, ink = art_g[i][13 - r], art_d[i][13 - r] if s.done[i] else art_c[i][13 - r]
			} else if r >= 15 && r < 17 && s.target == i {
				bits, ink = bar, progress
			}
			for b in 0 ..< 8 {if bits >> uint(7 - b) & 1 == 1 {line[item_left[i] + b] = ink}}
		}
		if r := y - (s.y - 7); r >= 0 && r < 14 {
			for b in 0 ..< 8 {if art_g[5][13 - r] >> uint(7 - b) & 1 == 1 {line[s.x + b] = art_c[5][13 - r]}}
		}
		for x in 0 ..< 160 {
			if got := int(c.picture[first_line + y][x]); got != line[x] {
				fail("SCREEN WRONG in run", runs, "line", y, "clock", x, "is", got, "not", line[x], "you", s.x, s.y, "in reach", s.target, "bar", s.bar)
			}
		}
	}
	bar_color := names["BAR_COLOR"]
	for x in 0 ..< 160 {
		want := bar_color if x / 4 < s.blocks else 0
		if int(c.picture[first_line - 3][x]) != want {fail("TIME BAR WRONG with", s.blocks, "at", x)}
	}
	screens += 1
}

// How far you are from a thing, in the original.
distance :: proc(k: game.Item_Kind) -> f64 {
	d := game.ITEM_DEFS[k]
	return math.hypot(f64(d.x - g.x), f64(d.y - g.y))
}

// The edge of a thing's reach is in eighths of a pixel in the cartridge: right on it the two may differ.
on_the_edge :: proc() -> bool {
	for k in game.Item_Kind {if !g.done[k] && abs(distance(k) - game.ITEM_REACH) < 0.3 {return true}}
	return false
}

compare :: proc() {
	checks += 1
	ok := (at("mode") == 1) == (g.phase == .Playing)
	left := at("left") + at("left", 1) * 256
	if g.phase == .Playing {
		ok &&= abs(game.time_left(g) - f64(left) / FPS) < 0.02
		ok &&= at("blocks") == int(math.ceil(f64(left) / 30))
	}
	x := f64(at("xh")) + f64(at("xm")) / 256
	y := f64(at("yh")) + f64(at("ym")) / 256
	ok &&= abs(x - f64(g.x)) < 0.05 && abs(y - f64(g.y)) < 0.05
	for k in game.Item_Kind {ok &&= (at("done", int(k)) != 0) == g.done[k]}
	if g.phase == .Playing && !on_the_edge() {
		k, near := game.item_in_reach(g)
		held := at("target") if at("target") < 5 else -1
		// what has just been finished stays marked until the next frame
		if !g.item_just_done {ok &&= held == (int(k) if near else -1)}
		p := g.progress[k] if near else 0
		ok &&= abs(f64(at("prog")) / FPS - f64(p)) < 0.01
		if p > 0 {ok &&= abs(f64(at("fill", 1)) - f64(p / game.ITEM_DEFS[k].hold) * 8) < 1.1}
	}
	if !ok {
		fail("DIFFERENT in run", runs, "mode", at("mode"), g.phase, "left", left, game.time_left(g), "at", x, y, g.x, g.y, "target", at("target"), "held", at("prog"), g.progress, "done", g.done, c.riot.ram[names["done"] - 0x80:][:5])
	}
}

both :: proc(stick: vcs.Joystick) {
	before := now()
	was := at("mode")
	in_ := game.Input{.Left in stick, .Right in stick, .Up in stick, .Down in stick, .Fire in stick}
	frame(stick)
	game.step(&g, in_, 1 / FPS)
	compare()
	if (was == 1 || was == 2) && at("after") != 1 {check_screen(before)}
}

// Walks and holds: a random order of things, with stops, wrong turns and early letting go in some runs.
run :: proc(plan: []game.Item_Kind, sloppy: bool) {
	frame({.Fire})
	g = game.init()
	if at("mode") != 1 {fail("it does not start; mode", at("mode"))}
	both({})
	next, rest, stray := 0, 0, 0
	way: vcs.Joystick
	for g.phase == .Playing {
		stick: vcs.Joystick
		if next < len(plan) && g.done[plan[next]] {next += 1}
		if sloppy && stray == 0 && rand.int_max(90) == 0 {
			stray = 5 + rand.int_max(50)
			way = {}
			for d in ([?]vcs.Joy{.Left, .Right, .Up, .Down}) {if rand.int_max(2) == 0 {way += {d}}}
		}
		if stray > 0 {
			stray -= 1
			stick = way
		} else if next < len(plan) {
			d := game.ITEM_DEFS[plan[next]]
			if distance(plan[next]) > 11 {
				if d.x - g.x > 1 {stick += {.Right}}
				if d.x - g.x < -1 {stick += {.Left}}
				if d.y - g.y > 1 {stick += {.Down}}
				if d.y - g.y < -1 {stick += {.Up}}
			} else if rest > 0 {rest -= 1} else {
				stick += {.Fire}
				if sloppy && rand.int_max(80) == 0 {rest = 3}
			}
		}
		// Not while on the edge of a thing's reach, or about to be: there the two may start a frame apart.
		near_edge := false
		for k in game.Item_Kind {near_edge ||= abs(distance(k) - game.ITEM_REACH) < 1.2}
		if !near_edge && stray > 0 && rand.int_max(2) == 0 {stick += {.Fire}}
		if near_edge {stick -= {.Fire}}
		both(stick)
		n := int(game.time_left(g))
		if folder != "" && runs == 0 && n % 5 == 2 && at("sub") == 9 {picture(fmt.tprintf("1-play-%02d", 20 - n))}
		if folder != "" && runs == 0 && at("prog") == 50 {picture(fmt.tprintf("1-holding-%d", at("target")))}
	}
	most_done = max(most_done, game.items_done(g))
	flash := 0
	for at("mode") == 2 {
		both({.Fire} if flash < 40 else {})
		flash += 1
		if runs == 0 && flash == 18 {picture("2-flash")}
	}
	if g.after < game.FLASH_SECONDS || g.after > game.FLASH_SECONDS + 0.03 {fail("the flash ends at", g.after)}
	frame()
	frame()
	check_card()
	runs += 1
	for _ in 0 ..< 60 {frame()}
	if at("mode") != 3 {fail("the card goes away by itself")}
}

// The rows of the last card are the lines of what was done, in the original's order.
check_card :: proc() {
	want: [dynamic]int
	defer delete(want)
	for i in 0 ..< 3 {append(&want, names["ROW_HEAD"] + i)}
	n := game.items_done(g)
	for k in game.Item_Kind {if g.done[k] {append(&want, names["ROW_ENDINGS"] + int(k) * 2, names["ROW_ENDINGS"] + int(k) * 2 + 1)}}
	if n == 0 {for i in 0 ..< 4 {append(&want, names["ROW_NONE"] + i)}}
	append(&want, names["ROW_AGAIN"])
	append(&want, 255)
	for w, i in want {if at("list", i) != w {fail("the last card has row", at("list", i), "not", w, "in place", i)}}
	check_words(want[:len(want) - 1])
	if !seen[n] {picture(fmt.tprintf("3-ending-%d", n))}
	seen[n] = true
	cards += 1
}

// Every pixel of every row of words, wherever on the screen the row is.
check_words :: proc(rows: []int) {
	line, field := 20, names["FIELD"]
	for r in rows {
		tall, ink, ink2 := rom("ROW_TALL", r), rom("ROW_COLOR", r), rom("ROW_COLOR2", r)
		from := rom("ROW_LOW", r) + rom("ROW_HIGH", r) * 256 - 0xF000 - 5 * tall
		times := 1 if tall == 15 else 2
		first := -1
		scan: for l in line ..< 250 {for x in 0 ..< 160 {if p := int(c.picture[l][x]); p == ink || p == ink2 {first = l; break scan}}}
		if first < 0 {fail("row", r, "is not there")}
		for y in 0 ..< tall * times {
			for x in 0 ..< 160 {
				want := field
				if x >= 56 && x < 104 {
					col := (x - 56) / 8
					if c.cart.rom[from + col * tall + tall - 1 - y / times] >> uint(7 - (x - 56) % 8) & 1 == 1 {want = ink if col % 2 == 0 else ink2}
				}
				if got := int(c.picture[first + y][x]); got != want && !(tall == 15) {fail("WORDS WRONG in row", r, "line", y, "clock", x, "is", got, "not", want)}
			}
		}
		line = first + tall * times
	}
}

main :: proc() {
	count := strconv.parse_int(os.args[1]) or_else 10
	seed := strconv.parse_int(os.args[2]) or_else 1
	if len(os.args) > 3 {folder = os.args[3]; _ = os.make_directory(folder)}
	rand.reset(u64(seed))
	text, _ := os.read_entire_file("build/names.txt", context.allocator)
	key: string
	start := 0
	for ch, i in text {
		if ch == ' ' {key = string(text[start:i]); start = i + 1}
		if ch == '\n' {names[key] = strconv.parse_int(string(text[start:i])) or_else 0; start = i + 1}
	}
	image, _ := os.read_entire_file("build/end-of-the-world.a26", context.allocator)
	if !vcs.cart_load(&c.cart, image) {fail("no cartridge")}
	load_art()
	vcs.palette_init()
	vcs.power_on(&c)
	for _ in 0 ..< 30 {frame()}
	if at("mode") != 0 {fail("no title")}
	picture("0-title")
	title: [dynamic]int
	for i := 0; at("list", i) != 255; i += 1 {append(&title, at("list", i))}
	check_words(title[:])
	for i in 0 ..< (count if seed > 0 else 0) {
		plan := []game.Item_Kind{.Hug, .Dog, .Cake, .Sky, .Call}
		rand.shuffle(plan)
		switch {
		case i % 5 == 4: plan = plan[:rand.int_max(4)]
		}
		run(plan, i % 5 > 1)
	}
	// Each number of things done, for the last card
	for n in 0 ..= 5 {if seed == 0 {
		plan := []game.Item_Kind{.Dog, .Cake, .Hug, .Sky, .Call}
		run(plan[:n], false)
	}}
	// Reset, in the middle of a run
	frame({.Fire})
	for _ in 0 ..< 99 {frame({.Left})}
	c.input.switches = {.Reset}
	frame()
	c.input.switches = {}
	if at("mode") != 1 || at("xh") != 120 || at("left") + at("left", 1) * 256 != names["RUN"] {fail("Reset does not start again")}
	fmt.printfln("seed %d: %d runs, %d frames and %d screens agree, %d cards, at most %d done; frames not 262 lines: %d of %d; the stack went down to $%02X", seed, runs, checks, screens, cards, most_done, frames_bad, c.frames, low_sp)
	if frames_bad > 0 {os.exit(1)}
}

# The End of the World Was Nice for the VCS

[The End of the World Was Nice](https://github.com/playdeezgames/tggd-20seconds) on a 4K Atari 2600 cartridge: a meteor lands in exactly 20 seconds. Hug someone, pet the dog, eat the cake, watch the sky, call mum. Made to run in the [VCS Emulator](https://github.com/playdeezgames/vcs-emulator). Also played on an Atari Flashback AR3080 (December 28, 2026); not tried on an original 2600.

- **Joystick:** walk. Stand next to something and hold the button until the green bar is full; letting go starts it over.
- **Reset:** starts again at once. Select does nothing.

## Build

Needs the `vcs-emulator` and `tggd-20seconds` repos next to this one.

- `tools/build.py` makes `build/end-of-the-world.a26`: a plain 4K cartridge with no extra RAM.
- `tools/test.sh [picture folder]` plays it in the emulator beside the real game's rules, in five parts side by side. After every frame it compares the clock, the place, what is in reach, what is held and what is done, and checks every pixel of the field, the words of the last card and that every frame is 262 lines. `RUNS=5` plays more games.
- `tools/pages.sh` builds `docs/`, a page with the emulator and the cartridge already in it.

## How it works

- You are player 0. The five things are all player 1, put in a new place on the way down the screen; no two are at the same height.
- The original's 240 by 192 field is drawn as 160 by 168, but the rules still count in its pixels, to 1/65536.
- Words are both players three times over, 48 pixels wide, from ready-made pictures.
- The kernel puts player 1 in place by counting cycles, so the build keeps those branches inside a page.

## Different from the original

- The names are not under the things: a line at the bottom names the one in reach.
- The words at the end are shorter, and the last card starts again with the button only.
- Things are drawn up to a pixel and a half to the side of where the rules have them.
- The three tunes are close, on one voice, and the meteor is a rumble of noise.

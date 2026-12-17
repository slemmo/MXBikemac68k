# MX Bike for 68k Macintosh

A classic Mac OS port of MX Bike, the side-view dirt bike physics game, made from the [Amiga version](https://github.com/slemmo/MXBikeAmiga68k) (Windows: [slemmo/mxbikewin](https://github.com/slemmo/mxbikewin), macOS: [slemmo/mxbikemac](https://github.com/slemmo/mxbikemac)).

**Status: first build, not yet tested on real hardware.** Everything the Amiga version has: main menu, the six built-in tracks and four bikes, riders, races with laps and top tens, Classic and Modern physics, the bike builder and the track editor, and the engine sound.

## What it needs
* A **68040 Mac with an FPU**: Quadra 610/650/700/800/840AV/900/950, Centris 610/650/660AV, or a 68040 upgrade. The LC 475, Quadra 605 and other 68LC040 machines have no FPU and can't run it.
* **System 7** or newer and a colour screen that can show **256 colours** at **640×480** or bigger. MX Bike switches the screen to 256 colours while it runs and switches it back afterwards.
* About 3 MB of free memory.

## Run it
1. Get `MXBike.dsk` from the latest run of the **Mac 68k build** workflow under the repo's *Actions* tab, or build it (see below).
2. In an emulator (Basilisk II with a Quadra 900 ROM, or QEMU's `q800` machine), mount `MXBike.dsk`, open it and double-click **MXBike**. You can also copy `MXBike` and its `tracks` folder anywhere on your hard disk; they must stay side by side.
3. **Quit** in the main menu, or **⌘Q**, goes back to the Finder.

Press **F1** in the game to show how many milliseconds the game and the copy to the screen take per frame.

## How to ride
| Control | Action |
|---|---|
| Mouse **height** (high = gas, low = brake) | Throttle and brake |
| **W** / **S** (or Up / Down) | Shift up / down (manual gearbox) |
| **D** / **A** (or Right / Left) | Lean forward / lean back (Modern physics) |
| **Q** / **E** | Zoom in / zoom out |
| **T** | Automatic ↔ manual gearbox |
| **R** | Restart · **Esc** or **P** pause · **F1** timings |

The Mac mouse has one button. Where the Amiga version uses the right button (panning in the track editor), hold **⌘** or **Option** while you click.

## How it works
* **The game is the Amiga version's portable C**, unchanged: physics, races, menus, bike builder, track editor, rendering into a 320×256 buffer with one byte per pixel. Only `src/mac_main.c` is new. It implements `src/plat.h` and replaces `amiga_main.c`, `c2p.c` and the copper list.
* **Screen.** A 256-colour Mac screen stores one byte per pixel, just like the game's buffer, so there's no conversion step. Each frame is copied straight into screen memory: doubled to 640×512 on screens that big, or to 640×480 on a 13" monitor (each line twice, every eighth line once), which keeps the shape the picture had on a PAL Amiga. The menu bar is hidden while the game runs. The game's colours sit in palette entries 1 and up, so the Mac's white (0) and black (255) stay where the system expects them.
* **Keyboard.** The game's code uses Amiga key codes; `mac_main.c` maps the Mac's key codes to them and reads held keys with `GetKeys`.
* **Engine sound.** The same 14 pre-rendered loops as the Amiga (`src/engine_data.c`). One Sound Manager double-buffered channel plays a mix made at interrupt time: the on- and off-throttle loops, resampled to the engine's pitch at 22 kHz and cross-faded with the throttle.
* **Game files** are the same JSON files as on every other version, in `tracks/` (built-in) and `data/` (yours) next to the program. Mac file names can be at most 31 characters long, so a bike, rider or track with a very long name can't be saved.

## Build it
The Mac compiler is [Retro68](https://github.com/autc04/Retro68). The easiest way to get it is its Docker image:

```sh
make docker      # build build-mac/MXBike.bin and build/MXBike.dsk with Docker
make dsk         # the same with Retro68 installed (RETRO68=<Retro68-build>/toolchain)
make test        # physics tests on your own computer (any C compiler)
make ui-test     # run the menus, builder and editor on your computer with a script
make preview     # render one frame on your computer to build/preview.ppm
```

`src/` other than `mac_main.c` is copied from MXBikeAmiga68k at commit `494f612`. Fixes to the game itself should go to both repos.

## Licence
Like the other versions: the code is **GPL-3.0-or-later** ([LICENSE](LICENSE)), and the art, sounds and tracks are **CC BY 4.0** ([LICENSE-ASSETS.md](LICENSE-ASSETS.md)). The 8×8 font in `src/font8x8_basic.h` is public domain.

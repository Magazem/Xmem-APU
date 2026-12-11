# Xmem-APU

A compatibility layer on Linux for AMD Ryzen AI APUs (shared CPU/GPU memory), based on
[VIctory-xmem](https://github.com/lobomfz/VIctory-xmem). It is upstream xmem plus our patches for
small-memory, unified-memory machines, a patched RADV (Mesa) and vkd3d-proton, and scripts that set it all up.
Current kit: **10.17**.

You need your own copy of the game supported by upstream VIctory-xmem. **No game files, saves or shader caches are
included or downloaded.**

## Tested hardware
One machine: Ryzen AI 9 365, Radeon 880M (gfx1150), 32 GB RAM (4 GB BIOS carve-out), Ubuntu 24.04,
kernel 7.0, GNOME, GE-Proton11-16. Other RDNA3/3.5 APUs (780M, 890M, 8060S) should work but are **untested**.

## What works
- The game on the Series S profile at 1080p output (render scale 0.5), in our daily play sessions.
- Memory sized from your machine: the kit reads the carve-out and the GTT limit and sets the texture budget.
  Machines with 48 GB or more get larger budgets and start on Series X with more memory **[untested on real big hardware]**.
- Options: AMD FSR 4 upscaling, FSR 3.1 frame generation, ray tracing (full or lite), keyboard + mouse engine
  with direct mouse camera, keyboard button prompts, an in-game F10 menu and F7 first-person view.
  F10 limits: sun and local shadows stop at high (ultra crashes the game while it starts), draw distances at 2.
  F10 also sets hair simulation, hair memory (up to medium) and fur quality (the game starts them on low).
- `--steady` (with `--fg`): evenly spaced frames, 15 real / 30 shown a second, ~11 % fewer real frames.
- Audio decoded on threads of its own: fewer short sound drops (`EXTRA=VICTORY_APU_THREADS=0` = the old way).
- A heat guard (closes the game above 90 C), save backups before each start, a log bundle for bug reports.

## Results (Radeon 880M, Series S, 1080p output, render scale 0.5)
| Start option | fps | Note |
|---|---|---|
| default | 18-21 | |
| `--fsr4` | ~19-24 | sharper picture |
| `--fg` | ~20 real, ~40 shown | +45-50 ms input delay |
| `--rt-lite` / `--rt` | ~17 / ~16.5 | ray-traced lighting; lite = fewer reflections |
| `--kbm` | 20-22 | direct mouse camera |
| `--seriesx-mem` | ~17 | Series X with more texture memory: far fewer texture patches than `--seriesx` |

fps depend on the scene; numbers are from our own play sessions, not a benchmark.

## Quick start
Ubuntu 24.04 or newer on an AMD APU, your game folder on this machine. Then:
```
bash <(curl -fsSL https://raw.githubusercontent.com/Magazem/Xmem-APU/main/kit/setup.sh)
```
(or download the kit from Releases, unpack it, `bash xmem-apu-kit/setup.sh`). It installs what is missing, does the
root steps only if your machine needs them (one sudo prompt, maybe one reboot: then run it again), downloads
GE-Proton11-16, finds the game folder and starts the game. Then play with the menu entry "Port: play".
**Start times (880M):** first start ~10 min (shader translation + ~2,700 pipelines; it writes down the rest); the
**second start makes those ~90,000 pipelines once (~30 min, progress shown)**; later starts ~1 min. While pipelines are
made the kit switches a 'performance' power mode to 'balanced' and back; if the heat guard stops a start, start again.

Details, options and troubleshooting: [SETUP.md](SETUP.md).

## Source
- `patches/xmem/` our changes as a patch series on upstream xmem `cd811c1`; `patches/mesa/`, `patches/vkd3d/`
  our RADV and vkd3d-proton changes. How to rebuild every binary in the kit: [build.md](build.md).
- `kit/` the scripts of the kit.

## Licence
GPL-3.0 (see [LICENSE](LICENSE)), as upstream VIctory-xmem. Third-party parts and credits: [NOTICE.md](NOTICE.md).
Not affiliated with the game's publisher, Microsoft or AMD.

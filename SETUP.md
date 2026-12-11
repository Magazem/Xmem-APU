# Setup: a machine like ours

`bash xmem-apu-kit/setup.sh` (kit 10.17) does steps 1-3, 5 and 6 for you. This page is the manual way.

Our machine: Ryzen AI 9 365 / Radeon 880M, 32 GB RAM, Ubuntu 24.04, kernel 7.0, GNOME. Steps marked **(root)**
change the system; each has an undo.

## 1. What you need
- An AMD APU with RDNA3 or RDNA3.5 graphics (Radeon 780M, 880M, 890M, 8060S) and the `amdgpu` driver.
- 32 GB RAM (24 GB visible to Linux is the minimum). BIOS "UMA frame buffer" (carve-out): we use 4 GB.
  With 48 GB or more the kit sizes memory by its own rule and starts on Series X with more memory **[untested on real big hardware]**.
- Ubuntu 24.04 or newer (glibc 2.38+), X11 or Wayland desktop. We tested kernel 7.0; older kernels are untested.
- 25 GB free on a Linux disk (ext4/btrfs/xfs) for the shader cache.
- Your own game folder (it must hold `game_scarlett_master.exe` and `shaders.rpf`). The kit only reads it.
  Some fixes are tied to game version 1.0.2.1; on another version they switch off by themselves.
- Internet during install: the kit downloads DXC, DXVK's `dxgi.dll`, `d3dcompiler_47.dll` and AMD FidelityFX DLLs
  from their official places (fixed versions, checked by sha256).
- Packages: `sudo apt install curl unzip zstd`

## 2. GPU memory limit (GTT) (root, reboot)
The GPU borrows system RAM up to the GTT limit. The kernel default (half of RAM) is too small for the game.
```
bash xmem-apu-kit/play/port-env.sh            # shows carve-out, GTT, RAM and what fits
sudo bash xmem-apu-kit/play/port-gtt.sh       # sets ttm.pages_limit in GRUB to the suggested size
sudo reboot
```
20 GiB on 32 GB RAM is the tested value (`ttm.pages_limit=5242880 ttm.page_pool_size=5242880`); port-gtt.sh sets RAM seen by Linux minus 7 GiB, which is that. Undo: `sudo bash port-gtt.sh --undo`, reboot.

## 3. Game sandbox (root)
The game's helper needs user namespaces, which Ubuntu 24.04 restricts. Either once per boot:
```
sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
```
or at every boot: `sudo bash xmem-apu-kit/play/port-userns.sh` (undo: `--undo`). This lifts an Ubuntu hardening
for all programs; the per-boot command is the smaller step.

## 4. Display freeze fix (root, only if needed)
On the 880M we saw the screen freeze ("flip_done timed out" in `dmesg`). The fix is the kernel option
`amdgpu.dcdebugmask=0xC00` (turns off panel replay and display idle states): add it to `GRUB_CMDLINE_LINUX_DEFAULT`
in `/etc/default/grub`, `sudo update-grub`, reboot.

## 5. GE-Proton
Download **GE-Proton11-16** from github.com/GloriousEggroll/proton-ge-custom (Releases) and unpack it anywhere,
e.g. `~/proton/GE-Proton11-16`. Other versions are untested.

## 6. Install the kit
```
sha256sum -c xmem-apu-kit-*.tar.zst.sha256
tar --zstd -xf xmem-apu-kit-*.tar.zst
bash xmem-apu-kit/play/port-install.sh        # asks: game folder, GE-Proton folder, shader cache folder
bash xmem-apu-kit/play/port-check.sh          # must end with "ready"; each "!!" line says what to do
```
Everything stays inside the kit folder, plus four menu entries ("Port: play", "Port: play (safe mode)",
"Port: stop", "Port: send logs"). Uninstall: `port-install.sh --undo`, then delete the folder.

## 7. First start
`bash xmem-apu-kit/play/port-play.sh` (or "Port: play").
- First start: the game's shaders are translated (~1 min on an 880M), ~2,700 GPU pipelines are made (~7 min), game
  world after ~10 min in our test. Short stutters: the rest are made at first use, and the full list is written down.
- Second start: the ~90,000 pipelines written down are made once before the window opens (~30 min on an 880M;
  progress every 30 s; if you stop it, the next start resumes). Pipelines are made with 2 processes, and a 'performance'
  power mode is set to 'balanced' meanwhile and put back after (both keep the CPU under the heat guard). The cache then holds ~17 GB.
- The kit brings no saves: the game opens on its first-run screens. Saves stay in the kit's `data/` folder and are
  backed up before each start (last 3).
- Later starts take about a minute.

## 8. Options
Add them to the command or edit the menu entry. `--print` shows the settings without starting.

| Option | What it does |
|---|---|
| `--fsr4` | AMD FSR 4 upscaler instead of the game's own |
| `--fg` | FSR 3.1 frame generation (needs ~30 real fps to feel smooth; adds input delay) |
| `--rt` / `--rt-lite` / `--rt-fast` | ray-traced lighting; lite skips water/glass reflections; fast traces distant shadows once |
| `--kbm` | keyboard + mouse engine: direct mouse camera, mouse on the map (`--mouse-camera=stick` for the old feel) |
| `--fg-carmask` | `--fg --kbm` + in a car the real picture over your car and the road under and behind it, so the car leaves no trail (test; `=find` older car-only mask, `=1` fixed ellipse) |
| `--steady` | with `--fg`/`--fg-carmask`: 15 real / 30 shown fps, evenly spaced (~11 % fewer real frames) |
| `--seriesx`, `--seriesx4k` | Series X profile (needs more memory; `port-env.sh` tells if it fits) |
| `--seriesx-mem` | Series X with more texture memory (RADV gives the game all free memory): far fewer texture patches; on 32 GB the GTT runs near the guard |
| `--scale=0.5..1`, `--output=WxH` | render scale; output size (default: screen size) |
| `--prompts=auto\|keyboard\|xbox\|playstation` | button pictures |
| `--windowed`, `--panel=small\|full` | window instead of full screen; stats panel (F3 toggles) |
| `--safe` | Series S, safe defaults, in a window: try it first when something goes wrong |

Keys: F10 in-game menu, F7 first-person view, F3 stats panel. Key sheet: `play/keys/keys.png`.
F10 offers sun/local shadows up to high and draw distances up to 2 (higher values in the file are lowered), and hair
simulation, hair memory (up to medium) and fur quality (the game's own: low). If the game
crashes while starting with new F10 settings, `port-play.sh` puts them aside and starts once more without them.
A controller works next to the keyboard.

## 9. When something goes wrong
- `bash play/port-logs.sh` packs the last session's logs (user name, host name and paths removed) into one file on the
  Desktop. Attach it to a GitHub issue.
- "MEMORY GUARD closed the game": GTT nearly full. Use `--safe`, close other programs, or raise the GTT limit (step 2).
- "HEAT GUARD closed the game": above 90 C for 15 s or above 95 C for 4 s. While pipelines were made: start again (made ones are kept). Clean vents, use a cooling pad or a quieter power profile.
- Rare GPU resets: the kit carries a RADV workaround (on by default); report them with the log bundle.

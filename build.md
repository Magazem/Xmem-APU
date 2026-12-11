# Building the kit's binaries from source

Everything in the kit's `bin/` and `xmem/deps/` that we ship is built from public sources plus the patches in this repo.
We build on the target machine (Ubuntu 24.04); a full build needs ~30 GB of disk.

## 1. The layer (`victory.exe` builds)
```
REPO=$PWD/Xmem-APU                              # this repository
curl -L https://codeload.github.com/lobomfz/VIctory-xmem/tar.gz/cd811c1 | tar xz
mv VIctory-xmem-cd811c1 xmem && cd xmem
patch -p1 < $REPO/patches/xmem/00-base.patch       # = the default line
./setup.sh                                       # upstream's script: toolchain, MSVC SDK (xwin), Mesa, vkd3d-proton, Wine bits
PROFILE=diag ./build.sh                          # -> target/x86_64-pc-windows-msvc/diag/victory.exe
```
`setup.sh sdk` downloads Microsoft's CRT and Windows SDK with [xwin](https://github.com/Jake-Shadle/xwin) and asks you to
accept Microsoft's licence. Nothing from it is shipped. We build with the `diag` profile (release + diagnostics).

Each exe in the kit is one patch chain on a fresh copy of the base tree (apply in this order), then on every line
`50-menu-caps` (F10 menu limits; on the KB/M lines with a 1-line offset), `60-apu-threads` (upstream 05604e2: audio
decoded on threads of ours, `VICTORY_APU_THREADS=0` = the old way) `61-hair-rows` (F10 hair and fur rows;
`61-hair-rows-kbm` on the KB/M lines) and `62-hair-budget-cap` (hair memory stops at medium):

| Kit file | Start option | Patches after `00-base` |
|---|---|---|
| `bin/victory.exe` | default | - |
| `bin/victory-rt.exe` | `--rt*` | `10-rt` |
| `bin/victory-fsr4.exe` | `--fsr4` | `20-fsr4` |
| `bin/victory-fg.exe` | `--fg` | `20-fsr4 21-fg` |
| `bin/victory-kbm.exe` | `--kbm` | `30-kbm` |
| `bin/victory-rt-kbm.exe` | `--kbm --rt*` | `10-rt 30-kbm` |
| `bin/victory-fsr4-kbm.exe` | `--kbm --fsr4` | `20-fsr4 30-kbm` |
| `bin/victory-fg-kbm.exe` | `--kbm --fg` | `20-fsr4 21-fg 30-kbm` |
| `bin/victory-fg-carmask.exe` | `--fg-carmask` | `20-fsr4 21-fg 30-kbm 40-carmask 41-carmask10` |

Every patch was made with `diff -ruN` between our real build trees, so the chains give exactly the trees the kit's exes
were built from. `kit/MANIFEST-SOURCES.txt` lists each exe's sha256.

## 2. RADV (`libvulkan_radeon.so`)
`setup.sh` builds Mesa 26.3.1 with xmem's `patches/mesa.patch` into `deps/mesa`. Then:
```
cd deps/mesa
patch -p1 < $REPO/patches/mesa/01-radv-vec-robust.patch
patch -p1 < $REPO/patches/mesa/02-radv-pfp-acquire.patch     # -> kit file libvulkan_radeon.so      (default)
patch -p1 < $REPO/patches/mesa/03-radv-bvh64.patch           # -> kit file libvulkan_radeon-rt.so   (--rt)
patch -p1 < $REPO/patches/mesa/04-radv-apu-budget.patch      # (not in the kit yet)
ninja -C build src/amd/vulkan/libvulkan_radeon.so
```
All changes are off unless their `RADV_PORT_*` variable is set (the kit sets them). We build with
`meson configure build -Dradv-build-id=<stock build-id>` so both RADV files share one pipeline cache.

## 3. vkd3d-proton (`d3d12.dll`, `d3d12core.dll`)
`setup.sh` builds vkd3d-proton `71cae091` with xmem's `patches/vkd3d.patch` into `deps/vkd3d`. Then:
```
cd deps/vkd3d && patch -p1 < $REPO/patches/vkd3d/01-dxil-spirv-bvh64.patch && meson compile -C build
x86_64-w64-mingw32-strip -o d3d12.dll build/libs/d3d12/d3d12.dll
x86_64-w64-mingw32-strip -o d3d12core.dll build/libs/d3d12core/d3d12core.dll
```

## 4. Build paths
Rust and Mesa store build paths in the binaries (panic messages, the drirc location). Before packing, the kit's
`make-kit.sh` replaces the builder's home folder in these strings by a placeholder of the same length; code and
behaviour are unchanged. The kit points Mesa at its own `drirc.d` with `DRIRC_CONFIGDIR`.

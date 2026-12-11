#!/bin/bash
# port-check.sh [--quick] : is this machine ready for the Port kit? One line per check: OK, !! (with what to do), or -- (not checked).
# Changes nothing (except the marker logs/game-version-differs), needs no root. Exit 1 if any !! line. --quick (port-play.sh at every start): skips vulkaninfo, md5s and the
# game version hash. Kit layout: README.md. Simulation for tests: PORT_SIM_* (port-env.sh), PORT_KIT=<kit folder>.
set -u
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); K=${PORT_KIT:-$(dirname "$P")}; X=$K/xmem
QUICK=0; [ "${1:-}" = --quick ] && QUICK=1
bad=0; ok() { echo "OK  $*"; }; no() { echo "!!  $*"; bad=1; }; skip() { echo "--  $*"; }
source "$P/port-env.sh"; port_env
[ -f "$K/port.conf" ] && source "$K/port.conf"; CACHE=${PORT_CACHE:-$K/cache}
[ -f "$X/run.conf" ] && source "$X/run.conf"

# 1. graphics chip
if [ -z "$PE_CARD" ] && [ -z "$PE_SIM" ]; then no "no AMD Radeon graphics found with the amdgpu driver (needs a Ryzen APU with Radeon 780M/880M/890M/8060S-class graphics)"
else case $PE_GFX in gfx110[0-9a-f]|gfx115[0-9a-f]) ok "graphics: $PE_GFX$([ -n "$PE_CARD" ] && echo " ($(cat "$PE_CARD/device" 2>/dev/null), $PE_CARD)")$([ "$PE_GFX" != gfx1150 ] && echo ' - not tested by us (only gfx1150 was)')";;
  '') no "graphics: AMD card found but its chip generation is unreadable ($PE_CARD/ip_discovery); kernel too old?";;
  *) no "graphics: $PE_GFX is not an RDNA3/3.5 APU (gfx110x/gfx115x); this kit was built for those";; esac; fi
# 2. kernel driver
if [ -n "$PE_CARD" ]; then drv=$(basename "$(readlink -f "$PE_CARD/driver")"); [ "$drv" = amdgpu ] && ok "kernel $(uname -r), driver amdgpu$(tr ' ' '\n' < /proc/cmdline | grep -E '^(amdgpu|ttm)\.' | tr '\n' ' ' | sed 's/^./, options: &/')" || no "the card's driver is '$drv', not amdgpu"
else skip "kernel driver (no card$([ -n "$PE_SIM" ] && echo ', simulated'))"; fi
# 3. Vulkan: our RADV and what it needs
SO=$X/deps/mesa-inst/lib/x86_64-linux-gnu/libvulkan_radeon.so; ICD=$X/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json
gl=$(ldd --version 2>/dev/null | head -1 | grep -o '[0-9]*\.[0-9]*$')
[ "$(printf '%s\n' 2.38 "$gl" | sort -V | head -1)" = 2.38 ] && ok "glibc $gl (2.38 or newer needed)" || no "glibc ${gl:-?}: the kit's graphics driver needs 2.38 or newer (Ubuntu 24.04 or newer)"
if [ -f "$SO" ] && [ -f "$ICD" ]; then
  grep -q "\"$SO\"" "$ICD" || no "the driver file list $ICD does not point at $SO: run port-install.sh again"
  miss=$(LD_LIBRARY_PATH=$(dirname "$SO") ldd "$SO" 2>/dev/null | awk '/not found/{print $1}' | tr '\n' ' ')
  [ -z "$miss" ] && ok "graphics driver files present (our RADV, Mesa 26.3.1)" || no "libraries missing for the graphics driver: $miss(install them with apt)"
  if [ "$QUICK" = 1 ]; then skip "vulkaninfo (quick)"
  elif command -v vulkaninfo >/dev/null; then
    dev=$(VK_DRIVER_FILES=$ICD LD_LIBRARY_PATH=$(dirname "$SO") vulkaninfo --summary 2>/dev/null | grep -m1 deviceName | sed 's/.*= *//')
    case $dev in *RADV*) ok "Vulkan sees: $dev";; *) no "our RADV does not start on this machine (vulkaninfo: '${dev:-nothing}'); send the log bundle";; esac
  else skip "vulkaninfo not installed (sudo apt install vulkan-tools): driver start not checked"; fi
else no "graphics driver files missing in $X/deps/mesa-inst: unpack the kit again"; fi
# 4. Wine (GE-Proton) and our Direct3D 12 files in the prefix
if [ -n "${PROTON:-}" ] && [ -x "$PROTON/files/bin/wine" ] && [ -x "$PROTON/files/lib/wine/x86_64-unix/wine-preloader" ]; then ok "Wine: $(basename "$PROTON")"
else no "GE-Proton not found at '${PROTON:-unset}' ($X/run.conf): download GE-Proton11-16 (github.com/GloriousEggroll/proton-ge-custom, releases), unpack it, run port-install.sh"; fi
[ -x "${WINE_PX:-}" ] || no "wine-px missing (${WINE_PX:-unset}): run port-install.sh again"
sys=$X/local/prefix/drive_c/windows/system32
for f in d3d12.dll d3d12core.dll dxgi.dll; do [ -f "$sys/$f" ] || { no "Wine prefix lacks our $f: run port-install.sh again"; break; }; done
for f in "$X/deps/dxc/dxil.dll" "$X/deps/dxc/dxcompiler.dll" "$K/fsr/amd_fidelityfx_upscaler_dx12.dll" "$K/fsr/amd_fidelityfx_framegeneration_dx12.dll"; do [ -f "$f" ] || { no "downloaded file missing ($(basename "$f")): run port-install.sh again (needs internet)"; break; }; done
[ -f "${SO%.so}-rt.so" ] && [ -f "${ICD%.x86_64.json}-rt.x86_64.json" ] || no "the ray-tracing driver files are missing: run port-install.sh again"
[ -f "${SO%.so}-mem.so" ] && [ -f "${ICD%.x86_64.json}-mem.x86_64.json" ] || no "the Series X more-memory driver files are missing: run port-install.sh again"
# 5. kit files unchanged
if [ "$QUICK" = 1 ]; then skip "kit md5s (quick)"
elif [ -f "$K/MANIFEST.txt" ]; then (cd "$K" && sha256sum -c --quiet MANIFEST.txt >/dev/null 2>&1) && ok "kit files match MANIFEST.txt" || no "kit files changed or damaged: $(cd "$K" && sha256sum -c --quiet MANIFEST.txt 2>/dev/null | head -3 | tr '\n' ' ')"
else skip "no MANIFEST.txt"; fi
# 6. the user's game copy (only looked at, never changed)
if [ -n "${GAME:-}" ] && [ -f "$GAME/game_scarlett_master.exe" ] && [ -f "$GAME/shaders.rpf" ]; then ok "game folder: $GAME"
  if [ "$QUICK" = 1 ]; then skip "game version (quick)"
  elif [ -s "$P/game-sha256.txt" ]; then
    mkdir -p "$K/logs"   # the one file this check writes: the marker port-play.sh reads to drop the title-address switches
    if [ "$(sha256sum < "$GAME/game_scarlett_master.exe" | cut -c1-64)" = "$(cut -c1-64 "$P/game-sha256.txt")" ]; then rm -f "$K/logs/game-version-differs"; ok "game version: the one this kit was made for"
    else touch "$K/logs/game-version-differs"; skip "game version differs from the one this kit was made for: port-play.sh turns off the fixes that use fixed addresses (crash data, lighting levels 0/2/3); other faults are possible"; fi
  else skip "game version not checked (no reference in the kit)"; fi
else no "game not found: '${GAME:-unset}' must hold game_scarlett_master.exe and shaders.rpf (set it with port-install.sh)"; fi
# 7. disk for the shader cache
cd_=$CACHE; while [ ! -d "$cd_" ]; do cd_=$(dirname "$cd_"); done   # the cache folder or the nearest existing parent
free=${PE_FREE_GB:-$(df --output=avail -BG "$cd_" 2>/dev/null | tail -1 | tr -dc 0-9)}; fs=$(stat -f -c %T "$cd_" 2>/dev/null)
need=25; [ -s "$CACHE/cache/pipelines/known-pipelines.bin" ] && need=1   # a made cache (~17 GB) only grows a little
[ "${free:-0}" -ge "$need" ] && ok "disk: ${free} GB free at $CACHE ($fs; $([ $need = 1 ] && echo 'shader cache already made' || echo 'the shader cache grows to ~17 GB'))" || no "disk: only ${free:-?} GB free at $CACHE; the shader cache needs ~$need GB (set PORT_CACHE in $K/port.conf to a bigger disk)"
case $fs in fuseblk|fuse|ntfs*|vfat|msdos|exfat) no "the shader cache is on '$fs': writing ~100,000 files there is very slow (hours); put PORT_CACHE on a Linux disk (ext4/btrfs/xfs)";; esac
# 8. memory
avail=$(( PE_AVAIL / 1024 )); [ "$avail" -ge 18 ] && ok "memory available now: $avail GB" || no "only $avail GB of memory free now; the game needs ~16 GB: close other programs"
port_env_report | sed 's/^/    /'
[ "$PE_CAP_S" = no ] && no "memory: not even Series S fits (see above)"
# 9. the game's sandbox (user namespaces)
unshare -rnm true 2>/dev/null && ok "sandbox (user namespaces) allowed" || no "the game's sandbox is blocked: once per boot run 'sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0', or for good 'sudo bash $P/port-userns.sh'"
# 10. desktop session (the driver is built for X11 / Xwayland)
[ -n "${DISPLAY:-}" ] && ok "display $DISPLAY$([ -n "${WAYLAND_DISPLAY:-}" ] && echo ' (Wayland + Xwayland)')" || no "no X11/Xwayland display (DISPLAY unset): start from a desktop session"
command -v gnome-session-inhibit >/dev/null || skip "gnome-session-inhibit missing: the screen may blank during long cutscenes"
# 11. heat, 12. not running already
for h in /sys/class/hwmon/hwmon*; do case $(cat "$h/name" 2>/dev/null) in k10temp|amdgpu)
  t=$(( $(cat "$h/temp1_input" 2>/dev/null || echo 0)/1000 )); [ "$t" -lt 70 ] || no "the machine is hot ($t C): let it cool below 70 C";; esac; done
pgrep -f '[v]ictory[-a-z0-9]*[.]exe[^ ]* run' >/dev/null && no "the game is already running (stop it first: port-stop.sh)"
[ $bad = 0 ] && echo "ready" || echo "NOT ready: fix the !! lines above$([ "$QUICK" = 0 ] && echo ', or send the log bundle (port-logs.sh)')"
exit $bad

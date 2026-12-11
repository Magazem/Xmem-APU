#!/bin/bash
# port-play.sh [--safe] [--seriess|--seriesx|--seriesx-mem|--seriesx4k] [--fsr4] [--scale=S] [--lod=L] [--sharpen=off|S] [--textures=auto|1024|2048|4096]
#   [--gi=0|1|2|3] [--rt] [--windowed] [--native] [--mouse=S] [--invert-y] [--light=A] [--panel=off|small|full] [--output=native|WxH]
#   [--no-flickerfix] [--no-hangfix] [--no-feed] [--no-cube-fix] [--fg] [--fg-carmask[=find2:w,h,d,warp|find|1|cx,cy,rx,ry,f]] [--kbm] [--mouse-camera=direct|stick]
#   [--rt-lite|--rt-fast|--rt-full] [--prompts=auto|keyboard|xbox|playstation] [--keys=larp|kit] [--no-mq] [--steady] [--print]
# The portable kit's start (kit10.17): kit10.14's game line + --seriesx-mem + F10 menu limits and the menu crash retry
# (play-linux.sh kit10.22) + audio decode threads, F10 hair rows (exes) and --steady (play-linux.sh kit10.26, its current lines only) with
# kit-relative paths and memory settings derived from this machine (port-env.sh). No mounts, no save seeding, no power changes
# (the machine's own limits stay), no kit restore. Layout and first start: README.md. Settings as in PLAY-LINUX.md, except:
#   profile   : the machine's default (port-env.sh: Series S on 32 GB; Series X + more memory on 48 GB or more and on gfx1151)
#               unless --seriess/--seriesx/--seriesx-mem/--seriesx4k
#   --seriesx-mem: Series X with more card memory: RADV -mem (.e144) with RADV_PORT_APU_BUDGET=1 (the card's budget gets all free
#               memory, not 2/3) and port-env's XM cap (10240 on 32 GB: play-linux.sh --seriesx-mem)
#   --safe    : Series S, textures auto, the game's own lighting, no FSR/sharpening/ray tracing/draw distance, latency 1, a window,
#               card cap 1 GiB lower. Shader-key switches stay as in the normal start (else a second full shader make).
#   --steady  : with frame generation only: the game held at 15 real frames a second (VICTORY_FRAME_INTERVAL_MS=66.667), so
#               generated and real frames are evenly apart (30 shown); costs ~11 % real fps. Ignored without --fg/--fg-carmask.
#   --print   : print the settings and the game's line, then exit (no checks, copies or start)
# The derived card cap: VICTORY_CARD_BUDGET_MB per profile (port-env.sh); refused profiles stop with the reason.
set -u
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); K=${PORT_KIT:-$(dirname "$P")}; XM=$K/xmem
[ -f "$K/port.conf" ] && source "$K/port.conf"
CACHE=${PORT_CACHE:-$K/cache}; DATA=${PORT_DATA:-$K/data}; BK=$K/save-backups; LOGS=$K/logs
say() { echo "== $*"; }
fail() { echo "!! $*"; [ -t 0 ] && read -rp "Press Enter to close." _; exit 1; }
inr() { awk -v v="$1" -v lo="$2" -v hi="$3" 'BEGIN { exit !(v ~ /^[0-9.]+$/ && v + 0 >= lo && v + 0 <= hi) }'; }
source "$P/port-env.sh"; port_env
PROF=$PE_DEF_PROFILE; XMEM=$PE_DEF_XMEM; TEX=$PE_DEF_TEX; GI=$PE_DEF_GI
SCALE=0.5; LODV=1.0; SHARP=off; FULL=1; NATIVE=0; FLICKER=1; MOUSE=1.0; INVERT=0; AMB=0.8; PANEL=off; OUT=native
PRINT=0; HANGFIX=1; FEED=1; FSR=0; RT=0; SAFE=0; NCUBE=1; FG=0; KB=0; MCAM=direct; CARM=; RTFAST=0; RTLITE=0; RTFULL=0; PROMPTS=auto; KEYS=larp; MQ=512; STEADY=0
for a in "$@"; do case $a in
  --safe) SAFE=1;; --seriess) PROF=seriess XMEM=0;; --seriesx) PROF=seriesx XMEM=0;; --seriesx-mem) PROF=seriesx XMEM=1;; --seriesx4k) PROF=seriesx4k XMEM=0;; --fsr4) FSR=4;;
  --mouse=*) MOUSE=${a#*=};; --invert-y) INVERT=1;; --light=*) AMB=${a#*=};; --panel=*) PANEL=${a#*=};; --output=*) OUT=${a#*=};;
  --print) PRINT=1;; --no-hangfix) HANGFIX=0;; --no-feed) FEED=0;; --gi=*) GI=${a#*=};; --rt) RT=1;;
  --scale=*) SCALE=${a#*=};; --lod=*) LODV=${a#*=};; --sharpen=*) SHARP=${a#*=};; --textures=*) TEX=${a#*=};;
  --no-flickerfix) FLICKER=0;; --flickerfix) FLICKER=1;; --windowed) FULL=0;; --native) NATIVE=1;; --fullscreen) FULL=1;;
  --no-cube-fix) NCUBE=0;; --fg) FSR=4; FG=1;; --fg-carmask) FSR=4; FG=1; KB=1; CARM=find2:1.3,3,0,0.5;; --fg-carmask=*) FSR=4; FG=1; KB=1; CARM=${a#*=};; --kbm) KB=1;; --mouse-camera=*) MCAM=${a#*=};;
  --rt-fast) RT=1; RTFAST=1;; --rt-lite) RT=1; RTFAST=1; RTLITE=1;; --rt-full) RT=1; RTFULL=1;; --prompts=*) PROMPTS=${a#*=};; --keys=*) KEYS=${a#*=};;
  --no-mq) MQ=0;; --steady) STEADY=1;; --power=*) ;;   # --power: the launcher's row; the kit never changes power limits
  *) fail "unknown option $a";; esac; done
[ "$SAFE" = 1 ] && { PROF=seriess XMEM=0 TEX=auto GI=1 FSR=0 SHARP=off RT=0 LODV=1.0 FEED=0 FULL=0 FG=0 KB=0 CARM=; }
case $PROMPTS in auto|keyboard|xbox|playstation) ;; *) fail "--prompts=$PROMPTS: expected auto, keyboard, xbox or playstation";; esac
case $MCAM in direct|stick) ;; *) fail "--mouse-camera=$MCAM: expected direct or stick";; esac
case $KEYS in larp|kit) ;; *) fail "--keys=$KEYS: expected larp or kit";; esac
inr "$SCALE" 0.5 1 || fail "--scale=$SCALE: expected 0.5 to 1.0"
inr "$LODV" 0.05 1 || fail "--lod=$LODV: expected 0.05 to 1.0"
[ "$SHARP" = off ] || inr "$SHARP" 0.05 1 || fail "--sharpen=$SHARP: expected off or 0.05 to 1.0"
case $GI in 0|1|2|3) ;; *) fail "--gi=$GI: expected 0, 1, 2 or 3";; esac
case $TEX in auto|1024|2048|4096) ;; *) fail "--textures=$TEX: expected auto, 1024, 2048 or 4096";; esac
inr "$MOUSE" 0.25 4 || fail "--mouse=$MOUSE: expected 0.25 to 4"
inr "$AMB" 0.2 1.5 || fail "--light=$AMB: expected 0.2 to 1.5"
case $PANEL in off) PANELV=0;; small) PANELV=compact;; full) PANELV=1;; *) fail "--panel=$PANEL: expected off, small or full";; esac
case $OUT in native|1280x720|1664x936|1920x1080|2560x1440|3840x2160) ;; *) fail "--output=$OUT: expected native or 1280x720, 1664x936, 1920x1080, 2560x1440, 3840x2160";; esac
# memory settings for the profile (port-env.sh; Docs/research/2026-12-06-portable-kit.md section 3)
case $PROF$XMEM in seriess0) CAP=$PE_CAP_S W=${PE_WHY_S:-};; seriesx0) CAP=$PE_CAP_X W=${PE_WHY_X:-};; seriesx1) CAP=$PE_CAP_XM W=${PE_WHY_XM:-};; seriesx4k0) CAP=$PE_CAP_X4 W=${PE_WHY_X4:-};; esac
[ "$CAP" = no ] && fail "$PROF is not possible on this machine: $W$([ -n "$PE_RAISE" ] && echo ". port-gtt.sh (sudo, reboot) raises the GTT limit so it fits")$([ "$PROF" != seriess ] && echo '. Or start with --seriess')"
[ "$SAFE" = 1 ] && [ "$CAP" != none ] && CAP=$(( CAP - 1024 ))
[ "$SAFE" = 1 ] && [ "$CAP" != none ] && [ "$CAP" -lt "$PE_MINCAP" ] && CAP=$PE_MINCAP
CAPS=$PE_CAP_S; [ "$PROF" = seriess ] && CAPS=$CAP   # Series X lines carry both, as play-linux.sh (later wins)
# title-address switches fit one game version only (README, port-check.sh item 6): kept unless port-check found another version
ADDR=1; [ -f "$LOGS/game-version-differs" ] && ADDR=0
[ "$ADDR" = 0 ] && [ "$GI" != 1 ] && { say "lighting level $GI needs the known game version: the game's own level instead"; GI=1; }
[ "$PRINT" = 1 ] && LOGS=/tmp/port-print
# kit10.14's exes (play-linux.sh:220-229): one line per FG / FSR 4 / RT, each with a KB/M twin; the car mask on the FG KB/M line
B=victory; if [ "$FG" = 1 ]; then B=victory-fg; elif [ "$FSR" = 4 ]; then B=victory-fsr4; elif [ "$RT" = 1 ]; then B=victory-rt; fi
[ "$KB" = 1 ] && B=$B-kbm; [ -n "$CARM" ] && B=victory-fg-carmask
EXE=$K/bin/$B.exe; CARD=$RT   # every --rt line traces on the card's RT unit (RADV -rt, BVH_HW below)
ICD=$XM/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json; [ "$CARD" = 1 ] && ICD=$XM/deps/mesa-inst/share/vulkan/icd.d/radeon_icd-rt.x86_64.json
[ "$XMEM" = 1 ] && ICD=$XM/deps/mesa-inst/share/vulkan/icd.d/radeon_icd-mem.x86_64.json   # .e144 = .e140 + the budget switch (play-linux.sh:299)
LOD=0; inr "$LODV" 0.05 0.999 && LOD=1

stamp=$(date +%Y%m%d-%H%M%S)
if [ "$PRINT" = 0 ]; then
  bash "$P/port-check.sh" --quick > "/tmp/port-check-$USER.txt" 2>&1 || { grep '^!!' "/tmp/port-check-$USER.txt"; fail "not ready (full check: $P/port-check.sh)"; }
  [ -f "$EXE" ] || fail "no game exe at $EXE$([ "$FSR" = 4 ] && echo ' (the FSR 4 option is not in this kit)')"
  [ "$GI" = 1 ] || [ -f "$P/gi-l$GI.knobs" ] || fail "no $P/gi-l$GI.knobs: start with --gi=1"
  mkdir -p "$CACHE/cache" "$CACHE/mesa" "$DATA" || fail "cannot make the cache folder $CACHE"
  if [ -d "$DATA/7952987A/saves" ]; then   # back up the saves before each start (last 3 kept)
    mkdir -p "$BK" && cp -a "$DATA/7952987A/saves" "$BK/saves-$stamp" && say "saves backed up: $BK/saves-$stamp"
    ls -d "$BK"/saves-* | sort -r | tail -n +4 | xargs -r rm -rf; fi
fi

# the game's line: play-linux.sh's kit10.14 line, same order (later on the line wins: run.sh exports in order)
L=$LOGS/$stamp; mkdir -p "$L"; ls -d "$LOGS"/*/ 2>/dev/null | sort -r | tail -n +6 | xargs -r rm -rf   # last 5 logs
source "$XM/env.sh"
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}   # display + session bus when started from ssh (as stepA/desk.sh)
eval "$(systemctl --user show-environment 2>/dev/null | grep -E '^(DISPLAY|WAYLAND_DISPLAY|XAUTHORITY|DBUS_SESSION_BUS_ADDRESS)=' | sed 's/^/export /')"
L2=$XM/deps/mesa-inst/lib/x86_64-linux-gnu; ls "$L2"/libdrm_amdgpu.so* >/dev/null 2>&1 && export LD_LIBRARY_PATH=$L2${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export EXE NO_COLOR=1
ARGS=(CONSOLE=series-s VICTORY_OUTPUT=$OUT VICTORY_RENDER_SCALE=0.5 VICTORY_BVH_BUILDER=0 VICTORY_UPSCALER=6
  VICTORY_D3D12_DRED=faults VICTORY_AMBIENT=$AMB VICTORY_CARD_ACCOUNTING=1 VICTORY_MEMORY_CATEGORIES=1
  VICTORY_PANEL=$PANELV
  VICTORY_DATA_DIR="$(win "$DATA")"
  XMODIFIERS=@im=none
  VKD3D_SWAPCHAIN_LATENCY_FRAMES=1
  VICTORY_E64_LISTCHECK=1
  VK_DRIVER_FILES="$ICD" DRIRC_CONFIGDIR="$XM/deps/mesa-inst/share/drirc.d")   # the kit's RADV and its app workarounds (vkd3d block)
[ "$ADDR" = 1 ] && ARGS+=(VICTORY_CRASH_SAVE=908efe0:70,76b8e70:18)   # title addresses (game v1.0.2.1)
if [ "$NATIVE" = 1 ]; then ARGS+=(VICTORY_NATIVE_KEYS="$(win "$P/native-keys.txt")")
else ARGS+=(VICTORY_NATIVE_INPUT=0 VICTORY_PC_CONTROLS=1 VICTORY_KEYBOARD_EVENTS=0 VICTORY_DRIVE_FROM_GAME=1 VICTORY_AUTO_DRIVE=0
    VICTORY_KEY_STEER_MS=100 VICTORY_PORT_CONTROLS=1 VICTORY_PORT_KEYS=$KEYS VICTORY_ONE_PAD=1); fi
[ "$SCALE" != 0.5 ] && ARGS+=(VICTORY_RENDER_SCALE=$SCALE)
[ "$FLICKER" = 1 ] && ARGS+=(VICTORY_PORT_KEEP_SHOWN=1)
[ "$HANGFIX" = 1 ] && ARGS+=(RADV_PORT_PFP_ACQUIRE=1)
[ "$LOD" = 1 ] && ARGS+=(VICTORY_LOD_SCALE=$LODV)
ARGS+=(VICTORY_SHADER_OPT=127 RADV_PORT_VEC_ROBUST=1 VICTORY_RECORD_PLACES=2 VICTORY_RECORD_RANGES=1 VICTORY_STAND_IN_REMAKE=1
  GPU_GUARD_PERCENT=$PE_GUARD
  VICTORY_CACHE_DIR="$(win "$CACHE/cache")" MESA_SHADER_CACHE_DIR="$CACHE/mesa")
[ "$CAPS" != none ] && ARGS+=(VICTORY_CARD_BUDGET_MB=$CAPS)   # the Series S cap, where play-linux.sh has 10240
ARGS+=(VICTORY_PORT_BAKE_ALL=1 VICTORY_PORT_CB_DWORDS=1)
[ "$FSR" = 0 ] && ARGS+=(VICTORY_PLACED_COPIED=1)
[ "$PROF" = seriesx ] && ARGS+=(CONSOLE=series-x VICTORY_OUTPUT=$([ "$OUT" = native ] && echo 1920x1080 || echo "$OUT") VICTORY_PORT_X_UI_BASE=3840x2160)
[ "$PROF" = seriesx4k ] && ARGS+=(CONSOLE=series-x)
[ "$PROF" != seriess ] && [ "$CAP" != none ] && ARGS+=(VICTORY_CARD_BUDGET_MB=$CAP)
[ "$XMEM" = 1 ] && ARGS+=(RADV_PORT_APU_BUDGET=1)   # --seriesx-mem (E144)
[ "$FSR" = 4 ] && ARGS+=(VICTORY_PLACED_COPIED=1 VICTORY_PORT_FSR31=41 VICTORY_FIDELITYFX_DIR="$(win "$K/fsr")" FSR4_UPGRADE=1)
ARGS+=(VICTORY_RECORD_HINT=1 VICTORY_WARM_JOBS=2)   # pipeline make with 2 processes: 4 or 10 reached Tctl 98 C in seconds even on 'balanced' (E175)
[ "$GI" != 1 ] && ARGS+=(VICTORY_E88_KNOBS="Z:$P/gi-l$GI.knobs")
[ "$FEED" = 1 ] && ARGS+=(VICTORY_E86_FEED=1 VKD3D_SWAPCHAIN_LATENCY_FRAMES=2)
[ "$NCUBE" = 1 ] && ARGS+=(VICTORY_PORT_NEUTRAL_CUBE=1)
ARGS+=(VICTORY_PORT_ONE_CALL=1 VICTORY_PORT_RENDER_HEAP=1)
[ -n "$CARM" ] && ARGS+=(VICTORY_PORT_FG_CARMASK=$CARM)
[ "$FG" = 1 ] && ARGS+=(VICTORY_FIDELITYFX_FRAMEGEN=1 VICTORY_FIDELITYFX_FRAMEGEN_DIRECT=1 VKD3D_SWAPCHAIN_LATENCY_FRAMES=6)
SLOW=a64f464c720ebaed,0908c3a85098c08c,cf7a9d328289d2a8,9938c251a313fe28,fd46520032208bed
ARGS+=(VICTORY_PORT_RT_EVERY=$SLOW:2)
[ "$RT" = 1 ] && ARGS+=(VICTORY_BVH_BUILDER=1 VICTORY_PORT_RT_EVERY=a1b20bc47e3c9597,$SLOW:2)
[ "$RTFULL" = 1 ] && ARGS+=(VICTORY_PORT_RT_EVERY=$SLOW:2)
[ "$RTFAST" = 1 ] && ARGS+=(VICTORY_PORT_RT_EVERY2=a1b20bc47e3c9597:100000)
[ "$RTLITE" = 1 ] && ARGS+=(VICTORY_PORT_BVH_MISS=6d7fe7745ab9c6d8,36f04a4ed0ad1d9b)
[ "$CARD" = 1 ] && ARGS+=(VICTORY_PORT_BVH_HW=b58eb3ca6ee46427,3592426e3e9142d8,6d7fe7745ab9c6d8,36f04a4ed0ad1d9b,a1b20bc47e3c9597 VICTORY_PORT_BVH_BOXES=a1b20bc47e3c9597)
[ "$TEX" != auto ] && ARGS+=(VICTORY_TEXTURE_MAX=$TEX)
[ "$FULL" = 1 ] && ARGS+=(VICTORY_FULLSCREEN=1)
[ "$MOUSE" != 1.0 ] && ARGS+=(VICTORY_MOUSE_SENS=$MOUSE)
[ "$INVERT" = 1 ] && ARGS+=(VICTORY_MOUSE_INVERT_Y=1)
ARGS+=(VICTORY_PORT_MENU="$(win "$DATA/port-menu.txt")" VICTORY_PORT_FIRSTPERSON=1)   # F10 menu (its choices in data/), F7 first person
PMF=$DATA/port-menu.txt; MOK=$DATA/port-menu-ok.txt; PMS=; [ -s "$PMF" ] && case "${EXTRA:-}" in *VICTORY_PORT_MENU=*) ;; *) PMS=$(md5sum < "$PMF" | cut -c1-8);; esac   # md5 of the menu file this start boots with; MOK = the one the last good start booted with
[ "$KB" = 1 ] && ARGS+=(VICTORY_MOUSE_CAMERA=$MCAM VICTORY_MAP_MOUSE=full VICTORY_VEHICLE_AUTO_CENTER=auto)
ARGS+=(VICTORY_PROMPTS=$PROMPTS)
if [ "$SHARP" != off ]; then   # CAS sharpening by vkBasalt (the layer json is written by port-install.sh)
  VKB=$K/vkbasalt; lib=$(grep -o '"/[^"]*libvkbasalt.so"' "$VKB/layer/vkBasalt.json" 2>/dev/null | tr -d '"')
  if [ -n "$lib" ] && [ -f "$lib" ]; then
    printf '%s\n' "effects = cas" "casSharpness = $SHARP" "enableOnLaunch = True" > "$L/vkbasalt.conf"
    ARGS+=(VK_ADD_LAYER_PATH="$VKB/layer" VK_LOADER_LAYERS_ENABLE=VK_LAYER_VKBASALT_post_processing ENABLE_VKBASALT=1 VKBASALT_CONFIG_FILE="$L/vkbasalt.conf")
  else say "sharpening (vkBasalt) not available: playing without it"; SHARP=off; fi
fi
[ "$STEADY" = 1 ] && [ "$FG" = 1 ] && ARGS+=(VICTORY_FRAME_INTERVAL_MS=66.667)   # --steady: 15 real fps on fixed ticks (play-linux.sh kit10.23)
read -ra XA <<< "${EXTRA:-}"; ARGS+=("${XA[@]}")
{ echo "start $(date -Is) portable kit10.17 gpu=${PE_GFX:-?} vram=$PE_VRAM gtt=$PE_GTT ram=$PE_RAM$([ -n "$PE_SIM" ] && echo ' SIMULATED') profile=$PROF xmem=$XMEM cap=$CAP safe=$SAFE addr=$ADDR fsr=$FSR fg=$FG kbm=$KB carmask=$CARM steady=$STEADY card=$CARD feed=$FEED gi=$GI rt=$RT scale=$SCALE lod=$LODV sharpen=$SHARP textures=$TEX fullscreen=$FULL native=$NATIVE mouse=$MOUSE invert_y=$INVERT light=$AMB panel=$PANEL output=$OUT exe=$(sha256sum "$EXE" 2>/dev/null | cut -c1-12)"; printf '%s\n' "${ARGS[@]}"; } > "$L/settings.txt"
if [ "$PRINT" = 1 ]; then
  echo "machine: ${PE_GFX:-?}, carve-out $PE_VRAM MiB, GTT $PE_GTT MiB, RAM $PE_RAM MiB$([ -n "$PE_SIM" ] && echo ' (SIMULATED)'); profile $PROF$([ "$XMEM" = 1 ] && echo ' + more memory'), card cap $CAP$([ "$SAFE" = 1 ] && echo ', SAFE MODE')"
  echo "exe: $EXE"; echo "lighting quality: level $GI$([ "$GI" != 1 ] && echo " (play/gi-l$GI.knobs)")$([ "$RT" = 1 ] && echo ", ray tracing on")"
  printf 'line:'; printf ' %q' "$XM/run.sh" play "${ARGS[@]}"; echo
  exit 0
fi

# shader translation and pipeline make are compile-like CPU loads: on 'performance' Tctl hit 96-98 C at once (heat guard kill, E175).
# A 'performance' power mode is set to 'balanced' until the pipelines are made, then back (no root: the desktop user may switch it).
PPF=; PW=; pp_restore() { [ -n "$PPF" ] && [ ! -e "$L/.pp-back" ] && powerprofilesctl set "$PPF" 2>/dev/null && say "power mode back to $PPF"; PPF=; }
if [ "$(powerprofilesctl get 2>/dev/null)" = performance ]; then
  if powerprofilesctl set balanced 2>/dev/null; then PPF=performance; trap pp_restore EXIT; say "power mode 'balanced' while shaders and pipelines are made (yours, 'performance', comes back after)"
  else say "power mode stays 'performance' (could not switch): the first starts run hot"; fi; fi
# first start on this chip: the shaders are translated, then every pipeline is made before the window opens (xmem README)
FIRST=0; [ -s "$CACHE/cache/pipelines/known-pipelines.bin" ] || FIRST=1
if [ "$FIRST" = 1 ] && [ ! -d "$CACHE/cache/shaders" ]; then
  say "FIRST START on this machine: translating the game's shaders (about a minute; log $L/shaders.log)"
  "$XM/run.sh" shaders "${ARGS[@]}" < /dev/null > "$L/shaders.log" 2>&1 || fail "shader translation failed: see $L/shaders.log (port-logs.sh packs it)"
fi
[ "$FIRST" = 1 ] && say "FIRST START: then the game's first ~2,700 pipelines are made for this graphics chip (~7 min on a Radeon 880M). This session writes down the rest: the NEXT start makes them once (~90,000, ~30 min; progress shown). Later starts take about a minute."
progress() {   # victory warm: '<N> to make' (warm.rs:91), then '<n> of <N>, <t> s' (warm.rs:144)
  local last= line n N t; while sleep 30; do
    line=$(grep -aE '^[0-9]+ of [0-9]+, [0-9]+ s$' "$L/stderr.log" 2>/dev/null | tail -1); [ -n "$line" ] && [ "$line" != "$last" ] || continue
    last=$line; read -r n _ N t _ <<< "${line//,/}"; [ "$n" -gt 0 ] && say "making pipelines: $n of $N, about $(( (N - n) * t / n / 60 + 1 )) min left"; done; }

touch "$L/.t0"; t0=$(date +%s)
# PipeWire quantum 512 while the game runs (fewer audio pops; --no-mq leaves it), put back on every way out
MQ0=; mq_restore() { [ -n "$MQ0" ] && pw-metadata -n settings 0 clock.min-quantum "$MQ0" >/dev/null 2>&1; MQ0=; }
if [ "$MQ" != 0 ]; then MQ0=$(pw-metadata -n settings 0 clock.min-quantum 2>/dev/null | grep -oP "value:'\K[0-9]+")
  [ -n "$MQ0" ] && pw-metadata -n settings 0 clock.min-quantum "$MQ" >/dev/null 2>&1 || MQ0=; fi
bash "$P/heat-guard.sh" 86400 "$L/heat.txt" < /dev/null & HG=$!
# the user's power mode back as soon as the pipelines are made (victory warm: '<n> made in <t> s', prepared.rs)
[ -n "$PPF" ] && ( until grep -aqE '^[0-9]+ made in [0-9]+ s' "$L/stderr.log" 2>/dev/null; do sleep 2; done
  powerprofilesctl set "$PPF" 2>/dev/null && touch "$L/.pp-back" && say "pipelines made: power mode back to $PPF" ) < /dev/null & PW=$!
progress & PR=$!   # any start with pipelines to make (the second start makes the ~90,000 the first one wrote down)
CR=$K/crashes/$stamp; CDP=$PE_CARD/devcoredump/data   # GPU reset dumps (root only: kept only when sudo -n works)
( last=; while sleep 10; do [ -e "$CDP" ] || continue; t=$(sudo -n head -5 "$CDP" 2>/dev/null | grep -m1 '^time:'); [ -n "$t" ] && [ "$t" != "$last" ] || continue
    mkdir -p "$CR"; f=$CR/coredump-$(date +%H%M%S); sudo -n cat "$CDP" > "$f.txt" 2>/dev/null; last=$t; done ) < /dev/null > /dev/null 2>&1 & CW=$!
trap 'echo; say "stopping"; "$P/port-stop.sh" >/dev/null; mq_restore; pp_restore' INT TERM HUP
say "starting $PROF$([ "$XMEM" = 1 ] && echo ' + more memory')$([ "$SAFE" = 1 ] && echo ' in SAFE MODE'): picture $SCALE, textures $TEX, lighting level $GI, card cap $CAP, $([ "$FULL" = 1 ] && echo 'full screen' || echo 'in a window'). Log: $L"
INH=(); command -v gnome-session-inhibit >/dev/null && INH=(gnome-session-inhibit --inhibit idle --reason "Port: playing")
"${INH[@]}" "$XM/run.sh" play "${ARGS[@]}" < /dev/null > "$L/stderr.log" 2>&1; rc=$?
trap - INT TERM HUP; mq_restore; kill $PW 2>/dev/null; pp_restore
"$P/port-stop.sh" >/dev/null; kill $HG $CW $PR 2>/dev/null
echo "ended $(date -Is) rc=$rc" >> "$L/settings.txt"
find "$DATA/7952987A/temp" -name '*.crash.log' -newer "$L/.t0" -exec cp {} "$L/" \; 2>/dev/null
journalctl -k -b --since "@$t0" --no-pager 2>/dev/null | grep -iE 'amdgpu|gpu reset|ring .* timeout' | tail -80 > "$L/dmesg-amdgpu.txt"
grep -qiE 'ring .* timeout' "$L/dmesg-amdgpu.txt" && say "a GPU reset happened during this session (kept in $L; port-logs.sh packs it)"
grep -q killing "$L/heat.txt" 2>/dev/null && say "the HEAT GUARD closed the game: $(grep -m1 killing "$L/heat.txt")$(grep -aqE '^[0-9]+ made in [0-9]+ s' "$L/stderr.log" || echo '. It happened while pipelines were made: the ones made are kept, start again to go on')"
grep -q '^stopped: the card driver' "$L/stderr.log" && say "the MEMORY GUARD closed the game ($(grep -m1 '^stopped: the card driver' "$L/stderr.log" | cut -c1-120)); try --safe and send the log bundle"
ls "$L"/*.crash.log >/dev/null 2>&1 && say "the game CRASHED (log copied to $L): restart and load your save; port-logs.sh packs the logs"
grep -q 'no frame begun' "$L/stderr.log" && say "the game HUNG (report in $L/stderr.log)"
say "game ended (rc=$rc). Saves: $DATA/7952987A/saves. Log: $L"
# a crash in the first 3 min of a start whose F10 menu file differs from the one the last good start (>= 60 s, no crash log)
# booted with -> the file is put aside and the game starts once more without it (some top settings crash the game while it starts).
# The 3 min count from the menu's first apply (the time stamp of the log line after 'menu: first settings apply'), not from the
# launch: a first start makes pipelines for ~7 min before the menu applies. No such line: from the launch.
mt() { local ts; ts=$(awk '/menu: first settings apply/ {f=1; next} f && /^20[0-9-]+T[0-9:.]+Z/ {print $1; exit}' "$L/stderr.log" 2>/dev/null)
  [ -n "$ts" ] && date -d "$ts" +%s 2>/dev/null || echo "$t0"; }
if [ -n "$PMS" ]; then el=$(( $(date +%s) - $(mt) )); cl=$(ls "$L"/*.crash.log 2>/dev/null | head -1)
  if [ -z "$cl" ] && [ "$el" -ge 60 ]; then echo "$PMS" > "$MOK.tmp" && mv "$MOK.tmp" "$MOK"
  elif [ -n "$cl" ] && [ "$el" -lt 180 ] && [ "$PMS" != "$(cat "$MOK" 2>/dev/null)" ] && [ -z "${PORT_MENU_RETRY:-}" ] && [ -f "$PMF" ]; then
    A=$PMF.crash-$(date +%Y%m%d-%H%M%S); mv "$PMF" "$A"; echo "menu retry: crash $el s after the menu applied, with new F10 menu settings, $PMF -> $A" >> "$L/settings.txt"
    say "!! the game CRASHED while starting with your new F10 menu settings: they are put aside ($A); starting again ONCE with the game's own settings (F10 can set them again)"
    pp_restore; sleep 5; PORT_MENU_RETRY=1 exec bash "$0" "$@"
  fi
fi
[ -t 0 ] && read -rp "Press Enter to close." _
exit 0

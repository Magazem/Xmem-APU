#!/bin/bash
# setup.sh [--game=DIR] [--proton=DIR] [--cache=DIR] [--into=DIR] [--no-start] : one-step setup of the Xmem-APU kit.
# In an unpacked kit: installs missing packages, does the root steps only if this machine needs them (one sudo prompt),
# downloads GE-Proton11-16 into the kit (sha512-checked), finds the game folder, runs play/port-install.sh, offers to start.
# Run again at any time (after a reboot it continues where it stopped). Without a kit next to it (e.g.
# bash <(curl -fsSL .../setup.sh)) it first downloads the kit into <--into, default ~>/xmem-apu-kit. Manual steps: SETUP.md.
set -u
KITVER=10.16; REPO=Magazem/Xmem-APU; PV=GE-Proton11-16
PSHA=ea6d7c8b0f9f1bda56d89887674491cdf23f197b23be6c559e932469c47216dd321ca2bc7d12d4f63bc985e2e9b390464749bbb421b7d30026fa4b8fda264822
say() { echo "== $*"; }; fail() { echo "!! $*"; exit 1; }
ask() { local a; { read -rp "$1" a < /dev/tty; } 2>/dev/null || { a=${2:-}; echo "(no terminal: '$a')" >&2; }; echo "$a"; }   # $2 = answer without a terminal
GAME=; PROTON=; CACHE=; INTO=$HOME; START=1
for a in "$@"; do case $a in --game=*) GAME=${a#*=};; --proton=*) PROTON=${a#*=};; --cache=*) CACHE=${a#*=};;
  --into=*) INTO=${a#*=};; --no-start) START=0;; *) fail "unknown option $a";; esac; done
K=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" 2>/dev/null && pwd)

# 0. no kit here: download and unpack the release, then continue with its own setup.sh
if [ ! -f "$K/play/port-install.sh" ]; then
  command -v zstd >/dev/null || { say "installing zstd (sudo)"; sudo apt-get install -y zstd || fail "could not install zstd"; }
  T=xmem-apu-kit-$KITVER.tar.zst; U=https://github.com/$REPO/releases/download/v$KITVER; mkdir -p "$INTO" || fail "cannot make $INTO"
  [ -e "$INTO/xmem-apu-kit" ] && fail "$INTO/xmem-apu-kit exists: run bash $INTO/xmem-apu-kit/setup.sh"
  say "downloading the kit $KITVER (~70 MB)"
  (cd "$INTO" && curl -fL --retry 3 -o "$T" "$U/$T" && curl -fsSL -o "$T.sha256" "$U/$T.sha256" && sha256sum -c "$T.sha256") || fail "kit download failed or damaged"
  tar --zstd -xf "$INTO/$T" -C "$INTO" && rm -f "$INTO/$T" "$INTO/$T.sha256" || fail "unpack failed"
  exec bash "$INTO/xmem-apu-kit/setup.sh" "$@"
fi
P=$K/play; cd "$K" || exit 1
say "Xmem-APU kit $KITVER in $K"
command -v apt-get >/dev/null || fail "this setup is for Ubuntu (apt); on other systems follow SETUP.md"

# 1. what needs root: packages, the game sandbox (user namespaces), the GPU memory limit (GTT)
R=$K/.setup-reboot
if [ -f "$R" ]; then [ "$(cat "$R")" = "$(cat /proc/sys/kernel/random/boot_id)" ] && fail "the GPU memory limit was raised: reboot, then run setup.sh again"; rm -f "$R"; fi
PK=(curl unzip zstd vulkan-tools python3-gi gir1.2-gtk-3.0 pipewire-bin libelf1t64 libexpat1 libxcb-dri3-0 libxcb-present0
  libxcb-randr0 libxcb-shm0 libxcb-sync1 libxcb-xfixes0 libx11-xcb1 libxshmfence1 libzstd1 zlib1g libbsd0 libcap2 libudev1)
MISS=(); for p in "${PK[@]}"; do dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'ok installed' || MISS+=("$p"); done
NS=0; unshare -rnm true 2>/dev/null || NS=1
source "$P/port-env.sh"; port_env
GTT=0; [ "$PE_CAP_S" = no ] && { [ -n "$PE_RAISE" ] || { port_env_report; fail "this machine has too little memory for the game"; }; GTT=1; }
ROOT=; [ ${#MISS[@]} -gt 0 ] && ROOT+="apt-get update -q && apt-get install -y ${MISS[*]} && "
[ $NS = 1 ] && ROOT+="bash $(printf %q "$P/port-userns.sh") && "
[ $GTT = 1 ] && ROOT+="bash $(printf %q "$P/port-gtt.sh") && "
if [ -n "$ROOT" ]; then
  say "this machine needs (root, once):"
  [ ${#MISS[@]} -gt 0 ] && echo "   - packages: ${MISS[*]}"
  [ $NS = 1 ] && echo "   - allow the game's sandbox (user namespaces) at every boot (play/port-userns.sh; undo: --undo)"
  [ $GTT = 1 ] && echo "   - raise the GPU memory limit (GTT) to $PE_RAISE MiB in GRUB, then one reboot (play/port-gtt.sh; undo: --undo)"
  case $(ask "Do this now with sudo? [Y/n] " n) in [nN]*) fail "stopped: do the steps above by hand (SETUP.md) or run setup.sh again";; esac
  sudo bash -c "${ROOT}true" || fail "a root step failed (see above)"
  [ $GTT = 1 ] && { cat /proc/sys/kernel/random/boot_id > "$R"; say "done. REBOOT now, then run: bash $K/setup.sh"; exit 0; }
else say "packages, game sandbox and GPU memory limit: already fine (no root needed)"; fi

# 2. GE-Proton11-16, inside the kit (sha512 of the release)
if [ -z "$PROTON" ]; then PROTON=$K/proton/$PV-x86_64
  if [ ! -x "$PROTON/files/bin/wine" ]; then
    [ "$(df --output=avail -BG "$K" | tail -1 | tr -dc 0-9)" -ge 3 ] || fail "need 3 GB free in $K for GE-Proton"
    say "downloading $PV (~500 MB)"; mkdir -p "$K/proton"; F=$K/proton/$PV-x86_64.tar.gz
    curl -fL --retry 3 -o "$F.part" "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$PV/$PV-x86_64.tar.gz" \
      && echo "$PSHA  $F.part" | sha512sum -c --status || { rm -f "$F.part"; fail "GE-Proton download failed or damaged"; }
    tar -xzf "$F.part" -C "$K/proton" && rm -f "$F.part" || fail "GE-Proton unpack failed"
  fi; fi

# 3. the game folder: searched in the usual places, asked only if none or several are found
if [ -z "$GAME" ]; then
  say "looking for the game (game_scarlett_master.exe; up to 2 minutes)"
  roots=(/mnt /media /run/media); for v in "$HOME/.steam/steam" "$HOME/.local/share/Steam"; do
    [ -f "$v/steamapps/libraryfolders.vdf" ] && while read -r d; do roots+=("$d"); done < <(sed -n 's/^\s*"path"\s*"\(.*\)"/\1/p' "$v/steamapps/libraryfolders.vdf"); done
  roots+=("$HOME")   # last: big homes are slow
  mapfile -t FOUND < <(timeout 120 find -H "${roots[@]}" -maxdepth 7 \( -name Windows -o -name 'Program Files*' -o -name ProgramData -o -name AppData \
    -o -name '$RECYCLE.BIN' -o -name .cache -o -name .git -o -name node_modules -o -name .cargo -o -name .rustup -o -name snap -o -name Trash \
    -o -name dosdevices -o -name xmem-apu-kit \) -prune -o -name game_scarlett_master.exe -print 2>/dev/null \
    | while read -r f; do d=$(dirname "$f"); [ -f "$d/shaders.rpf" ] && readlink -f "$d"; done | sort -u)
  if [ ${#FOUND[@]} = 1 ]; then GAME=${FOUND[0]}; say "game: $GAME"
  elif [ ${#FOUND[@]} = 0 ]; then GAME=$(ask "Game not found. Game folder (holds game_scarlett_master.exe): ")
  else for i in "${!FOUND[@]}"; do echo "   $((i+1)) ${FOUND[$i]}"; done; n=$(ask "Several game folders found: which one [1]? "); GAME=${FOUND[$(( ${n:-1} - 1 ))]:-}; fi
  [ -n "$GAME" ] || fail "no game folder"
fi

# 4. the shader cache (~17 GB): in the kit, unless that disk is too small or not a Linux disk
if [ -z "$CACHE" ]; then CACHE=$K/cache
  free=$(df --output=avail -BG "$K" | tail -1 | tr -dc 0-9); fs=$(stat -f -c %T "$K")
  if [ ! -s "$CACHE/cache/pipelines/known-pipelines.bin" ] && { [ "$free" -lt 25 ] || case $fs in fuse*|ntfs*|vfat|msdos|exfat) true;; *) false;; esac; }; then
    CACHE=$(ask "The shader cache needs ~25 GB on a Linux disk ($K: $free GB free, $fs). Folder for it: "); [ -n "$CACHE" ] || fail "no cache folder"; fi
fi

# 5. install (writes only inside the kit + menu entries) and check
say "installing"; bash "$P/port-install.sh" --game="$GAME" --proton="$PROTON" --cache="$CACHE" < /dev/null
[ $? = 0 ] || fail "not ready yet: fix the !! lines above, then run setup.sh again"
p=$(powerprofilesctl get 2>/dev/null) && say "power mode now: $p. The first two starts make the game's pipelines at full CPU load: the kit uses 'balanced' for that (from 'performance') and puts yours back; if the heat guard stops a start, start again (made pipelines are kept)"
say "ready. Start with the menu entry 'Port: play' or: bash $P/port-play.sh (options: SETUP.md section 8)"
say "first start ~10 min; the SECOND start makes ~90,000 pipelines once (~30 min on an 880M); later starts about a minute"
[ $START = 1 ] && case $(ask "Start the game now? [Y/n] " n) in [nN]*) ;; *) exec bash "$P/port-play.sh";; esac
exit 0

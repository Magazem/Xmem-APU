#!/bin/bash
# port-install.sh [--game=DIR] [--proton=DIR] [--cache=DIR] | --undo : set up the unpacked kit on this machine (no root needed).
# Asks for what is not given. Writes only inside the kit folder, plus four menu entries in ~/.local/share/applications.
#   xmem/run.conf (GAME, PROTON, WINE_PX), port.conf (PORT_CACHE), the RADV driver list (library_path = this kit), the vkBasalt
#   layer list (Proton's libvkbasalt.so), a fresh Wine prefix (wineboot -u as xmem's setup.sh step_prefix) + the 4 DLLs.
# Downloads (once, sha256-checked, the pins of xmem's setup.sh): DXC, DXVK's dxgi.dll, d3dcompiler_47.dll, AMD FidelityFX DLLs.
# The game folder is only checked for two files, never written. --undo removes all of the above and the launcher's own
# close-game key (GNOME custom shortcut 'xmem-apu-close'; no other shortcut is touched); saves (data/), the shader
# cache and logs stay (delete the kit folder for those).
set -u
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); K=${PORT_KIT:-$(dirname "$P")}; XM=$K/xmem
APPS=${XDG_DATA_HOME:-$HOME/.local/share}/applications
ICD=$XM/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json; VKJ=$K/vkbasalt/layer/vkBasalt.json; PFX=$XM/local/prefix
SO=$XM/deps/mesa-inst/lib/x86_64-linux-gnu/libvulkan_radeon.so; ICDRT=${ICD%.x86_64.json}-rt.x86_64.json; ICDMEM=${ICD%.x86_64.json}-mem.x86_64.json
fail() { echo "!! $*"; exit 1; }
if [ "${1:-}" = --undo ]; then
  pgrep -f '[v]ictory[-a-z0-9]*[.]exe[^ ]* run' >/dev/null && fail "the game runs: stop it first (port-stop.sh)"
  HB=org.gnome.settings-daemon.plugins.media-keys; HP=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/xmem-apu-close/
  cur=$(gsettings get $HB custom-keybindings 2>/dev/null)   # the launcher's close-game key: only our own entry, never another shortcut
  case $cur in *"'$HP'"*) gsettings set $HB custom-keybindings "$(python3 -c 'import ast,sys; print([p for p in ast.literal_eval(sys.argv[1]) if p != sys.argv[2]])' "$cur" "$HP")" &&
    gsettings reset-recursively "$HB.custom-keybinding:$HP" && echo "== removed the launcher's close-game key (its own GNOME shortcut only)";; esac
  rm -f "$APPS"/port-kit-{play,safe,stop,logs,launcher}.desktop "$XM/run.conf" "$K/port.conf" "$ICD" "$ICDRT" "$ICDMEM" "$VKJ" "$K/install-wine.log"; rm -rf "$PFX"
  echo "undone: menu entries, close-game key, settings, driver lists and the Wine prefix removed. Kept: $K/data (saves), the shader cache, $K/logs"; exit 0
fi
GAME=; PROTON=; CACHE=
for a in "$@"; do case $a in --game=*) GAME=${a#*=};; --proton=*) PROTON=${a#*=};; --cache=*) CACHE=${a#*=};; *) fail "unknown option $a";; esac; done
[ -n "$GAME" ] || read -rp "Game folder (holds game_scarlett_master.exe): " GAME
[ -n "$PROTON" ] || read -rp "GE-Proton folder (e.g. ~/proton/GE-Proton11-16): " PROTON
[ -n "$CACHE" ] || { read -rp "Shader cache folder, ~17 GB on a Linux disk [$K/cache]: " CACHE; CACHE=${CACHE:-$K/cache}; }
GAME=$(readlink -f "${GAME/#\~/$HOME}"); PROTON=$(readlink -f "${PROTON/#\~/$HOME}"); CACHE=$(readlink -m "${CACHE/#\~/$HOME}")
[ -f "$GAME/game_scarlett_master.exe" ] && [ -f "$GAME/shaders.rpf" ] || fail "$GAME does not hold game_scarlett_master.exe and shaders.rpf"
[ -x "$PROTON/files/bin/wine" ] && [ -x "$PROTON/files/lib/wine/x86_64-unix/wine-preloader" ] || fail "$PROTON is not an unpacked GE-Proton (files/bin/wine missing)"
case $(basename "$PROTON") in GE-Proton11-16*) ;; *) echo "== note: the kit was tested with GE-Proton11-16, this is $(basename "$PROTON")";; esac
mkdir -p "$CACHE" || fail "cannot make $CACHE"
printf 'PROTON=%s\nGAME=%s\nWINE_PX=%s\n' "$PROTON" "$GAME" "$K/bin/wine-px" > "$XM/run.conf"
printf 'PORT_CACHE=%s\n' "$CACHE" > "$K/port.conf"
sed "s|\"library_path\": *\"[^\"]*\"|\"library_path\": \"$SO\"|" "$ICD.in" > "$ICD"
sed "s|\"library_path\": *\"[^\"]*\"|\"library_path\": \"${SO%.so}-rt.so\"|" "$ICD.in" > "$ICDRT"   # --rt: RADV with the RT node test
sed "s|\"library_path\": *\"[^\"]*\"|\"library_path\": \"${SO%.so}-mem.so\"|" "$ICD.in" > "$ICDMEM"   # --seriesx-mem: -rt + RADV_PORT_APU_BUDGET
# third-party DLLs: fetched from their official places, never shipped (NOTICE.md)
fetch() { [ -f "$3" ] && echo "$2  $3" | sha256sum -c --status && return 0; mkdir -p "$(dirname "$3")"; echo "== downloading $(basename "$3")"
  curl -fL --retry 3 -sS -o "$3.part" "$1" && echo "$2  $3.part" | sha256sum -c --status || fail "download failed or not the expected file: $1"; mv "$3.part" "$3"; }
FX=https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/v2.4.0/Kits/FidelityFX/signedbin
fetch $FX/amd_fidelityfx_upscaler_dx12.dll aad4fccccb29084a655f9a4f9f613bd22c8c03fb4a0f8840148cc6543b4ccace "$K/fsr/amd_fidelityfx_upscaler_dx12.dll"
fetch $FX/amd_fidelityfx_framegeneration_dx12.dll e6843252f58b0341a0d80f6a20bc0d840643ee95bc48c22cac08745344577bb6 "$K/fsr/amd_fidelityfx_framegeneration_dx12.dll"
fetch $FX/amd_fidelityfx_loader_dx12.dll e2191d3c0828be45eb8affd4e3ec0378f2293adc345b772a7170edcf3b021ecb "$K/fsr/amd_fidelityfx_loader_dx12.dll"
fetch https://raw.githubusercontent.com/mozilla/fxc2/9aba9b11079303d5577e0e3eb455f4d00f3b5946/dll/d3dcompiler_47.dll 4432bbd1a390874f3f0a503d45cc48d346abc3a8c0213c289f4b615bf0ee84f3 "$K/dlls/d3dcompiler_47.dll"
if [ ! -f "$K/dlls/dxgi.dll" ]; then fetch https://github.com/doitsujin/dxvk/releases/download/v3.1.1/dxvk-3.1.1.tar.gz 40565b4a724aadc4433fa4e010b4b23916d9b1f1baeee64e17186db94f54e608 "$K/dl/dxvk.tar.gz"
  tar -xzf "$K/dl/dxvk.tar.gz" -C "$K/dlls" --strip-components 2 --wildcards '*/x64/dxgi.dll' || fail "dxgi.dll not in the DXVK archive"; fi
if [ ! -f "$XM/deps/dxc/dxil.dll" ]; then fetch https://github.com/microsoft/DirectXShaderCompiler/releases/download/v1.9.2609/dxc_2026_09_29.zip ad31b1fc8443175d204f77a611fdb3ef2ec42759bdc2f1167368de24a4a7e7f1 "$K/dl/dxc.zip"
  unzip -q -o -j "$K/dl/dxc.zip" 'bin?x64?dxcompiler.dll' 'bin?x64?dxil.dll' -d "$XM/deps/dxc" 2>/dev/null || [ -f "$XM/deps/dxc/dxil.dll" ] || fail "DXC unzip failed"; fi   # unzip warns (rc 1) on the zip's backslash paths, as xmem setup.sh:90
rm -rf "$K/dl"
VKL=$PROTON/files/lib/x86_64-linux-gnu/libvkbasalt.so
if [ -f "$VKL" ]; then sed "s|\"library_path\": *\"[^\"]*\"|\"library_path\": \"$VKL\"|" "$VKJ.in" > "$VKJ"; else rm -f "$VKJ"; echo "== no libvkbasalt.so in this Proton: sharpening (--sharpen) not available"; fi
# the Wine prefix, as xmem's setup.sh step_prefix (no personal drive links: only Wine's defaults)
source "$XM/env.sh"
if [ ! -f "$PFX/system.reg" ]; then
  echo "== making the Wine prefix (a minute)"
  mkdir -p "$XM/local"
  WINEDLLOVERRIDES='mscoree,mshtml=d;winemenubuilder.exe=d' WINESERVER="$WINESERVER_BIN" "$WINE_BIN" wineboot -u > "$K/install-wine.log" 2>&1
  "$WINESERVER_BIN" -w
  [ -f "$PFX/system.reg" ] || fail "Wine could not make the prefix: see $K/install-wine.log"
fi
mkdir -p "$PFX/drive_c/windows/system32" && install -m 644 "$K/dlls/"*.dll "$PFX/drive_c/windows/system32/" || fail "DLL copy failed"
mkdir -p "$APPS"
entry() { printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec=bash "%s" %s\nIcon=applications-games\nTerminal=true\nCategories=Game;\n' "$1" "$2" "$P/$3" "$4" > "$APPS/port-kit-$5.desktop"; }
entry "Port: play" "Start the game (Port kit)" port-play.sh "" play
printf '[Desktop Entry]\nType=Application\nName=Port: settings\nComment=Choose the settings and start the game\nExec=python3 "%s"\nIcon=applications-games\nTerminal=false\nCategories=Game;\n' "$P/port-launcher.py" > "$APPS/port-kit-launcher.desktop"
entry "Port: play (safe mode)" "Start the game with safe settings" port-play.sh --safe safe
entry "Port: stop" "Stop the game (once it has saved)" port-stop.sh "" stop
entry "Port: send logs" "Pack the last session's logs into one file on the Desktop" port-logs.sh "" logs
echo "== installed. Now the check:"; bash "$P/port-check.sh"

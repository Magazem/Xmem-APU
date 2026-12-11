#!/bin/bash
# make-kit.sh <out-dir> : build the Xmem-APU kit folder from a working Port machine (the kit10.17 file set).
# Reads ~/port-linux (exes, RADV, vkd3d, xmem scripts) and this repo (kit/play scripts, README, SETUP, LICENSE, NOTICE).
# Writes only <out-dir>. Never copies game files, saves, shader caches, the Wine prefix, GE-Proton or third-party DLLs
# (DXC, dxgi, d3dcompiler_47, FidelityFX: port-install.sh downloads them). Build paths in the binaries are renamed (same
# length) so no home folder name ships. Ends with MANIFEST.txt (sha256 of every file).
set -eu
W=$HOME/port-linux; X=$W/xmem; S=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); REPO=$(cd "$S/../.." && pwd); O=${1:?usage: make-kit.sh <out-dir>}
[ -e "$O" ] && { echo "$O exists: remove it first"; exit 1; }
D=$W/diag/victory.exe; M=$O/xmem/deps/mesa-inst
mkdir -p "$O"/{bin,dlls,play,vkbasalt/layer,xmem/tools,xmem/config} "$M/lib/x86_64-linux-gnu" "$M/share/vulkan/icd.d"
# exes (kit10.17: menu / RT / FSR 4 / FG lines, their KB/M twins, the car mask; each + 50-menu-caps, 60-apu-threads, 61-hair-rows, 62-hair-budget-cap) = patches/xmem chains (build.md)
while read -r kit src; do cp "$D.$src" "$O/bin/$kit.exe"; done <<'EOF'
victory menu185c-30c56bbfe9fc
victory-rt bvhmenu185c-c83519904765
victory-fsr4 fsr41kit185c-172e8db6dcbc
victory-fg fgd185c-d71c87a9ea84
victory-kbm kbm185c-379d7a0d9bb7
victory-rt-kbm bvhkbm185c-70436c4b6ce4
victory-fsr4-kbm fsr4kbm185c-a321929ce3a1
victory-fg-kbm fgdkbm185c-cbfda1fb2140
victory-fg-carmask fgdkbm185cmc-11ff4207ca47
EOF
cp "$W/stepB/radv/libvulkan_radeon.so.e84" "$M/lib/x86_64-linux-gnu/libvulkan_radeon.so"        # patches/mesa 01+02
cp "$W/stepB/radv/libvulkan_radeon.so.e140" "$M/lib/x86_64-linux-gnu/libvulkan_radeon-rt.so"    # + 03
cp "$W/stepB/radv/libvulkan_radeon.so.e144" "$M/lib/x86_64-linux-gnu/libvulkan_radeon-mem.so"   # + 04 (--seriesx-mem)
cp -a "$X/deps/mesa-inst/lib/x86_64-linux-gnu/"libdrm.so* "$X/deps/mesa-inst/lib/x86_64-linux-gnu/"libdrm_amdgpu.so* "$M/lib/x86_64-linux-gnu/"
cp -r "$X/deps/mesa-inst/share/drirc.d" "$M/share/"
cp "$X/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json" "$M/share/vulkan/icd.d/radeon_icd.x86_64.json.in"
cp "$W/stepB/vkd3d/d3d12.dll.e140" "$O/dlls/d3d12.dll"; cp "$W/stepB/vkd3d/d3d12core.dll.e140" "$O/dlls/d3d12core.dll"   # patches/vkd3d 01
cp "$X/run.sh" "$X/env.sh" "$O/xmem/"; cp "$X/tools/play-wine.sh" "$X/tools/port-gtt-guard.sh" "$X/tools/mute.sh" "$O/xmem/tools/"
cp "$X/config/"* "$O/xmem/config/"; cp "$W/stepB/wine-px" "$O/bin/wine-px"
cp "$W/vkbasalt/layer/vkBasalt.json" "$O/vkbasalt/layer/vkBasalt.json.in"
cp "$S"/port-*.sh "$S/heat-guard.sh" "$S/port-launcher.py" "$O/play/"
for f in native-keys.txt gi-l0.knobs gi-l2.knobs gi-l3.knobs; do cp "$W/play/$f" "$O/play/"; done
mkdir -p "$O/play/keys"; cp "$W/play/keys/"*.png "$O/play/keys/"
cp "$REPO/README.md" "$REPO/SETUP.md" "$REPO/LICENSE" "$REPO/NOTICE.md" "$REPO/kit/setup.sh" "$O/"
[ -s "$W/e124/game-sha256.txt" ] && cp "$W/e124/game-sha256.txt" "$O/play/"   # port-check.sh: is it the known game version
chmod +x "$O/setup.sh" "$O"/play/*.sh "$O/bin/wine-px" "$O/xmem/run.sh" "$O"/xmem/tools/*.sh
# build paths: /home/<user>/ -> /home/<placeholder of the same length>/ in every file (binaries keep their layout)
U=$(id -un); N=$(printf 'builder%*s' ${#U} '' | tr ' ' x | cut -c1-${#U})
find "$O" -type f -exec grep -l -F "/home/$U/" {} + 2>/dev/null | while read -r f; do
  perl -pi -e "s#/home/\Q$U\E/#/home/$N/#g" "$f"; echo "renamed build paths: ${f#$O/}"; done
left=$(grep -r -l -i -F "$U" "$O" || true); [ -z "$left" ] || { echo "!! user name still in: $left"; exit 1; }
(cd "$O" && find . -type f ! -name MANIFEST.txt | sort | xargs sha256sum > MANIFEST.txt)
echo "kit: $O ($(du -sh "$O" | cut -f1), $(wc -l < "$O/MANIFEST.txt") files)"

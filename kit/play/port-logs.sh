#!/bin/bash
# port-logs.sh : pack the last session's logs into one file to send (port-logs-<stamp>.tar.gz on the Desktop, else in the kit).
# Holds: settings.txt, the last 3,000 lines of the game's log, the kernel's GPU lines, heat guard, crash logs, the shader
# translation log tail, GPU reset dumps of that session, a fresh port-check.sh run and versions. Never: saves, caches, the
# Wine prefix, environment dumps. Before packing, the home folder, game folder and kit folder become ~, <GAME>, <KIT>, and the
# user and host names become <user>/<host>. It refuses to pack if either name is still found.
set -u
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); K=${PORT_KIT:-$(dirname "$P")}; XM=$K/xmem
fail() { echo "!! $*"; [ -t 0 ] && read -rp "Press Enter to close." _; exit 1; }
GAME=; [ -f "$XM/run.conf" ] && GAME=$(sed -n 's/^GAME=//p' "$XM/run.conf" | tail -1)
L=$(ls -d "$K/logs"/[0-9]*/ 2>/dev/null | sort | tail -1); L=${L%/}
[ -n "$L" ] || fail "no session logs in $K/logs yet: start the game once (port-play.sh)"
s=$(basename "$L"); T=$(mktemp -d); B=$T/port-logs-$s; mkdir -p "$B"
for f in settings.txt dmesg-amdgpu.txt heat.txt vkbasalt.conf; do [ -f "$L/$f" ] && cp "$L/$f" "$B/"; done
[ -f "$L/stderr.log" ] && tail -3000 "$L/stderr.log" > "$B/stderr-tail.log"
[ -f "$L/shaders.log" ] && tail -300 "$L/shaders.log" > "$B/shaders-tail.log"
cp "$L"/*.crash.log "$B/" 2>/dev/null
[ -d "$K/crashes/$s" ] && cp -r "$K/crashes/$s" "$B/gpu-reset-dumps"
bash "$P/port-check.sh" > "$B/port-check.txt" 2>&1
source "$P/port-env.sh"; port_env
{ echo "kit MANIFEST md5: $(md5sum 2>/dev/null < "$K/MANIFEST.txt" | cut -c1-12)"
  echo "kernel: $(uname -r)"; . /etc/os-release 2>/dev/null; echo "os: ${PRETTY_NAME:-?}"; echo "glibc: $(ldd --version 2>/dev/null | head -1 | grep -o '[0-9.]*$')"
  echo "kernel options (amdgpu/ttm): $(tr ' ' '\n' < /proc/cmdline | grep -E '^(amdgpu|ttm)\.' | tr '\n' ' ')"
  echo "proton: $(basename "$(sed -n 's/^PROTON=//p' "$XM/run.conf" 2>/dev/null | tail -1)")"
  echo "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2-)"
  port_env_report
  command -v vulkaninfo >/dev/null && VK_DRIVER_FILES=$XM/deps/mesa-inst/share/vulkan/icd.d/radeon_icd.x86_64.json LD_LIBRARY_PATH=$XM/deps/mesa-inst/lib/x86_64-linux-gnu \
    vulkaninfo --summary 2>/dev/null | grep -E 'deviceName|driverInfo|apiVersion|deviceID' | head -8
} > "$B/versions.txt"
# scrub: longest paths first, both the Linux form and Wine's Z:\ form (single and doubled backslashes)
host=$(hostname); args=()
for p in "$K" "$GAME" "$HOME"; do [ -n "$p" ] || continue
  case $p in "$K") r='<KIT>';; "$GAME") r='<GAME>';; *) r='~';; esac
  w1=${p//\//\\}; w2=${p//\//\\\\}
  args+=(-e "s#$(printf '%s' "$p" | sed 's/[#.[\*^$]/\\&/g')#$r#g" -e "s#$(printf '%s' "$w2" | sed 's/[#.[\*^$\\]/\\&/g')#$r#g" -e "s#$(printf '%s' "$w1" | sed 's/[#.[\*^$\\]/\\&/g')#$r#g")
done
# names as whole words only (a short name must not eat parts of ordinary words)
args+=(-e "s#\\b$(printf '%s' "$USER" | sed 's/[#.[\*^$]/\\&/g')\\b#<user>#gI" -e "s#\\b$(printf '%s' "$host" | sed 's/[#.[\*^$]/\\&/g')\\b#<host>#gI")
find "$B" -type f -exec sed -i "${args[@]}" {} +
left=$(find "$B" -type f | while read -r f; do sed 's/<user>//g; s/<host>//g' "$f" | grep -qIiw -e "$USER" -e "$host" && echo "$f"; done)
[ -z "$left" ] || { rm -rf "$T"; fail "not packed: your user or host name is still in $(echo "$left" | sed "s#$B/##" | tr '\n' ' ')(tell us, without the file)"; }
D=$(xdg-user-dir DESKTOP 2>/dev/null); [ -d "$D" ] && [ "$D" != "$HOME" ] || D=$K
tar -czf "$D/port-logs-$s.tar.gz" -C "$T" "port-logs-$s" && rm -rf "$T" || fail "packing failed"
echo "== log bundle: $D/port-logs-$s.tar.gz ($(du -h "$D/port-logs-$s.tar.gz" | cut -f1)). Look inside before you send it; nothing was sent."
[ -t 0 ] && read -rp "Press Enter to close." _
exit 0

#!/bin/bash
# port-env.sh (E124, 2026-12-06): what this machine is, and the memory settings derived from it. Sourced by port-play.sh and
# port-check.sh (function port_env); run directly it prints a report. Reads sysfs and /proc only, needs no root, changes nothing.
# Rule and calibration: Docs/research/2026-12-06-portable-kit.md section 3 (one machine: 880M, 4 GB carve-out, GTT 18 GiB).
# Tests: PORT_SIM_VRAM_MB, PORT_SIM_GTT_MB (default half of RAM, like the kernel), PORT_SIM_RAM_MB, PORT_SIM_GC (e.g. 11.5.1),
#        PORT_SIM_FREE_GB replace what is read. Any PORT_SIM_* set = simulated (the report says so).
# Output (variables): PE_CARD PE_GFX PE_VRAM PE_GTT PE_RAM PE_AVAIL (MiB) PE_SIM; per profile S, X, X4 (Series X 4K), XM (Series X
#   + more memory: RADV -mem with RADV_PORT_APU_BUDGET=1):
#   PE_CAP_<p> = MiB for VICTORY_CARD_BUDGET_MB, "none" (leave unset: the driver's own budget binds first) or "no" (refused);
#   PE_PEAK_<p> = expected GTT peak (MiB); PE_WHY_<p> = why refused; PE_RAISE = GTT (MiB) that would make a refused profile fit, or empty;
#   PE_DEF_PROFILE (seriess|seriesx), PE_DEF_XMEM (1 = Series X + more memory), PE_DEF_TEX, PE_DEF_GI = per-machine defaults.
# Tested class (RAM seen + carve-out <= 36 GiB, our 32 GB machine): caps never above the tested S 10240, X/X4 7168, XM 10240.
# Bigger machines: the rule's own caps, and Series X + more memory by default [untested on real big hardware].

# Calibration on our 880M (MiB). The desktop's share of the carve-out: gnome-shell 0.36 + Xwayland 0.08 GiB (+ margin) of 4 GiB, game 3.47 GiB
# (xmem-e72-card-mb.patch header). T = GTT a profile needs besides the budget's overflow out of the carve-out:
#   S : peak ~= budget + 5.2 GB (HANDOFF 12-05 22:20)            -> 5,320 + 3,482 = 8,800
#   X : peaks 15,159 / 15,398 at cap 7,168, 1080p out (E119, E112) -> 15,398 - 7,168 + 3,482 = 11,712 (11,800)
#   X4: peak 16,194 at cap 7,168, 4K out (E112 sx2)                -> 16,194 - 7,168 + 3,482 = 12,508
PE_DESK=614; PE_T_S=8800; PE_T_X=11800; PE_T_X4=12508; PE_MARGIN=1024; PE_GUARD=95; PE_MINCAP=4096; PE_OS_KEEP=9216
PE_TESTED_MB=36864; PE_BIG_MB=45056   # RAM seen + carve-out: <= 36 GiB = tested (32 GB) class; >= 44 GiB = a 48 GB machine or more
PE_GTT_KEEP=7168   # a GTT raise leaves 7 GiB of the RAM Linux sees: 20 GiB on our 32 GB machine (27 GiB seen), the tested value

port_env() {
  local d sys=/sys p t l b heap vg peak g2 pin
  PE_SIM=; for v in VRAM_MB GTT_MB RAM_MB GC FREE_GB; do eval "[ -n \"\${PORT_SIM_$v:-}\" ]" && PE_SIM=1; done
  PE_CARD=; for d in "$sys"/class/drm/card*/device; do
    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x1002 ] && [ -r "$d/mem_info_gtt_total" ] && { PE_CARD=$d; break; }; done
  PE_RAM=${PORT_SIM_RAM_MB:-$(awk '/^MemTotal/{print int($2/1024)}' /proc/meminfo)}
  PE_AVAIL=$(awk '/^MemAvailable/{print int($2/1024)}' /proc/meminfo)
  PE_VRAM=${PORT_SIM_VRAM_MB:-0}; [ -z "${PORT_SIM_VRAM_MB:-}" ] && [ -n "$PE_CARD" ] && PE_VRAM=$(( $(cat "$PE_CARD/mem_info_vram_total") >> 20 ))
  if [ -n "${PORT_SIM_GTT_MB:-}" ]; then PE_GTT=$PORT_SIM_GTT_MB
  elif [ -n "${PORT_SIM_RAM_MB:-}" ] || [ -z "$PE_CARD" ]; then PE_GTT=$(( PE_RAM / 2 ))
  else PE_GTT=$(( $(cat "$PE_CARD/mem_info_gtt_total") >> 20 )); fi
  local gc=${PORT_SIM_GC:-}; [ -z "$gc" ] && [ -n "$PE_CARD" ] && [ -r "$PE_CARD/ip_discovery/die/0/GC/0/major" ] && {
    d=$PE_CARD/ip_discovery/die/0/GC/0; gc=$(cat "$d/major").$(cat "$d/minor").$(cat "$d/revision"); }
  PE_GC=$gc; PE_GFX=; [ -n "$gc" ] && PE_GFX=$(IFS=.; set -- $gc; printf 'gfx%d%d%x' "$1" "$2" "$3")
  PE_FREE_GB=${PORT_SIM_FREE_GB:-}
  vg=$(( PE_VRAM > PE_DESK ? PE_VRAM - PE_DESK : 0 )); l=$(( PE_GTT * PE_GUARD / 100 )); heap=$(( 2 * (PE_VRAM + PE_GTT) / 3 ))
  PE_RAISE=
  for p in S X X4; do eval "t=\$PE_T_$p"
    b=$(( vg + l - t - PE_MARGIN )); b=$(( b / 1024 * 1024 ))   # whole GiB, down
    if [ $(( t + PE_MARGIN )) -gt "$l" ] || [ "$b" -lt "$PE_MINCAP" ]; then
      eval "PE_CAP_$p=no PE_PEAK_$p="
      if [ $(( t + PE_MARGIN )) -gt "$l" ]; then eval "PE_WHY_$p=\"needs \$(( t + PE_MARGIN )) MiB of GTT, the guard stops at \$l\""
      else eval "PE_WHY_$p=\"the card cap would be \$b MiB, under \$PE_MINCAP\""; fi
      # a GTT raise to RAM - 7 GiB (PE_GTT_KEEP): would the profile fit then?
      g2=$(( (PE_RAM - PE_GTT_KEEP) / 1024 * 1024 ))
      [ "$g2" -gt $(( PE_GTT + 2048 )) ] && [ $(( t + PE_MARGIN )) -le $(( g2 * PE_GUARD / 100 )) ] && \
        [ $(( (vg + g2 * PE_GUARD / 100 - t - PE_MARGIN) / 1024 * 1024 )) -ge "$PE_MINCAP" ] && PE_RAISE=$g2
      continue; fi
    # tested class: never above the tested caps (S 10240: our 880M at GTT 20 GiB, the Series S console has 10 GB; X/X4 7168: E112/E119)
    [ $(( PE_RAM + PE_VRAM )) -le "$PE_TESTED_MB" ] && { pin=10240; [ "$p" = S ] || pin=7168; [ "$b" -gt "$pin" ] && b=$pin; }
    peak=$(( (b > vg ? b - vg : 0) + t ))
    if [ "$b" -ge "$heap" ]; then eval "PE_CAP_$p=none"; peak=$(( (heap > vg ? heap - vg : 0) + t )); else eval "PE_CAP_$p=$b"; fi
    eval "PE_PEAK_$p=$peak PE_WHY_$p="
    [ $(( peak + PE_OS_KEEP )) -le "$PE_RAM" ] || eval "PE_CAP_$p=no PE_WHY_$p=\"expected peak \$peak MiB + 9 GiB for Linux and the game do not fit in \$PE_RAM MiB of RAM\""
  done
  # Series X + more memory (XM): the RADV budget gets all free memory, still bound to it. Tested class: 10240 wherever Series X fits
  # (the owner's line, sessions at GTT 18 and 20 GiB); bigger machines: Series X's rule value
  PE_CAP_XM=$PE_CAP_X PE_PEAK_XM=$PE_PEAK_X PE_WHY_XM=$PE_WHY_X
  [ $(( PE_RAM + PE_VRAM )) -le "$PE_TESTED_MB" ] && [ "$PE_CAP_X" != no ] && PE_CAP_XM=10240 PE_PEAK_XM=$(( (10240 > vg ? 10240 - vg : 0) + PE_T_X ))
  PE_DEF_PROFILE=seriess PE_DEF_XMEM=0 PE_DEF_TEX=1024 PE_DEF_GI=0   # the 880M's (owner-tuned) defaults
  [ "$PE_GFX" = gfx1151 ] && PE_DEF_TEX=2048 PE_DEF_GI=1   # Strix Halo (40 CU) [inference, untested]
  { [ "$PE_GFX" = gfx1151 ] || [ $(( PE_RAM + PE_VRAM )) -ge "$PE_BIG_MB" ]; } && [ "$PE_CAP_XM" != no ] && PE_DEF_PROFILE=seriesx PE_DEF_XMEM=1
  return 0
}

port_env_report() {
  local p n
  echo "machine$([ -n "$PE_SIM" ] && echo ' (SIMULATED)'): ${PE_GFX:-unknown GPU} (GC ${PE_GC:-?}), card ${PE_CARD:-none}"
  echo "memory : carve-out (VRAM) $PE_VRAM MiB, GTT limit $PE_GTT MiB (guard stops at $(( PE_GTT * PE_GUARD / 100 ))), RAM seen by Linux $PE_RAM MiB, available now $PE_AVAIL MiB"
  for p in S X XM X4; do case $p in S) n="Series S       ";; X) n="Series X       ";; XM) n="Series X + mem ";; X4) n="Series X 4K out";; esac
    eval "c=\$PE_CAP_$p k=\$PE_PEAK_$p w=\$PE_WHY_$p"
    case $c in no) echo "$n: not possible ($w)";; none) echo "$n: OK, no card cap needed (expected GTT peak $k MiB)";;
      *) echo "$n: OK, card cap $c MiB (expected GTT peak $k MiB)";; esac; done
  [ "$PE_CAP_S" = no ] && [ -z "$PE_RAISE" ] && echo "this machine has too little memory for the game (even Series S needs ~$(( (PE_T_S + PE_MARGIN + PE_OS_KEEP) / 1024 )) GiB of RAM seen by Linux, with a GTT limit to match)"
  [ -n "$PE_RAISE" ] && echo "GTT raise: port-gtt.sh to $PE_RAISE MiB would allow the profiles marked 'not possible' (needs sudo + reboot; --undo)"
  echo "defaults: $PE_DEF_PROFILE$([ "$PE_DEF_XMEM" = 1 ] && echo ' + more memory'), textures $PE_DEF_TEX, lighting level $PE_DEF_GI"
}

[ "${BASH_SOURCE[0]}" = "$0" ] && { port_env; port_env_report; }
true

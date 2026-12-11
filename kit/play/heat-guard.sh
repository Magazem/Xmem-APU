#!/bin/bash
# heat-guard.sh <seconds> <log> : the play kit's heat guard (E77 2026-12-03, Lead's rule of 13:00 = stepB/e69/e69-watch.sh): every 2 s
# reads Tctl (k10temp) and the GPU edge (amdgpu); closes the game if the hotter one is > 90 C for 15 s in a row (8 samples) or > 95 C
# at once (chip limit THM 100 C). Loading bursts of a few seconds up to ~89 C (seen with the 40 W limit) no longer end a session.
# Lead 2026-12-03 20:30: sustained threshold 85 -> 90 C (owner session 19:39-20:23 at 40 W ended at Tctl 86 for 16 s).
# Writes only when it acts ('killing ...' line, play-linux.sh shows it as HEAT GUARD).
# Kit copy (E175): the kill pattern also matches the kit's exe names (victory-rt.exe, victory-fg-carmask.exe, ...), and the > 95 C
# kill needs 2 samples in a row (4 s): single 2-s Tctl spikes of 96-98 C at load and pipeline-make starts ended 2 of 2 first starts.
end=$((SECONDS+$1)); LOG=$2; hot=0; vhot=0
while ((SECONDS<end)); do
  tc=0; te=0
  for h in /sys/class/hwmon/hwmon*; do case $(cat $h/name 2>/dev/null) in
    k10temp) tc=$(( $(cat $h/temp1_input 2>/dev/null || echo 0)/1000 ));;
    amdgpu) te=$(( $(cat $h/temp1_input 2>/dev/null || echo 0)/1000 ));; esac; done
  t=$(( tc > te ? tc : te ))
  if ((t > 90)); then hot=$((hot+1)); else hot=0; fi
  if ((t > 95)); then vhot=$((vhot+1)); else vhot=0; fi
  if ((vhot >= 2)) || ((hot >= 8)); then
    echo "$(date +%T) killing the game at $t C (Tctl $tc, edge $te; $hot samples > 90 C, $vhot > 95 C in a row)" >> "$LOG"
    pkill wineserver; pkill -f "[v]ictory[-a-z0-9]*[.]exe"; exit 1; fi
  sleep 2
done
echo "$(date +%T) exits, no kill" >> "$LOG"

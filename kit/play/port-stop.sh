#!/bin/bash
# port-stop.sh : stop the game started by port-play.sh (= play/play-stop.sh with the kit's own paths). Safe once the game has saved.
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); K=${PORT_KIT:-$(dirname "$P")}; XM=$K/xmem
pkill -f '[v]ictory[-a-z0-9]*[.]exe' 2>/dev/null
source "$XM/env.sh"
WINEPREFIX=$XM/local/prefix timeout 5 "$WINESERVER_BIN" -k 2>/dev/null
pkill wineserver 2>/dev/null   # run.sh's user namespace hides the server socket from '-k' here
sleep 2
for p in $(pgrep -f 'C:\\windows\\'); do tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -qx "WINEPREFIX=$XM/local/prefix" && kill -9 $p; done
pgrep -f '[v]ictory[-a-z0-9]*[.]exe' >/dev/null && { sleep 3; pkill -9 -f '[v]ictory[-a-z0-9]*[.]exe'; }
echo "stopped"

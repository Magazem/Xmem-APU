#!/bin/bash
# port-gtt.sh [--size=MiB] | --undo : raise the graphics driver's memory ceiling (GTT) so a refused profile fits (sudo, then reboot).
# The size comes from port-env.sh (the raise it suggests = RAM seen by Linux - 7 GiB: 20 GiB on a 32 GB machine, the tested value) unless
# --size is given. Kernel options ttm.pages_limit + ttm.page_pool_size (amdgpu takes its GTT size from ttm's pages_limit), set in
# GRUB_CMDLINE_LINUX_DEFAULT of /etc/default/grub (Ubuntu's GRUB). First backup: /etc/default/grub.port-before-gtt.
# Undo: sudo bash port-gtt.sh --undo ; reboot. (Generalised from the owner's play/gtt-size-install.sh, fixed 18 GiB there.)
# Test only: PORT_GRUB=<file> edits that file instead, without root and without update-grub.
set -eu
P=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
F=${PORT_GRUB:-/etc/default/grub}; B=$F.port-before-gtt; T=${PORT_GRUB:+test}
fail() { echo "!! $*"; exit 1; }
[ -n "$T" ] || [ "$(id -u)" = 0 ] || fail "run with sudo: sudo bash $0 $*"
[ -n "$T" ] || command -v update-grub >/dev/null || fail "no update-grub here (not Ubuntu's GRUB): add ttm.pages_limit=<MiB*256> ttm.page_pool_size=<MiB*256> to the kernel options by hand"
grub() { [ -n "$T" ] && echo "(test: update-grub skipped)" || update-grub; }
if [ "${1:-}" = --undo ]; then [ -f "$B" ] || fail "nothing to undo ($B missing)"; cp "$B" "$F"; grub; echo "undone: reboot"; exit 0; fi
source "$P/port-env.sh"; port_env
S=${PE_RAISE:-}; case ${1:-} in --size=*) S=${1#*=};; '') ;; *) fail "unknown option $1";; esac
[ -n "$S" ] || { port_env_report; echo "no GTT raise suggested: every profile that a raise could help already fits, or none would fit even then"; exit 0; }
[[ $S =~ ^[0-9]+$ ]] || fail "--size=$S: MiB expected"
[ "$S" -le $(( PE_RAM - PE_GTT_KEEP )) ] || fail "$S MiB would leave Linux less than 7 GiB of the $PE_RAM MiB RAM"
[ "$S" -ge 4096 ] || fail "$S MiB is too small"
pages=$(( S * 256 ))
grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' "$F" || fail "no GRUB_CMDLINE_LINUX_DEFAULT line in $F"
[ -f "$B" ] || cp "$F" "$B"
sed -i -E '/^GRUB_CMDLINE_LINUX_DEFAULT=/{s/ ?ttm\.(pages_limit|page_pool_size)=[0-9]+//g; s/"$/ ttm.pages_limit='$pages' ttm.page_pool_size='$pages'"/; s/=" /="/}' "$F"
grep '^GRUB_CMDLINE_LINUX_DEFAULT=' "$F"
grub
echo "OK: now reboot. Then the GTT limit should read $S MiB: port-env.sh (or cat ${PE_CARD:-/sys/class/drm/cardN/device}/mem_info_gtt_total = $(( S * 1048576 )))"

#!/bin/bash
# port-userns.sh | --undo : allow the game's sandbox (unprivileged user namespaces; run.sh starts the game under 'unshare -rnm')
# at every boot (sudo). Ubuntu 24.04+ blocks these by default through AppArmor (kernel.apparmor_restrict_unprivileged_userns=1);
# this file sets it to 0 for the whole machine, which undoes that Ubuntu hardening for every program. The alternative without
# a permanent change: 'sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0' once per boot (port-check.sh says when).
# Undo: sudo bash port-userns.sh --undo (removes the file, back to Ubuntu's 1 at once). (From the owner's boot-setup-install.sh:16.)
# Test only: PORT_SYSCTL_DIR=<dir> writes there, without root and without sysctl.
set -eu
D=${PORT_SYSCTL_DIR:-/etc/sysctl.d}; F=$D/60-port-userns.conf; T=${PORT_SYSCTL_DIR:+test}; K=kernel.apparmor_restrict_unprivileged_userns
fail() { echo "!! $*"; exit 1; }
[ -n "$T" ] || [ "$(id -u)" = 0 ] || fail "run with sudo: sudo bash $0 $*"
if [ "${1:-}" = --undo ]; then rm -f "$F"; [ -n "$T" ] || sysctl -qw "$K=1" 2>/dev/null || true; echo "undone ($F removed)"; exit 0; fi
[ -n "$T" ] || [ -e /proc/sys/kernel/apparmor_restrict_unprivileged_userns ] || { echo "this kernel has no $K: nothing to do"; exit 0; }
echo "$K = 0" > "$F"
[ -n "$T" ] || sysctl -q --system
echo "OK: $F written"; [ -n "$T" ] || { [ -n "${SUDO_USER:-}" ] && su - "$SUDO_USER" -c 'unshare -rnm true' && echo "OK  game sandbox allowed" || echo "!!  sandbox still blocked"; }

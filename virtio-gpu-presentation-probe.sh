#!/bin/bash
# SPDX-License-Identifier: MIT
# virtio-gpu-presentation-probe.sh: host-side display-presentation probe for libvirt/QEMU
# guests with GL displays (virtio-vga-gl / virtio-gpu-gl with blob=on), where both
# `virsh screenshot` and QMP screendump fail with "no surface" (blob resources scan
# out via dmabuf; there is no main-memory surface to dump).
#
# Counts QEMU virtio_gpu_cmd_res_flush trace events (the guest-to-host "present
# this rectangle" command) over a measurement window while a damage generator runs in
# the guest session. A session that renders but never presents produces zero events
# while in-guest screenshots look perfect. Calibration from the origin case (see
# README): presenting is ~1800 events/30 s, broken is 0. Idle desktops are static,
# so the damage generator is not optional.
#
# Usage:  virtio-gpu-presentation-probe.sh <vm-name> <guest-ssh> [label] [window-seconds]
# Output: "<label> FLUSHES=<n> RATE=<n>/s SESSION=<up|down>"
# Exit:   0 presenting (>= THRESHOLD events), 1 not presenting, 2 setup/session error
#         (fits `git bisect run`: 0=good, 1=bad; wrap exit 2 into 125 for skip)
#
# Environment overrides:
#   VIRSH_URI     libvirt URI for trace arming          (default qemu:///system)
#   QEMU_LOG      QEMU log file to read                 (default /var/log/libvirt/qemu/<vm>.log)
#   SESSION_PROC  process that marks the session as up  (default kwin_x11)
#   XAUTH_GLOB    guest glob for the session xauthority (default /tmp/xauth_*, SDDM's)
#   DAMAGE_CMD    guest command generating screen damage for the window; the default
#                 drives glxgears on X11 DISPLAY=:0 via XAUTH_GLOB. Must outlive the
#                 window: use `timeout <window+2>` matching your window-seconds. For
#                 a Wayland guest session point it inside the session, e.g.:
#                 DAMAGE_CMD='sudo -u me env WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 timeout 32 eglgears_wayland'
#   THRESHOLD     events/window counted as presenting (default 100). This is
#                 per-WINDOW, not per-second: a presenting session measures
#                 ~60/s, so scale THRESHOLD down for windows under ~5 s.
#
# Do not run two probes against the same VM concurrently: the trace event is
# per-domain, and whichever probe exits first disarms it mid-window for the other.
#
# One-time host setup (the only step the script cannot do for itself):
#   sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm>.log
# The ACL is per-inode: virtlogd recreates the file on reopen (VM restart, log
# reopen), which silently drops it; re-grant when the probe exits 2. Trace arming
# is done by the script on every run; trace state dying with the QEMU process is
# therefore harmless.
set -u
# Exit 1 is a verdict, so a wrong call must not end with it.
if [ $# -lt 2 ] || [ -z "$1" ] || [ -z "$2" ]; then
  echo "Usage: $0 <vm-name> <guest-ssh> [label] [window-seconds]" >&2; exit 2
fi
VM=$1
GUEST=$2
LABEL=${3:-$VM}
WIN=${4:-30}
case $WIN in ''|*[!0-9]*|0*) echo "ERROR: window-seconds must be a positive integer (got '$WIN')" >&2; exit 2;; esac
VIRSH_URI=${VIRSH_URI:-qemu:///system}
LOG=${QEMU_LOG:-/var/log/libvirt/qemu/$VM.log}
SESSION_PROC=${SESSION_PROC:-kwin_x11}
XAUTH_GLOB=${XAUTH_GLOB:-/tmp/xauth_*}
THRESHOLD=${THRESHOLD:-100}
[ -n "${DAMAGE_CMD:-}" ] && DAMAGE_CMD_OVERRIDDEN=1  # empty string = use the default
DAMAGE_CMD=${DAMAGE_CMD:-"XAUTH=\$(ls -t $XAUTH_GLOB 2>/dev/null | head -1); DISPLAY=:0 XAUTHORITY=\$XAUTH timeout $((WIN+2)) glxgears"}


case $THRESHOLD in ''|*[!0-9]*) echo "ERROR: THRESHOLD must be a number (got '$THRESHOLD')" >&2; exit 2;; esac

[ -r "$LOG" ] || { echo "ERROR: $LOG not readable (setfacl needed, see header)" >&2; exit 2; }

# fail-fast guest reachability check: distinguish "unreachable" from "no session"
if ! ssh -o ConnectTimeout=5 -o BatchMode=yes "$GUEST" true 2>/dev/null; then
  echo "ERROR: guest $GUEST unreachable over ssh (or no key-based auth; the probe needs it)" >&2; exit 2
fi

# arm the trace event (idempotent), disarm on exit so the QEMU log stops growing
if ! virsh --connect "$VIRSH_URI" qemu-monitor-command --hmp "$VM" \
      "trace-event virtio_gpu_cmd_res_flush on" >/dev/null 2>&1; then
  echo "ERROR: cannot arm trace event on $VM via $VIRSH_URI" >&2; exit 2
fi
trap 'virsh --connect "$VIRSH_URI" qemu-monitor-command --hmp "$VM" "trace-event virtio_gpu_cmd_res_flush off" >/dev/null 2>&1' EXIT
trap 'exit 130' INT TERM  # so the EXIT trap disarms the trace on Ctrl-C too

# wait for the graphical session (up to 60 s)
echo "waiting for guest session ($SESSION_PROC, up to 60 s)..." >&2
up=down
for _ in $(seq 30); do
  # shellcheck disable=SC2029  # client-side expansion of SESSION_PROC is intended
  if ssh "$GUEST" "pgrep -x $SESSION_PROC >/dev/null" 2>/dev/null; then up=up; break; fi
  sleep 2
done
echo "session $up; settling 10 s..." >&2
sleep 10  # settle: let the login-transition flush burst pass

# damage generator for the whole window. The default generator's failure would be
# silent (backgrounded, output discarded) and an idle desktop measures ~0 flushes,
# indistinguishable from broken, so pre-flight it when it is the default.
if [ -z "${DAMAGE_CMD_OVERRIDDEN:-}" ]; then
  # shellcheck disable=SC2029  # client-side expansion of XAUTH_GLOB is intended
  if ! ssh "$GUEST" "command -v glxgears >/dev/null && ls -t $XAUTH_GLOB >/dev/null 2>&1"; then
    echo "ERROR: default damage generator cannot run in guest (glxgears missing, or no xauth matching $XAUTH_GLOB); a healthy idle desktop would read as broken. Install mesa-demos or set DAMAGE_CMD." >&2
    exit 2
  fi
fi
# shellcheck disable=SC2029  # client-side expansion of DAMAGE_CMD is intended
ssh "$GUEST" "($DAMAGE_CMD) >/dev/null 2>&1 &" 2>/dev/null
sleep 1

echo "measuring ${WIN}s window..." >&2
start=$(wc -l < "$LOG")
sleep "$WIN"
end=$(wc -l < "$LOG")
# catches shrinkage only; a rotate-then-regrow past $start inside one window would
# miscount silently (narrow enough to accept, but know it exists)
if [ "$end" -lt "$start" ]; then
  echo "ERROR: $LOG shrank during the window (rotated/truncated), rerun" >&2; exit 2
fi
n=$(sed -n "$((start+1)),${end}p" "$LOG" | grep -c virtio_gpu_cmd_res_flush)

echo "$LABEL FLUSHES=$n RATE=$((n/WIN))/s SESSION=$up"
[ "$up" = up ] || exit 2
[ "$n" -ge "$THRESHOLD" ]

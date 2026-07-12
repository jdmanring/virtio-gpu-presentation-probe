#!/bin/bash
# SPDX-License-Identifier: MIT
# vm-presentation-probe.sh — objective host-side display-presentation probe for
# libvirt/QEMU guests with GL displays (virtio-vga-gl blob=on + egl-headless),
# where BOTH `virsh screenshot` and QMP screendump fail with "no surface"
# (blob resources scan out via dmabuf; no main-memory surface to dump).
#
# Idea: count virtio_gpu_cmd_res_flush trace events at the QEMU boundary —
# the literal "guest asks host to present this rectangle" command. A session
# that renders but never presents (e.g. the XLibre git-master regression,
# ledger 10d) produces ZERO flushes while in-guest screenshots look perfect.
# Calibration on chimera (2026-07-12): working session + glxgears = 1801
# flushes/30s; broken session = 0. Idle desktops are static — ALWAYS run a
# damage generator (glxgears) during the window.
#
# One-time setup:
#   HOST:  sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm>.log
#          (virtlogd recreates the file on reopen: the per-inode ACL dies even
#          without a VM restart — re-grant before each probe session)
#   HOST:  virsh qemu-monitor-command --hmp <vm> "trace-event virtio_gpu_cmd_res_flush on"
#          (trace state dies with the QEMU process — re-arm after power cycle)
#   GUEST: glxgears installed (mesa-demos/mesa-utils); sshd root key.
#
# Usage: vm-presentation-probe.sh <vm-name> <guest-ssh> [label] [window-seconds]
# Output: "<label> FLUSHES=<n> SESSION=<up|down>"
# Exit:   0 presenting (>= THRESHOLD events), 1 not presenting, 2 setup error
#         (fits git bisect run: 0=good, 1=bad; use 125 wrapper for skip)
# Env:    SESSION_PROC  process that marks the session as up (default kwin_x11)
#         THRESHOLD     events/window counted as presenting (default 100)
set -u
VM=${1:?vm name}
SESSION_PROC=${SESSION_PROC:-kwin_x11}
THRESHOLD=${THRESHOLD:-100}
GUEST=${2:?guest ssh target, e.g. root@192.168.122.21}
LABEL=${3:-$VM}
WIN=${4:-30}
LOG=/var/log/libvirt/qemu/$VM.log
[ -r "$LOG" ] || { echo "ERROR: $LOG not readable (setfacl needed)" >&2; exit 2; }

# wait for an X/graphical session (kwin_x11 today; extend for other WMs)
up=down
for i in $(seq 30); do
  if ssh "$GUEST" "pgrep -x $SESSION_PROC >/dev/null" 2>/dev/null; then up=up; break; fi
  sleep 2
done
sleep 10  # settle: let login-transition flush burst pass
ssh "$GUEST" "XAUTH=\$(ls -t /tmp/xauth_* 2>/dev/null | head -1); DISPLAY=:0 XAUTHORITY=\$XAUTH timeout $((WIN+2)) glxgears >/dev/null 2>&1 &" 2>/dev/null
sleep 1
start=$(wc -l < "$LOG")
sleep "$WIN"
end=$(wc -l < "$LOG")
n=$(sed -n "$((start+1)),${end}p" "$LOG" | grep -c virtio_gpu_cmd_res_flush)
echo "$LABEL FLUSHES=$n SESSION=$up"
[ "$up" = up ] || exit 2
[ "$n" -ge "$THRESHOLD" ]

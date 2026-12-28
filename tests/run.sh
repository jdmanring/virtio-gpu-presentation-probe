#!/bin/bash
# SPDX-License-Identifier: MIT
# Tests every exit code without a virtual machine: `ssh` and `virsh` are replaced by stand-ins.
# Usage: tests/run.sh    Takes about a minute, because the probe waits for a session to settle.
set -u
cd "$(dirname "$0")/.." || exit 2
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export QEMU_LOG=$T/vm.log PATH="$T/bin:$PATH" FLUSHES=0 SESSION=up REACHABLE=yes ARMS=yes GLXGEARS=yes
mkdir "$T/bin"
: > "$QEMU_LOG"
cat > "$T/bin/virsh" <<'EOF'
#!/bin/bash
echo "$*" >> "$QEMU_LOG.virsh"
[ "$ARMS" = yes ]
EOF
cat > "$T/bin/ssh" <<'EOF'
#!/bin/bash
[ "$REACHABLE" = yes ] || exit 255
case "$*" in
  *pgrep*) [ "$SESSION" = up ] ;;
  *"command -v glxgears"*) [ "$GLXGEARS" = yes ] ;;
  *glxgears*) (sleep 2; for _ in $(seq "$FLUSHES"); do echo virtio_gpu_cmd_res_flush; done >> "$QEMU_LOG") > /dev/null 2>&1 & ;;
esac
EOF
chmod +x "$T/bin/virsh" "$T/bin/ssh"
failed=0
check() { # <name> <wanted exit code> <wanted text> <arguments...>
  local name=$1 want=$2 text=$3 out rc
  shift 3
  out=$(./virtio-gpu-presentation-probe.sh "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ] && [[ $out == *"$text"* ]]; then echo "ok      $name"
  else echo "FAILED  $name: exit $rc, wanted $want with '$text'"; echo "$out"; failed=1; fi
}
check "no arguments" 2 "Usage:"
check "one argument" 2 "Usage:" vm
check "window of 0 seconds" 2 "positive integer" vm guest label 0
check "window with a leading zero" 2 "positive integer" vm guest label 08
THRESHOLD=many check "threshold is no number" 2 "THRESHOLD must be" vm guest
QEMU_LOG=$T/none check "log cannot be read" 2 "not readable" vm guest
REACHABLE=no check "guest does not answer" 2 "unreachable" vm guest
ARMS=no check "trace event cannot be switched on" 2 "cannot arm" vm guest
GLXGEARS=no check "no glxgears in the guest" 2 "glxgears missing" vm guest
FLUSHES=150 check "presenting" 0 "FLUSHES=150 RATE=37/s SESSION=up" vm guest label 4
FLUSHES=0 check "not presenting" 1 "FLUSHES=0 RATE=0/s SESSION=up" vm guest label 4
if [ "$(tail -1 "$QEMU_LOG.virsh")" = "--connect qemu:///system qemu-monitor-command --hmp vm trace-event virtio_gpu_cmd_res_flush off" ]; then echo "ok      trace event is switched off at the end"
else echo "FAILED  trace event is still on"; failed=1; fi
exit $failed

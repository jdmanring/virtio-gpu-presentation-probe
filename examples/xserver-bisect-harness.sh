#!/bin/bash
# SPDX-License-Identifier: MIT
# Automated bisect of XLibre presentation regression on chimera.
# Range: xlibre-xserver-25.1.8 (good) .. 9a8fcbd (bad). Probe: virtio flush count.
# This run converged on ad1d4a28 as the first bad commit (see the repo README).
set -u
GUEST=${GUEST:-root@192.168.122.21}
PROBE=${PROBE:-$(dirname "$0")/../virtio-gpu-presentation-probe.sh}
PROBE_VM=${PROBE_VM:-chimera}
THRESH=100   # good >= THRESH flushes/30s (calibration: good=1801, bad=0)

ssh "$GUEST" 'cd /root/xlibre-master && git bisect reset >/dev/null 2>&1; git bisect start 9a8fcbd xlibre-xserver-25.1.8' || exit 1
# ensure SDDM points at the bisect prefix for the whole run
ssh "$GUEST" 'printf "[X11]\nServerPath=/opt/xlibre-master/bin/Xorg\nServerArguments=-nolisten tcp\n" > /etc/sddm.conf.d/10-xlibre.conf'
# autologin: each display-manager restart brings up a real composited session unattended
ssh "$GUEST" 'printf "[Autologin]\nUser=james\nSession=plasmax11\nRelogin=false\n" > /etc/sddm.conf.d/20-autologin-bisect.conf'

for step in $(seq 1 14); do
  cur=$(ssh "$GUEST" 'cd /root/xlibre-master && git rev-parse --short HEAD')
  echo "=== step $step: $cur"
  # build: apply musl osdep fix if this commit has the broken pattern, then full build
  ssh "$GUEST" 'cd /root/xlibre-master && git checkout -- os/osdep.h 2>/dev/null; python3 - <<EOF
p="os/osdep.h"
try: s=open(p).read()
except FileNotFoundError: raise SystemExit
if "while (pos < len)" in s:
    s=s.replace("#ifndef HAVE_ARC4RANDOM_BUF\nstatic inline void arc4random_buf","#ifndef HAVE_ARC4RANDOM_BUF\n#ifdef HAVE_GETRANDOM\n#include <sys/random.h>\n#endif\nstatic inline void arc4random_buf")
    s=s.replace("    while (pos < len) {\n        ssize_t ret = getrandom(buf + pos, nbytes - pos, 0);","    while (pos < (ssize_t)nbytes) {\n        ssize_t ret = getrandom((unsigned char*)buf + pos, nbytes - pos, 0);")
    open(p,"w").write(s)
EOF
rm -rf build && meson setup build -Dprefix=/opt/xlibre-master -Dxorg=true -Dxnest=false -Dxvfb=false -Dglamor=true -Dudev=true -Dsystemd_logind=false -Dseatd_libseat=false -Dsuid_wrapper=true -Dxkb_dir=/usr/share/X11/xkb -Dxkb_output_dir=/var/lib/xkb -Dlog_dir=/var/local/log >/tmp/bisect-build.log 2>&1 && ninja -C build >>/tmp/bisect-build.log 2>&1 && ninja -C build install >>/tmp/bisect-build.log 2>&1'
  build_rc=$?
  if [ $build_rc -ne 0 ]; then
    echo "step $step: $cur BUILD-FAIL -> skip"
    out=$(ssh "$GUEST" 'cd /root/xlibre-master && git bisect skip 2>&1')
  else
    # restart the display manager so the probe measures THIS step's freshly
    # installed server, not the one still running from the previous step
    ssh "$GUEST" 'dinitctl restart sddm'
    res=$("$PROBE" "$PROBE_VM" "$GUEST" "step$step-$cur")
    echo "$res"
    n=$(echo "$res" | sed -n 's/.*FLUSHES=\([0-9]*\).*/\1/p')
    sess=$(echo "$res" | sed -n 's/.*SESSION=\(\w*\).*/\1/p')
    if [ "$sess" != "up" ]; then
      echo "step $step: session failed to start -> skip"
      out=$(ssh "$GUEST" 'cd /root/xlibre-master && git bisect skip 2>&1')
    elif [ "${n:-0}" -ge $THRESH ]; then
      out=$(ssh "$GUEST" 'cd /root/xlibre-master && git bisect good 2>&1')
    else
      out=$(ssh "$GUEST" 'cd /root/xlibre-master && git bisect bad 2>&1')
    fi
  fi
  echo "$out" | tail -3
  if echo "$out" | grep -q "is the first bad commit"; then
    echo "=== BISECT COMPLETE"
    ssh "$GUEST" 'cd /root/xlibre-master && git bisect log | tail -20; git show --stat $(git bisect log | grep -o "first bad commit.*" | head -1 | grep -oE "[0-9a-f]{7,40}") 2>/dev/null | head -30'
    break
  fi
  if echo "$out" | grep -qi "only skipped commits\|cannot bisect"; then
    echo "=== BISECT STUCK (skips)"; break
  fi
done
# restore the known-good production server
ssh "$GUEST" 'printf "[X11]\nServerPath=/usr/local/bin/Xorg\nServerArguments=-nolisten tcp\n" > /etc/sddm.conf.d/10-xlibre.conf; rm -f /etc/sddm.conf.d/20-autologin-bisect.conf; dinitctl restart sddm'
echo "=== restored 25.1.8 + autologin removed"

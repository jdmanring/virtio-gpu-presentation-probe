# virtio-gpu-presentation-probe

[![shellcheck](https://github.com/jdmanring/virtio-gpu-presentation-probe/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/jdmanring/virtio-gpu-presentation-probe/actions/workflows/shellcheck.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Answers one question about a QEMU/KVM guest with accelerated graphics: is the guest
actually presenting frames to the host, or does it only think it is?

## Problem

On guests configured with `virtio-gpu-gl` or `virtio-vga-gl` and `blob=on` (which
Venus/Vulkan and OpenGL 4.6 require, per the
[QEMU virtio-gpu documentation](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html)),
none of the usual inspection methods work.

`virsh screenshot` and QMP `screendump` fail with `no surface`, because blob
resources scan out through dmabuf and never populate the main-memory display
surface that screendump reads. Anything built on screendump breaks with them.

Screenshots taken inside the guest (`xwd`, `import`, compositor tools) are worse
than useless for this question. A guest can render every frame correctly to its own
memory and never present one, in which case the in-guest screenshot shows a perfect
desktop while the host shows black and a mouse cursor.

A human looking at the viewer window works, but not in CI, and not nine times in a
row during a bisect.

The failure mode is real, not hypothetical. This probe was written to bisect an X
server regression ([XLibre commit `ad1d4a28`](https://github.com/X11Libre/xserver/commit/ad1d4a28da71e58448707c62c167633630324186))
where kwin composited and rendered normally but the modesetting driver never
flushed a frame to the scanout. Every screenshot mechanism reported a healthy
desktop. The screen was black.

## How it works

QEMU has a trace event, `virtio_gpu_cmd_res_flush`, that fires once per
RESOURCE_FLUSH command, the guest telling the host "present this rectangle". The
probe enables the event, runs `glxgears` in the guest session so the screen is not
idle-static, and counts events over a 30-second window read from the libvirt QEMU
log.

Measured numbers from the origin case, identical guest and configuration:

    working session:  ~1800 events / 30 s
    broken session:       0 events / 30 s

The count is taken on the host, at the virtio transport, past the point where the
guest's own view of the world can lie to you.

## Install

It's one file with no dependencies beyond bash, ssh, and virsh:

    curl -O https://raw.githubusercontent.com/jdmanring/virtio-gpu-presentation-probe/main/virtio-gpu-presentation-probe.sh
    chmod +x virtio-gpu-presentation-probe.sh

## Usage

One-time host setup, the only step the script cannot do for itself:

    sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm>.log

The ACL is per-inode and silently dies whenever virtlogd recreates the log file.
Re-grant it when the probe exits 2.

Then run it (the script arms the QEMU trace event itself on every run):

    ./virtio-gpu-presentation-probe.sh <vm-name> root@<guest-ip> [label] [window-seconds]
    # prints (after ~45-100 s; progress goes to stderr):
    myvm FLUSHES=1800 RATE=60/s SESSION=up

The method assumes QEMU was built with the log trace backend (on by default in
distro builds) and that the domain logs through virtlogd to the usual file. If a
guest you can see working reads FLUSHES=0, check that
`virsh qemu-monitor-command --hmp <vm> "info trace-events" | grep res_flush` shows
state 1 and that the log file is growing. A missing trace backend would otherwise
read as a false "not presenting".

Exit codes are part of the contract: 0 presenting, 1 not presenting, 2 setup or
session failure. That makes it usable directly as a `git bisect run` oracle or a CI
gate without parsing the output.

Everything guest- or host-specific is an environment override, documented in the
script header: `VIRSH_URI` for non-system libvirt, `QEMU_LOG` for nonstandard log
paths, `SESSION_PROC` for non-KDE guests, `XAUTH_GLOB` for non-SDDM display
managers, and `DAMAGE_CMD`, which replaces the whole damage generator and is also
the hook for Wayland guest sessions (an example is in the header). `THRESHOLD` sets
the presenting cutoff, default 100 events per window against a measured signal of
about 60/s versus 0. It is per-window, so scale it down for windows under 5
seconds. The default damage generator is pre-flighted (glxgears present, xauth
found) because its silent failure on an idle desktop would be indistinguishable
from a broken guest; if you override `DAMAGE_CMD`, that check is yours. Don't run
two probes against the same VM at once, since the first to exit disarms the shared
trace event mid-window for the other.

Requirements in the guest: reachable sshd with key-based auth, and glxgears
(mesa-demos or mesa-utils) unless you replace `DAMAGE_CMD`.

What a bad verdict tells you: exit 1 with the session up means frames are being
rendered guest-side but no present command crosses the virtio transport. Suspect
the guest's presentation path (DDX/modesetting driver, compositor present path)
rather than virglrenderer or QEMU display code, and attach the probe line plus the
guest's X or compositor log to the bug. Exit 0 with a black viewer means the guest
IS presenting, so suspect the host viewer or display channel instead.

## Why not an existing tool

Checked before writing this (2026-07-12), and again before publishing.

openQA and Avocado-VT, the two established VM screen-testing frameworks, watch the
guest screen through QEMU's display capture: VNC framebuffer matching and
screendump respectively. The screendump side is verified broken on blob-GL domains
(this repo's origin case). The VNC framebuffer path was not tested here and may or
may not survive blob scanouts. Either way, both answer a different question (does
the screen match a reference) than this one (is presentation traffic flowing).

QEMU itself has no screendump readback for blob/dmabuf scanouts. The blob-scanout
series added display support without a readback path. A screendump fix in QEMU is
the right long-term answer and has been requested. Even with it, a screenshot of a
static-but-correct screen cannot distinguish "presenting" from "presented once and
stopped", which the event rate can.

IGT/DRM CRC checks run on the guest side of the boundary, where this failure is
invisible by construction. In-guest ftrace on the virtio_gpu driver observes the
same commands, but from the side that trusts the guest kernel's view of the
transport. Searching GitHub for the trace event name finds hypervisor source code
(QEMU, crosvm, kernel headers) and no tooling.

The need is easy to document. "virgl/GL guest shows black screen, how do I tell
what's wrong" threads recur for years with no better advice than toggling settings:
Arch BBS [264920](https://bbs.archlinux.org/viewtopic.php?id=264920) and
[302370](https://bbs.archlinux.org/viewtopic.php?id=302370),
[Gentoo](https://forums.gentoo.org/viewtopic-p-8467678.html),
[UTM #4941](https://github.com/utmapp/UTM/issues/4941),
[cockpit-machines #547](https://github.com/cockpit-project/cockpit-machines/discussions/547).
The honest answer to most of them starts with the question this tool answers.

## Test coverage

Every path was exercised end-to-end against a live libvirt domain (2026-07-12), not
just the happy one:

| path | how it was produced | result |
|---|---|---|
| exit 0, X11 session | working X server (XLibre 25.2.0), Plasma X11 | `FLUSHES=1801 RATE=60/s SESSION=up` |
| exit 0, Wayland session | Plasma Wayland, `SESSION_PROC=kwin_wayland`, `DAMAGE_CMD=eglgears_wayland` | `FLUSHES=1801 RATE=60/s SESSION=up` |
| exit 1, real failure | X server built at the regressing commit (renders, never presents) | `FLUSHES=0 RATE=0/s SESSION=up` |
| exit 2, unreadable log | `QEMU_LOG=/nonexistent` | error to stderr |
| exit 2, unknown domain | wrong VM name | trace-arm error to stderr |
| exit 2, no session | greeter only, no session process | `FLUSHES=2250 SESSION=down` |

The last row is why the session gate exists. An SDDM greeter alone can present at
up to ~75 events/s while animating (it measures 0 when static), so a flush count
without the session check could call a dead login loop "good". The count is still
printed; the verdict is withheld.

## Example

`examples/xserver-bisect-harness.sh` is the origin use case: an unattended
`git bisect` of an X server inside a guest, using the probe as the good/bad oracle
(build, display-manager restart into an autologin session, probe, `git bisect
good|bad`). It found the regressing commit in 9 steps with no one watching the
screen. Paths and meson options in it are specific to that hunt; treat it as a
template.

## Contributing

Bug reports and portability fixes (other display managers, other session types) are
welcome. Scope is deliberately frozen: virtio-gpu only. Passthrough has no virtio
boundary for the host to observe, and QXL domains don't need a probe, since
screendump works there. Feature requests that widen the scope will be declined with
thanks.

## License

MIT.

# virtio-presentation-probe

**An objective answer to "is my GL-accelerated KVM guest actually displaying anything?"**

## The problem

On QEMU/KVM guests with accelerated graphics (`virtio-vga-gl` / `virtio-gpu-gl` with
`blob=on`, typically paired with an `egl-headless` display), every conventional way of
checking what the guest shows is broken or misleading:

- `virsh screenshot` / QMP `screendump` fail with **"no surface"** — blob resources scan out
  via dmabuf and never populate the main-memory display surface screendump reads.
- **In-guest screenshots** (`xwd`, `import`, compositor screenshots) show the *rendered*
  desktop even when the host never receives a frame — they cannot distinguish
  "renders-but-never-presents" from "working".
- Eyeballing a viewer window doesn't scale, can't run in CI, and can't drive a `git bisect`.

This class of failure is real: an X server or compositor can render every frame correctly to
guest memory while never issuing the command that presents it to the host. The screen shows
black plus a working hardware-cursor plane. (Origin case: an XLibre X-server regression that
this probe bisected unattended in 9 steps — a bug invisible to every screenshot mechanism.)

## The idea

Count QEMU's `virtio_gpu_cmd_res_flush` trace events — the literal *"guest asks host to
present this rectangle"* command — over a measurement window, while a damage generator
(glxgears) runs in the guest session so the desktop isn't idle-static.

Measured at the virtio boundary, host side. Calibration from the origin case:
**presenting session ≈ 1800 flushes/30 s; broken session = 0.** The signal is unambiguous.

## Usage

```
# one-time per QEMU process:
sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm>.log
virsh qemu-monitor-command --hmp <vm> "trace-event virtio_gpu_cmd_res_flush on"

./vm-presentation-probe.sh <vm-name> root@<guest-ip> [label] [window-seconds]
# -> "label FLUSHES=1801 SESSION=up"
```

Caveats (documented in the script header): the log ACL dies whenever virtlogd recreates the
file; trace state dies with the QEMU process; guest needs sshd + glxgears; session detection
currently looks for kwin_x11 (adapt for other WMs).

## Prior art (researched 2026-07-12 — why this exists)

- **QEMU screendump for blob/dmabuf scanouts:** does not exist; the blob-scanout patch series
  (Collabora) added display support but no readback path. A screendump GL-readback feature is
  the *proper* long-term QEMU fix — this probe is complementary even then, because it measures
  presentation *traffic*, which a screenshot of a static-but-correct screen cannot.
- **IGT / DRM CRC checks:** checksum frames on real display hardware, guest-side — wrong side
  of the boundary for this failure (the guest believes it presented).
- **In-guest kernel tracing (ftrace on virtio_gpu):** observes the same commands guest-side;
  viable but requires guest kernel debugfs and still trusts the guest's view of the transport.
  Host-side QEMU tracing observes what actually arrived.
- **Forum state of the art** for "virgl black screen" is manual eyeballing and config
  roulette (Arch BBS 264920/302370, Gentoo, et al.). No instrument found.

## Example: unattended git-bisect harness

`examples/xserver-bisect-harness.sh` — the origin use case: bisecting an X server regression
inside a guest, using this probe as the good/bad oracle (build → SDDM autologin → probe →
`git bisect good|bad`), zero human eyeballs. Paths/options are specific to that hunt; treat
as a template.

## License

MIT (see LICENSE).

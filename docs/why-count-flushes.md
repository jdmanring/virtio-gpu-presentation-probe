# Why the probe counts flush events

This page has the reasons: why screenshots do not answer the question, what is counted instead, and how other tools differ.

## Why screenshots do not help

On guests using QEMU's GL-accelerated virtio graphics (`virtio-gpu-gl` or
`virtio-vga-gl`, commonly with `blob=on`, which Venus/Vulkan and OpenGL 4.6
require per the
[QEMU virtio-gpu documentation](https://www.qemu.org/docs/master/system/devices/virtio/virtio-gpu.html)),
none of the usual inspection methods work.

`virsh screenshot` and QMP `screendump` fail with `no surface`. This was A/B
tested on the origin guest with `blob=on` and `blob=off` (2026-07-12): both fail,
so the breakage follows the GL scanout path itself, where frames travel as
dmabufs and no main-memory display surface is populated for screendump to read.
Anything built on screendump breaks with it.

Screenshots taken inside the guest (`xwd`, `import`, compositor tools) are worse
than useless for this question. A guest can render every frame correctly to its own
memory and never present one, in which case the in-guest screenshot shows a perfect
desktop while the host shows black and a mouse cursor.

A human looking at the viewer window works, but not in CI, and not nine times in a
row during a bisect.

The failure mode is real, not hypothetical. This probe was written to bisect an X
server regression ([XLibre commit `ad1d4a28`](https://github.com/X11Libre/xserver/commit/ad1d4a28da71e58448707c62c167633630324186))
where kwin composited and rendered normally but no frame was ever flushed to the
scanout (the modesetting driver presents composited output through glamor, and the
commit broke glamor's GLX vendor initialization, taking the present path with it).
Every screenshot mechanism reported a healthy desktop. The screen was black.

## What is counted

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

## Other tools

openQA verifies guest screens by matching screenshots against reference images it
calls needles ([openQA documentation, "Needles"](https://open.qa/docs/#_needles)).
Avocado-VT captures guest screens with QEMU screendump, from a periodic
screendump thread in its VM handling
([virttest/env_process.py](https://github.com/avocado-framework/avocado-vt/blob/master/virttest/env_process.py)).
Both therefore depend on QEMU's display capture. Screendump is verified broken on
GL virtio domains (this repo's origin case, and the reason this tool exists); whether
openQA's VNC-based capture survives blob scanouts was not tested here. Independent
of that, both frameworks answer a different question, "does the screen match a
reference", where this probe answers "is presentation traffic flowing at all".

QEMU has no screendump readback for blob/dmabuf scanouts: the series that added
blob scanout support ([Osipenko, "virtio-gpu: Support blob scanout using dmabuf fd"](https://www.mail-archive.com/qemu-devel@nongnu.org/msg1049965.html))
covers display, not capture. Upstream expected screendump to work with egl-headless,
which copies rendered frames back to a memory surface
([Lureau, qemu-discuss, "egl-headless display screenshot"](https://www.mail-archive.com/qemu-discuss@nongnu.org/msg08354.html)).
On the origin guest (virtio-vga-gl with egl-headless, QEMU via libvirt) that does
not hold today: screendump returns "no surface" with blob=on and with blob=off,
A/B tested 2026-07-12. Whether that is a regression against Lureau's description
or was always true of the virgl scanout path is a question for QEMU upstream. A
screendump fix in QEMU would be the right long-term answer. Even with one, a
screenshot of a static-but-correct screen cannot distinguish "presenting" from
"presented once and stopped", which an event rate can.

DRM CRC checks, the kernel's frame-verification mechanism used by igt-gpu-tools
([kernel documentation, "Display CRC Support"](https://docs.kernel.org/gpu/drm-uapi.html)),
run on the guest side of the virtio boundary, where this failure is invisible by
construction: the guest believes it presented. In-guest tracing of the virtio_gpu
driver observes the same commands but from the same untrusted side. This probe sits
on the host, at the transport, which is the first place the truth is observable.

I found no existing tool that measures this. If one exists, file an issue and I
will link it here.

The need is documented by its absence. Black-screen-with-virgl threads recur for
years and resolve, when they resolve at all, by guesswork: a GNOME Boxes bug
identified only after exhausting configuration changes
([Arch BBS 264920](https://bbs.archlinux.org/viewtopic.php?id=264920)), a known
NVIDIA-host incompatibility found via Reddit hearsay
([Arch BBS 302370](https://bbs.archlinux.org/viewtopic.php?id=302370)), a
compositor conflict isolated by trial and error
([Gentoo forums](https://forums.gentoo.org/viewtopic-p-8467678.html)), and GL
display modes that plainly do not work
([UTM #4941](https://github.com/utmapp/UTM/issues/4941)). None of those threads had
a way to answer the first question a display developer would ask: is anything being
presented?

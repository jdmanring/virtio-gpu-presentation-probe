# Settings and results

## The call

```sh
./virtio-gpu-presentation-probe.sh <vm-name> <guest-ssh> [label] [window-seconds]
```

| Argument | Meaning | If left out |
|---|---|---|
| `<vm-name>` | the name of the guest in `virsh list` | required |
| `<guest-ssh>` | where `ssh` reaches the guest, for example `root@192.168.122.21` | required |
| `[label]` | the first word of the result | the name of the guest |
| `[window-seconds]` | how long events are counted | 30 |

## The result

One line on standard output, for example `myvm FLUSHES=1800 RATE=60/s SESSION=up`. Progress and errors go to standard error.

The program writes no file, on the host or in the guest. That line is all it leaves behind, and the
QEMU log it reads belongs to QEMU, which writes it whether the probe runs or not.

| Exit code | Meaning | Look at |
|---|---|---|
| 0 | the guest presents frames | if the viewer is black, the viewer or its connection |
| 1 | a session runs, and no or too few frames arrive | the guest: display driver, compositor |
| 2 | no verdict: wrong call, no access, or no session | the message on standard error |

For `git bisect run`, 0 is good and 1 is bad. Turn 2 into 125, which tells Git to skip that commit.

## Environment variables

Each value is read from the environment. The default shown is what the script uses when you set
nothing.

| Variable | What it sets | Default |
|---|---|---|
| `VIRSH_URI` | the address of libvirt | `qemu:///system` |
| `QEMU_LOG` | the log file of the guest on the host | `/var/log/libvirt/qemu/<vm-name>.log` |
| `SESSION_PROC` | the program whose presence means that a desktop session runs | `kwin_x11` |
| `XAUTH_GLOB` | where the guest keeps the X11 login file | `/tmp/xauth_*`, as SDDM does |
| `DAMAGE_CMD` | the command in the guest that keeps the screen moving | `glxgears` on X11 |
| `THRESHOLD` | the number of events in the window from which the guest counts as presenting | 100 |

- `THRESHOLD` is for the whole window, not for a second. A working guest makes about 60 events a second. Set it lower for a window under 5
  seconds.
- A `THRESHOLD` of `0` is accepted, and then every run with a session up counts as presenting.
- Your own `DAMAGE_CMD` must run 2 seconds longer than the window. The script checks only the default one before it starts.

The six defaults in the environment table above are the values in `virtio-gpu-presentation-probe.sh` lines 53 to 59; the 30 seconds of `[window-seconds]` is line 51.

## A guest with Wayland

```sh
SESSION_PROC=kwin_wayland \
DAMAGE_CMD='sudo -u <user> env WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 timeout 32 eglgears_wayland' \
./virtio-gpu-presentation-probe.sh <vm-name> root@<guest-ip>
```

Replace `<user>` by the user who is logged in, and 1000 by the number that `id -u` shows for that user.

## An unattended search for the faulty commit

`examples/xserver-bisect-harness.sh` did the search that this script was written for: it builds an X server in the guest, starts a session,
runs the probe, and lets `git bisect` choose the next commit. It found the faulty commit in 9 steps with nobody at the screen. Its paths and
build options belong to that search, so use it as a pattern. It changes the login settings of the guest.

## What it prints while it works

Standard error carries progress, and none of it is a verdict:

| Line | Meaning |
|---|---|
| `waiting for guest session (<SESSION_PROC>, up to 60 s)...` | it is waiting for the desktop process named by `SESSION_PROC` to appear in the guest |
| `session up; settling 10 s...` | the session is running, and the ten seconds let the flush burst of a fresh login pass |
| `session down; settling 10 s...` | nothing matched `SESSION_PROC`, so the run will report the count and then withhold the verdict |
| `measuring 30s window...` | counting has started; the number is the window in seconds |

The verdict is the one line on standard output, described above.

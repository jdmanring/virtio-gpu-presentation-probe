# AGENTS.md

For AI assistants. Part 1 helps somebody use this script, part 2 is for changing it. Each command works by itself.

The README is the home of the steps and the failure table, and Part 1 repeats them so that an assistant holding this one file needs nothing else. Repetition costs something: a row changed on one page and not the other is worse than a link, and no check here reads prose to catch it. Change the README first, then this page.

## What it is

One bash script that runs on the **host** of a virtual machine and says whether the **guest** really sends frames to the host. It is for guests
under QEMU and libvirt with the graphics card `virtio-vga-gl` or `virtio-gpu-gl`.

It does not fit, so say so and stop, when

- the graphics card is passed through to the guest, or is QXL;
- the person wants to know whether the picture is right. The script counts frames and does not look at them;
- the host is not Linux.

## Part 1: using it

Replace `<vm-name>` and `<guest-ip>` in each command.

### Step 1: find the name, and check the graphics card

```sh
virsh --connect qemu:///system list
virsh --connect qemu:///system dumpxml <vm-name> | grep -E "virtio-(vga|gpu)-gl|accel3d=.yes"
```

The first shows the guest as `running`. The second prints at least one line. If it prints nothing, the script does not fit.

### Step 2: check the way into the guest

```sh
ssh -o BatchMode=yes root@<guest-ip> 'command -v glxgears; pgrep -x kwin_x11'
```

It prints a path and a number. No path: `glxgears` is missing, the package is `mesa-utils` or `mesa-demos`. No number: nobody is logged in, or the
desktop is not KDE Plasma on X11. Then read `docs/settings.md`.

### Step 3: ask the person to allow reading the log

This needs their password, so they run it themselves:

```sh
sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm-name>.log
```

### Step 4: run it

```sh
curl -O https://raw.githubusercontent.com/jdmanring/virtio-gpu-presentation-probe/main/virtio-gpu-presentation-probe.sh
bash virtio-gpu-presentation-probe.sh <vm-name> root@<guest-ip>; echo "exit code: $?"
```

It takes 45 to 100 seconds, so allow at least 120. While it runs it switches one QEMU trace event of the
guest on, and off again when it exits or is interrupted; a process killed outright leaves it on
until that guest's QEMU ends. Nothing else on the host changes, and [SECURITY.md](SECURITY.md) has
the full statement.

| Exit code | Tell the person |
|---|---|
| 0 | The guest sends frames. If the window is black, the viewer or its connection is at fault |
| 1 | The guest does not send frames. Its display driver or compositor is at fault, not the viewer |
| 2 | There is no verdict. The message says why |

### When it fails

| You see | Why | Do this |
|---|---|---|
| `Usage:` | the name of the guest or its address is missing | give both, as in step 4 |
| `must be a positive integer` | the window is not whole seconds above 0, or it starts with 0 | give the window in whole seconds, like 30, with no leading zero |
| `must be a number` | your `THRESHOLD` is not digits | give digits, with no sign or decimal point ([settings](docs/settings.md)) |
| `not readable (setfacl needed` | you may not read the log, libvirt has made a new one, or the guest name is misspelt | check the name in `virsh list`, then repeat step 3 |
| `unreachable over ssh` | the guest is off, the address is wrong, or it asks for a password | make `ssh root@<guest-ip> true` work without a password |
| `cannot arm trace event` | wrong name, or you may not control libvirt | `virsh --connect qemu:///system list` must show the guest |
| `default damage generator cannot run` | the guest has no `glxgears`, or its login manager is not SDDM | install `mesa-utils` or `mesa-demos`, or set `XAUTH_GLOB` ([settings](docs/settings.md)) |
| `SESSION=down` | nobody is logged in at the guest's desktop, or it is not KDE Plasma on X11 | log in, or set `SESSION_PROC` ([settings](docs/settings.md)) |
| `FLUSHES=0`, and you can see the desktop moving | QEMU does not write the events into the log | this is no verdict. Read "FLUSHES=0 on a guest that works" in `README.md` |
| `shrank during the window` | libvirt started a new log file meanwhile | run it again |

### Do not

- report exit code 2 as "the guest is broken". It means that nothing was measured;
- run it twice at the same time for the same guest;
- change permissions, packages or login settings in the guest before the person agrees;
- run `examples/xserver-bisect-harness.sh`. It is a pattern from one search and changes the login settings of the guest;
- open an issue before the person asks for one.

## Part 2: changing the code

```sh
shellcheck virtio-gpu-presentation-probe.sh examples/*.sh tests/*.sh
tests/run.sh
```

Both must pass. No virtual machine is needed, and the tests take about a minute. The exit codes 0, 1 and 2 are used by other programs, so
their meaning never changes. A repaired fault comes with a test in `tests/run.sh`.

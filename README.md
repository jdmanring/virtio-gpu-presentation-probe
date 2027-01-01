# virtio-gpu-presentation-probe

Tells you whether a virtual machine with accelerated graphics really sends its picture to the host.

[![CI](https://github.com/jdmanring/virtio-gpu-presentation-probe/actions/workflows/ci.yml/badge.svg)](https://github.com/jdmanring/virtio-gpu-presentation-probe/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/github/license/jdmanring/virtio-gpu-presentation-probe)](LICENSE)

The viewer window is black, but a screenshot made inside the virtual machine (the guest) looks fine. Is the guest at fault, or the viewer?
This script answers that from the outside, by counting how often the guest hands a picture to the host.

- **A clear verdict.** One line and an exit code: presenting, not presenting, or no verdict.
- **Works where screenshots fail.** `virsh screenshot` says `no surface` on these guests.
- **Runs unattended.** No prompts, and one line of output, so `git bisect run` can drive it.

**State:** works. Tried on one Linux host with QEMU 11.0.2, and KDE Plasma guests on X11 and Wayland. No known fault is open, other versions are untried, and a build without trace-event logging cannot be judged ([below](#flushes0-on-a-guest-that-works)).

| You want to | Go to |
|---|---|
| try it | [Start](#start) |
| know whether it fits | [When to use it](#when-to-use-it) |
| fix a problem | [If it fails](#if-it-fails) |
| change a setting | [docs/settings.md](docs/settings.md) |
| let an AI assistant do it | [AGENTS.md](AGENTS.md) |

## When to use it

Use it when a guest runs under QEMU and libvirt with the graphics card `virtio-vga-gl` or `virtio-gpu-gl`, and you do not know whether its
frames reach the host.

Do not use it

- to check whether the picture is **right**: [openQA](https://open.qa/) compares screens with reference pictures;
- for a graphics card that is passed through to the guest: the host cannot see its frames;
- for a QXL graphics card: there `virsh screenshot` works.

## Requirements

- Host: Linux with bash, `ssh`, `setfacl` and `virsh`. It was tried with QEMU 11.0.2 and libvirt 12.5.0 only. Others
  may work. `virsh version` shows yours.
- You may control the guest: `virsh --connect qemu:///system list` shows it.
- Guest: a user is logged in at the desktop, `ssh` works with a key and without a password, and `glxgears` is installed. The package is called
  `mesa-utils` or `mesa-demos`.
- Without settings it expects KDE Plasma on X11 with the login manager SDDM. For others see [docs/settings.md](docs/settings.md).

## Start

Replace `<vm-name>` by the name that `virsh list` shows, and `<guest-ip>` by the address of the guest.

1. Load the script and make it a program. It is one file:

   ```sh
   curl -O https://raw.githubusercontent.com/jdmanring/virtio-gpu-presentation-probe/main/virtio-gpu-presentation-probe.sh
   chmod +x virtio-gpu-presentation-probe.sh
   ```

2. Allow yourself to read the guest's log on the host. No output means that it worked:

   ```sh
   sudo setfacl -m u:$USER:r /var/log/libvirt/qemu/<vm-name>.log
   ```

   Repeat this when the script says `not readable`: libvirt makes a new log now and then, and the permission goes with the old one.

3. Run it. It takes 45 to 100 seconds and opens `glxgears` in the guest, so that the screen moves:

   ```sh
   ./virtio-gpu-presentation-probe.sh <vm-name> root@<guest-ip>
   echo "exit code: $?"
   ```

   While it runs, it switches one QEMU trace event of that guest on, and off again when it exits or is
   interrupted; a process killed outright leaves it on until that guest's QEMU ends.
   Nothing else on the host changes, and the full statement is in [SECURITY.md](SECURITY.md).

   A guest that works gives about this:

   ```text
   myvm FLUSHES=1800 RATE=60/s SESSION=up
   exit code: 0
   ```

| Exit code | Meaning | Look at |
|---|---|---|
| 0 | the guest sends frames | if the window is black, the viewer or its connection |
| 1 | the guest runs, but no or too few frames arrive | the guest: display driver, compositor |
| 2 | no verdict | the message, and the next table |

Never run it twice at the same time for the same guest: the one that ends first switches the counting off for the other.

## If it fails

| You see | Why | Do this |
|---|---|---|
| `Usage:` | the name of the guest or its address is missing | give both, as in step 3 |
| `must be a positive integer` | the window is not whole seconds above 0, or it starts with 0 | give the window in whole seconds, like 30, with no leading zero |
| `must be a number` | your `THRESHOLD` is not digits | give digits, with no sign or decimal point ([settings](docs/settings.md)) |
| `not readable (setfacl needed` | you may not read the log, libvirt has made a new one, or the guest name is wrong | check the name in `virsh list`, then repeat step 2 |
| `unreachable over ssh` | the guest is off, the address is wrong, or it asks for a password | make `ssh root@<guest-ip> true` work without a password |
| `cannot arm trace event` | wrong name, or you may not control libvirt | `virsh --connect qemu:///system list` must show the guest |
| `default damage generator cannot run` | the guest has no `glxgears`, or its login manager is not SDDM | install `mesa-utils` or `mesa-demos`, or set `XAUTH_GLOB` ([settings](docs/settings.md)) |
| `SESSION=down` | nobody is logged in at the guest's desktop, or it is not KDE Plasma on X11 | log in, or set `SESSION_PROC` ([settings](docs/settings.md)) |
| `FLUSHES=0`, and you can see the desktop moving | QEMU does not write the events into the log | see [below this table](#flushes0-on-a-guest-that-works) |
| `shrank during the window` | libvirt started a new log file meanwhile | run it again |

Something else? [Report it](https://github.com/jdmanring/virtio-gpu-presentation-probe/issues) with the whole output, and with the output of
`virsh version`.

### FLUSHES=0 on a guest that works

Look whether QEMU knows the event. While the script runs, this must show `state 1`:

```sh
virsh --connect qemu:///system qemu-monitor-command --hmp <vm-name> "info trace-events" | grep res_flush
```

The log file must also grow during the run. If one of the two is missing, your QEMU was built without the log backend for trace events, and
the script cannot judge this guest.

## Documents

[docs/README.md](docs/README.md) lists them all by question, among them why events are counted and what was tested.

## Contributing

Fault reports and fixes for other login managers and desktops are welcome. Open a pull request on GitHub;
before you do, run these two. Both must end without an error, and no virtual machine is needed:

```sh
shellcheck virtio-gpu-presentation-probe.sh examples/*.sh tests/*.sh
tests/run.sh
```

A fault you fix comes with a test in `tests/run.sh`. The script stays with virtio graphics, so changes for other graphics cards are declined.
Your change comes in under the MIT license. The [code of conduct](CODE_OF_CONDUCT.md) applies.

## Security

Report a security problem in private: [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). You may use it in products that are sold, as long as the license text stays with it.
This project is made with the assistance of AI tools.

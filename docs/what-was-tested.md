# What was tested

## With a real guest

Tested environment: Linux host (the script needs setfacl, virtlogd's log layout,
and virsh, so the host side is Linux-only), QEMU 11.0.2, libvirt 12.5.0, bash 5.
The measured rates and the screendump A/B result are facts about this stack; if
your QEMU behaves differently, especially around screendump, that is worth
reporting here and upstream.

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

## Without a guest

`tests/run.sh` replaces `ssh` and `virsh` by stand-ins and checks each exit code. It shows that the script decides correctly from the
number of events. It does not show that a real guest produces them.

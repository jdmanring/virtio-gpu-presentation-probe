# Security

Report a security problem in private:
[open the form on GitHub](https://github.com/jdmanring/virtio-gpu-presentation-probe/security/advisories/new). Do not open a public issue for it.
Say which system you use, how to repeat the problem, and what an attacker gains.

One person maintains this project, so no time for an answer is promised. Only the newest state of `main` is repaired.

## What you trust when you run it

- The script runs commands in the guest through `ssh`, as the user you name. In the examples that is `root`.
- `DAMAGE_CMD`, `SESSION_PROC` and `XAUTH_GLOB` go to a shell in the guest as they are. Never fill them with text from strangers.
- It changes one thing on the host: it switches the trace event `virtio_gpu_cmd_res_flush` of that guest on, and off again when it exits or is interrupted. A process killed outright cannot switch it off, and the trace then stays on until that guest's QEMU process ends, which grows its log; the same `trace-event ... off` through the QEMU monitor turns it off by hand.
- The `setfacl` command of the README lets your user read the log of that one guest.

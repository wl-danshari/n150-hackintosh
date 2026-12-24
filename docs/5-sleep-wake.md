# 5. Sleep and wake

S3 sleep and wake work, including overnight sleep with short maintenance ("dark") wakes.

## Sleep states
The board supports S3 (suspend to RAM), S4 (hibernate) and S5 (off). All can be enabled in BIOS, or set the ACPI configuration to "Auto". macOS uses S3 here. Hibernation (S4) is switched off in macOS and hasn't been tested.

## What it needs
| Part | Without it | Solution |
|---|---|---|
| HDMI | the monitor stays dark after wake | [WhateverXe patch 1](3-patches.md#whateverxe) with the boot-arg `-wex-s3-hpd-arm` |
| Type-C subsystem (TCSS) | ~0.5 W extra after every wake, because the firmware leaves it in a state that can't idle | [TCSSIdle](https://github.com/wl-danshari/TCSSIdle), which switches it off and on once after each wake |
| USB and LAN wake events | the machine can wake again right after going to sleep | SSDT-GPRW and its rename patch, see [EFI](2-efi.md) |

## macOS settings
Power settings in use (`pmset -g custom`). `displaysleep` and `sleep` are set for power testing, so the Mac doesn't fall asleep during a measurement. For daily use, `sleep` will be 10 (`sudo pmset -a sleep 10`).

| Setting | Value | Meaning |
|---|---|---|
| `displaysleep` | 5 | display off after 5 minutes |
| `sleep` | 0 (testing), 10 (daily use) | at 0 the Mac doesn't go to sleep on its own; put it to sleep from the Apple menu or with the power button |
| `hibernatemode`, `standby` | 0 | plain S3, no hibernation |
| `powernap`, `tcpkeepalive` | 0 | no background network work during sleep |
| `womp` | 0 | no wake from the network |

## Bluetooth
macOS assumes every Mac has Bluetooth. If no Wi-Fi/Bluetooth card is fitted, `bluetoothd` probes for a controller about every 30 seconds. The probe is listed in `pmset -g assertions`, but **it doesn't stop the Mac from sleeping**. Its cost is a small bump in power every 30 seconds while the Mac is awake and idle.

The BCM94360 is fitted mainly to avoid that, with BlueToolFixup. Wi-Fi and Bluetooth can stay switched off in the menu bar; the hardware is still found.

## Known issues
- **A USB 3 stick left in a front port wakes the machine** about 4 seconds after it goes to sleep, again and again. Eject and unplug it first. See [TCSSIdle](https://github.com/wl-danshari/TCSSIdle#known-limits).
- **~0.7 W extra has been seen after a wake** (not in the current setup), but also after a fresh boot and in normal use, so sleep isn't the trigger. Sleeping the display clears it. See [busy chipset link](4-power.md#busy-chipset-link-07-w).
- **Black screen with only a cursor after a display wake.** Seen once and not reproduced since; only a restart recovered it. Full-screen Screen Sharing is the suspect, not proven.

## Checking
What is keeping the Mac awake:
```bash
pmset -g assertions
```
Recent sleeps and wakes, with their reasons:
```bash
pmset -g log | grep -E "^[0-9: +-]+ (Sleep|Wake|DarkWake) " | tail -30
```

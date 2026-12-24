# macOS on an Intel N150 mini PC (CWWK P6)

The **Intel N150** (Twin Lake / Alder Lake-N) is one of the most energy-efficient Intel CPUs of recent years, but Apple never used it, or any chip from its family, in a Mac. Its graphics had no macOS driver either, until [WhateverXe](https://github.com/b00t0x/WhateverXe) by **b00t0x** made graphics acceleration possible. That makes two questions worth answering:

1. **Can it be a stable daily driver?** The use case is basic web browsing, office work, light coding and video streaming.
2. **How energy-efficient is macOS on it?** That kind of use leaves the computer waiting most of the time, so this build concentrates on idle power, with Linux on the same machine as the reference.

**So far:** macOS Tahoe runs with graphics acceleration, sleep and wake, Wi-Fi, Bluetooth and wired network; see [what works](#what-works) and [what doesn't](#what-doesnt-work-but-works-in-linux). At idle it uses less power than Linux with the display on, and more with it off.

## Idle power

| Package power at idle | macOS (this build) | Linux (same machine) |
|---|---|---|
| Display on | **0.36 W**, PC8 ~81 % | 0.43 W, PC8 ~74 % |
| Display off, best | **0.19 W**, PC8 ~94 % | 0.16 W, PC8 ~98 % |
| Display off, average | **0.33 W**, PC8 ~91 % | 0.16 W, PC8 ~98 % |

PC8 is the deepest package idle state either system reaches (PC10 is 0 % on both). CPU package power from RAPL, on a Dell U2419H at 60 Hz without the wireless keyboard's receiver. On Linux, the Wi-Fi card's latency request is ignored; otherwise the card keeps it at 0.85 W with the display on. See [power](docs/4-power.md) for how each step got there.

Open issues, most important first:
 1. with the display off, Linux still uses ~0.17 W less on average; see [power](docs/4-power.md#remaining-gap).
 2. a little under half of that gap is the lock screen rebuilding its shaders every minute. An optional permission change (`tools/shadercache.sh fix`) brings the average down to 0.24 W, but it has a security trade-off and it isn't known how a real Mac behaves here, so this build leaves macOS as it is. See [power](docs/4-power.md#once-a-minute-lock-screen-work-display-off).
 3. after some fresh boots (3 of 8), the package stays in PC6 and uses ~0.3 W more until the display sleeps once. The cause is unknown; it is a different state from the busy chipset link below; see [power](docs/4-power.md#package-held-in-pc6).

Watching (seen before, not happening now):
 - the chipset link staying busy, which adds ~0.7 W until the display sleeps once. Not seen in eight fresh boots since changing to the Dell monitor; the cause is unknown. See [power](docs/4-power.md#busy-chipset-link-07-w).

## Contents
1. [Hardware and BIOS](docs/1-hardware.md) — board, devices, USB map, BIOS settings
2. [EFI](docs/2-efi.md) — OpenCore, Ice Lake CPUID spoof, AppleVTD, ACPI, kexts, boot-args, device properties, quirks
3. [Patches](docs/3-patches.md) — Lilu (ADL-N CPU support, merged upstream) and WhateverXe (iGPU, `adln` patch stack)
4. [Power](docs/4-power.md) — measuring with RAPL, results, findings (solved and open), power limits under load
5. [Sleep and wake](docs/5-sleep-wake.md) — S3, what it needs, macOS settings, Bluetooth, known issues

## What works
- Graphics acceleration (Metal 2) and HDMI output via WhateverXe; the GPU runs at 750 MHz under load, while Linux reaches 1000 MHz (cause still open)
- Hardware video: H.264 and HEVC decoding, H.264 encoding (its bitrate control is off: files usually come out about four times larger than asked)
- S3 sleep and wake, including maintenance wakes
- Wi-Fi and Bluetooth (BCM94360) via SimpleBCM, AirportBrcmFixup and its injector, and BlueToolFixup
- Wired Ethernet (I226-V) via Apple's E1000 driver
- USB 3 on both front ports, tested at 5 Gbps. The controller supports 10 Gbps, but I have no 10 Gbps device to test with

## What doesn't work (but works in Linux)
- HDMI audio
- Hardware decoding of VP9 and AV1 (VP9 plays, but on the CPU)
- Hardware encoding of HEVC and VP9

Speeds for each codec on both systems are in [ADLN.md](https://github.com/wl-danshari/WhateverXe/blob/adln/ADLN.md#video-decode-frames-per-second).

## Disclaimer
Tested on one machine. Use at your own risk; keep a working EFI on a USB stick.

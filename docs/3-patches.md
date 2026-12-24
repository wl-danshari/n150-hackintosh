# 3. Patches

Two upstream projects needed changes for this system. Both are open source; build them yourself. The ACPI patch written for this build, [TCSSIdle](https://github.com/wl-danshari/TCSSIdle), is about idle power; see [power](4-power.md#tcssidle).

## Lilu
Lilu did not recognise the Twin Lake / Alder Lake-N CPU model (0xBE), so it could not assign a CPU generation. Plugins that depend on it, such as **VirtualSMC's SMCProcessor** (CPU temperature, power and frequency readings), had nothing to work with.

- Fix: add `CPU_MODEL_ALDERLAKE_N = 0xBE` and map it to the Alder Lake generation (2 lines).
- Status: **merged upstream** as [acidanthera/Lilu#106](https://github.com/acidanthera/Lilu/pull/106) on 6 Dec 2026. Until a release includes it, build Lilu from `master`.

## WhateverXe
[WhateverXe](https://github.com/b00t0x/WhateverXe) (b00t0x) drives the Xe-LP iGPU on macOS. This build uses the upstream release plus a small patch stack on the [`adln` branch of the fork](https://github.com/wl-danshari/WhateverXe/tree/adln), which tracks daily-driver issues on Alder Lake-N. The details live in that branch's [ADLN.md](https://github.com/wl-danshari/WhateverXe/blob/adln/ADLN.md).

| # | Patch | Why |
|---|---|---|
| 1 | Fix: HDMI comes back after S3 (`-wex-s3-hpd-arm`) | HDMI stayed dark after waking from sleep: the wake path loses the display engine's monitor detection setup, so macOS never sees the monitor come back. The patch sets it up again. |
| 2 | Fix: full-screen video | Full-screen video went black, then sleep/wake broke. |
| 6 | Diagnostic: live display-memory readout (`N97FBWMLive`) | Read-only; for an open display-wake issue. |

Patches 3, 4, 5 and 7 were written, tested and closed (display clock, GPU limit readout, GPU power gating, boot display power): ADLN.md records why each was tried and what was found instead.

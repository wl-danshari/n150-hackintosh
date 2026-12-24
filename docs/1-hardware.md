# 1. Hardware and BIOS

| Part | Model | Notes |
|---|---|---|
| Board | CWWK P6 mini PC | actively cooled, one fan |
| CPU | Intel N150 (Twin Lake, Alder Lake-N family, CPUID model 0xBE) | 4 E-cores, no P-cores |
| iGPU | Intel Graphics, Xe-LP 24 EU, device 0x46D4 | driven by [WhateverXe](3-patches.md#whateverxe) |
| Memory | 32 GB Crucial DDR5-5600 SO-DIMM | runs at 4800 MT/s, the N150's maximum |
| Storage | Kioxia BG4 NVMe (KBG40ZNS128G, DRAM-less) | NVMeFix |
| Wi-Fi / Bluetooth | Broadcom BCM94360 | native; AirportBrcmFixup with `brcmfx-aspm=02000000`. Fitted mainly for Bluetooth: see [Sleep and wake](5-sleep-wake.md#bluetooth) |
| Ethernet | 2× Intel I226-V | Apple's built-in E1000 driver (DriverKit). **PCIe L1 substates must be off in BIOS, or no traffic passes**; see [BIOS](#left-at-stock) |
| Display | HDMI → Dell U2419H, 1920×1080 @ 60 Hz | |
| USB | XHCI 8086:54ED (00:14.0, chipset) and TXHC 8086:464E (00:0D.0, Type-C subsystem) | the two front Type-A ports use both, see [USB map](#usb-map). The N150's Type-C subsystem has no Thunderbolt. |

## USB map
| Controller | Port | Type | Use |
|---|---|---|---|
| XHCI (PCH) | HS01 | 3 (USB 3 Type-A) | top Type-A, USB 2 lanes |
| XHCI (PCH) | HS02 | 3 | bottom Type-A, USB 2 lanes |
| XHCI (PCH) | HS08 | 255 (internal) | Bluetooth |
| TXHC (TCSS) | SS02 (port 2) | 3 | top Type-A, USB 3 lanes |
| TXHC (TCSS) | SS03 (port 3) | 3 | bottom Type-A, USB 3 lanes |

Each front Type-A socket is split across two controllers: its **USB 2 pins go to the chipset's XHCI** and its **USB 3 pins go to the Type-C subsystem's TXHC**. So a USB 3 stick shows up on TXHC, a USB 2 device (keyboard, mouse) on XHCI, and both controllers need their ports mapped.

On Linux Mint one of the two sockets never offers USB 3: Linux changes some TXHC settings at boot, and that port's USB 3 side stays disabled. macOS with this USB map gets USB 3 on both.

USB 3 was tested at 5 Gbps only. TXHC also supports 10 Gbps (Linux reports it as SuperSpeedPlus), but there was no 10 Gbps device to try.

## BIOS
The BIOS and firmware are largely Intel's reference design, so the menus are overwhelming and much of it doesn't apply to this board: 28 PCIe root ports, 8 I2C controllers, 7 SPIs, 7 UARTs, settings for 64 CPU cores, System Agent PCIe root ports (not present on the N150) and Thunderbolt 4 (not part of the N150's Type-C subsystem) etc. Only the settings that matter for this build are listed here. The upside is access to many power and chipset settings that most consumer boards hide.

### Needed for macOS
| Setting | Value | Why |
|---|---|---|
| CFG Lock | unlocked | macOS writes the CPU's power-management register |
| DVMT Pre-Allocated | 128 MB | memory for the iGPU |
| Boot mode | UEFI only (no CSM / legacy) | OpenCore boots through UEFI |
| Secure Boot | disabled | OpenCore isn't signed for it |
| TPM | disabled | not used by macOS |
| ACPI sleep state | S3 enabled, or ACPI configuration on "Auto" | see [Sleep and wake](5-sleep-wake.md) |

VT-d can't be turned off on this board. That is fine: macOS uses it, see [AppleVTD](2-efi.md#applevtd).

### Changed from stock
| Setting | Stock | Now | Why |
|---|---|---|---|
| PL1 / PL2 (CPU power limits) | 6 W / 25 W | 10 W (28 s) / 15 W | only matters under heavy load, see [power under load](4-power.md#power-under-load-pl1--pl2) |
| HWP Lock | on | off | leaves the CPU's speed-control (HWP) registers writable for the operating system |
| Enhanced C-states (C1E) | off | on | lower voltage and clock in the lightest core idle state |
| Core C-state auto demotion / un-demotion | off | C1 | the CPU may pick the light C1 state when a core wakes very often, and go back to deeper states afterwards |
| Package C-state demotion / un-demotion | off | on | the same idea for the whole package |
| RC6 (Render Standby), RC1p | off | on | lets the idle GPU power down |
| CNVi mode | on | off | for Intel's own Wi-Fi modules, not used here |
| PCIe L1 substates, root ports of the two M.2 slots (NVMe, Wi-Fi/BT) | off | on | deeper link sleep. The NVMe uses it (L1.2 on Linux). The BCM94360 card doesn't support L1 substates, so it changes nothing for that slot. |
| Audio DSP and HDA Link | on | off | Not needed: the board has no audio codec, and macOS has no driver for HDMI audio here. HD Audio itself stays on, because Linux uses it for HDMI audio. |

Only some of these were measured on their own; the power results are in [power](4-power.md).

### Left at stock
| Setting | Value | Note |
|---|---|---|
| TCSS (Type-C subsystem) | enabled | D3 Cold and D3 Hot on, TC C-state limit 10, TC Cold Power Saving Factor off. Needed for USB 3; its idle power is handled by [TCSSIdle](https://github.com/wl-danshari/TCSSIdle), which probably needs D3 Cold on (not tested without). |
| SA GV | disabled | Enabling it lets the memory clock drop from 4800 to 2000 MT/s at idle, but idle power was the same either way. |
| PCIe L1 substates, I226-V root ports | disabled | **Must stay off**, see below. |
| CD clock | maximum | A lower display clock saved nothing measurable at idle. |
| DMI link power (DMI ASPM, DMI Gen3 ASPM) | L1 | The link between the CPU and the chipset. Equalization phases 2 and 3 are on Auto. |
| LTR, root port 7 (Wi-Fi) | Auto | Latency requests from the card. Disabling it here changes nothing under Linux: the card still asks for 61 µs, which blocks deep idle; see [power](4-power.md#wi-fi-card-blocks-deep-idle-linux). |

> **Keep PCIe L1 substates off for the I226-V ports.** Apple's built-in E1000 Ethernet driver can't handle L1 substates: with them on, the network port passes no traffic. Plain ASPM L1 is fine and is [enabled](2-efi.md#device-properties).

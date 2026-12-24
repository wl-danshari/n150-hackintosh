# 2. EFI (OpenCore)

- OpenCore **1.0.8** (REL-108, 2026-09-27)
- macOS Tahoe 26.7.2 (25G332)
- SMBIOS: **MacBookPro16,2** (13-inch 2020, Ice Lake). Generate your own serials; the published `config.plist` has them blanked.
- The full config is in [`efi/config.plist`](../efi/config.plist), with `SystemSerialNumber`, `MLB`, `SystemUUID` and `ROM` blanked. Fill them with your own (GenSMBIOS).
- SIP: `csr-active-config` = `03080000` (required by WhateverXe / AMFIAnchor). `SecureBootModel` = Disabled.

## Ice Lake CPUID spoof
macOS has no power-management or kernel support for the Alder Lake-N CPU model (family 6, model 0xBE). OpenCore's `Kernel > Emulate > Cpuid1Data/Cpuid1Mask` makes the kernel see an **Ice Lake** CPU instead: on this machine `sysctl machdep.cpu.model` reports 126 (0x7E) and `machdep.cpu.signature` 0x706E5.
```
Kernel > Emulate > Cpuid1Data  E5060700 00000000 00000000 00000000
Kernel > Emulate > Cpuid1Mask  FFFFFFFF 00000000 00000000 00000000
Kernel > Emulate > MinKernel   19.0.0
Kernel > Quirks  > ProvideCurrentCpuInfo  true
```
Why Ice Lake and MacBookPro16,2: the other common choice for this CPU, a **Comet Lake** spoof with **iMac20,1**, boots but the package never reaches the lower package C-states. Only the Ice Lake spoof with the MacBookPro16,2 SMBIOS (a laptop model, so macOS runs its mobile power management) lets the package go into its deep idle states.

NVRAM `revcpu` = 1 and `revcpuname` = `Intel N150` (RestrictEvents) make About This Mac show the real CPU name.

## AppleVTD
VT-d **can't be disabled** in this board's BIOS, so macOS has to ignore it or use it. Three combinations of OpenCore's `Kernel > Quirks` were tried:

| | `DisableIoMapper` | `DisableIoMapperMapping` | Meaning |
|---|---|---|---|
| i | true | either (no difference) | macOS ignores VT-d |
| ii | false | true | macOS uses VT-d, without the mapping step |
| **iii (used)** | **false** | **false** | macOS uses VT-d fully, through Apple's own driver (`AppleVTD`) |

Option iii works with the firmware's own DMAR table: its RMRR and DRHD entries are clean, so nothing is patched or dropped. No compatibility problems were seen with the iGPU or the I226-V network ports (Apple's DriverKit E1000 driver).

## ACPI
SSDTs in [`efi/ACPI/`](../efi/ACPI/) (`.aml` as loaded, `.dsl` decompiled):
| SSDT | Purpose |
|---|---|
| SSDT-EC | Fake embedded controller device for macOS |
| SSDT-PLUG-ALT | CPU power-management plugin for a CPU macOS doesn't list (E-cores only) |
| SSDT-AWAC | Use the legacy RTC instead of the AWAC clock |
| SSDT-USBX | USB power properties |
| SSDT-SBUS-MCHC | SMBus and memory controller devices |
| SSDT-GPRW | Stops instant wake from USB/LAN wake events (pairs with the GPRW rename below) |
| SSDT-TCSSIdle | Lets the Type-C subsystem idle (pairs with the two TXHC renames below). Source and explanation: [TCSSIdle](https://github.com/wl-danshari/TCSSIdle). Made for this board's BIOS: on another one, check it first or disable it together with its renames |


ACPI patches (`ACPI > Patch`):
| Patch | Why |
|---|---|
| `GPRW` → `XPRW` (DSDT) | So SSDT-GPRW's replacement `GPRW` is used |
| TXHC `_PS0` → `XPS0` and `_PS3` → `XPS3` (SSDT) | So SSDT-TCSSIdle's versions are used; they call the originals |


## Kexts
Loaded third-party kexts (from `kextstat`, 9 Dec 2026):
| Kext | Version | Purpose |
|---|---|---|
| Lilu | 1.7.3 | Patching framework; needs the ADL-N change, see [patches](3-patches.md#lilu) |
| VirtualSMC + SMCProcessor + SMCSuperIO | 1.3.8 | SMC emulation, CPU and board sensors |
| WhateverXe | 0.8.7 (`adln`) | Xe-LP iGPU; see [patches](3-patches.md#whateverxe) |
| AMFIAnchor (+ AMFIAnchorInjector) | 0.1.2 | Required by WhateverXe Graphics |
| AppleIntelTGLCompat | 0.8.1 | A real kext with code (by b00t0x), not a codeless one: the WhateverXe Graphics installer puts it in `/Library/Extensions`, next to Apple's Tiger Lake graphics kexts (`AppleIntelTGLGraphics`, `…Framebuffer`), which recent macOS no longer ships. It connects those Apple drivers to WhateverXe; if WhateverXe isn't active it does nothing and leaves the firmware screen in control. Not in the EFI. |
| SimpleBCM | 1.2.1 | BCM94360 support on Tahoe |
| AirportBrcmFixup | 2.2.1 | Wi-Fi fixes, `brcmfx-aspm=02000000` |
| BlueToolFixup | 2.7.2 | Bluetooth on recent macOS |
| NVMeFix | 1.1.3 | NVMe power management |
| RestrictEvents | 1.1.6 | Misc. fixes |
| USBMap | — | Codeless port map, in [`efi/Kexts/`](../efi/Kexts/) |
| VoltageShift | 1.24 | Measuring only (MSR reads); not needed for daily use |

USB ports are mapped with the codeless `USBMap.kext`; see [hardware](1-hardware.md#usb-map). Load order in `Kernel > Add`: Lilu, VirtualSMC, AMFIAnchor, AMFIAnchorInjector, WhateverXe, SimpleBCM, AirportBrcmFixup (+ AirPortBrcm4360_Injector), BlueToolFixup, USBMap, NVMeFix, SMCProcessor, SMCSuperIO, VoltageShift, RestrictEvents.

## Boot-args
```
-allow3d -disablegfxfirmware -wex-s3-hpd-arm
```
| Arg | For |
|---|---|
| `-allow3d -disablegfxfirmware` | Required by WhateverXe |
| `-wex-s3-hpd-arm` | WhateverXe patch 1: HDMI after S3 wake |

Debugging only: `-v debug=0x100 keepsyms=1`.

## Device properties
No iGPU properties: WhateverXe selects everything automatically, and DVMT is 128 MB in BIOS.

PCIe ASPM L1 forced on the root ports and devices (`pci-aspm-default` = `02000000`). This is plain L1, not the L1 substates that [break the I226-V](1-hardware.md#left-at-stock):
| Path | Device |
|---|---|
| `PciRoot(0x0)/Pci(0x1C,0x0)` (RP01) and `/Pci(0x0,0x0)` | Kioxia BG4 NVMe |
| `PciRoot(0x0)/Pci(0x1C,0x6)` (RP07) | root port of the BCM94360 Wi-Fi card |
| `PciRoot(0x0)/Pci(0x1D,0x0)` (RP09) and `/Pci(0x0,0x0)` | I226-V #1 |
| `PciRoot(0x0)/Pci(0x1D,0x1)` (RP10) and `/Pci(0x0,0x0)` | I226-V #2 |

The BCM94360 itself (`PciRoot(0x0)/Pci(0x1C,0x6)/Pci(0x0,0x0)`) gets `brcmfx-aspm` = `02000000` (AirportBrcmFixup) instead.

## Quirks
Only the non-default ones:
| Section | Quirk | Value |
|---|---|---|
| Booter | AvoidRuntimeDefrag, DevirtualiseMmio, EnableSafeModeSlide, ProtectUefiServices, ProvideCustomSlide, RebuildAppleMemoryMap, SetupVirtualMap, SyncRuntimePermissions | true |
| Kernel | DisableLinkeditJettison, PanicNoKextDump, PowerTimeoutKernelPanic, ProvideCurrentCpuInfo | true |
| Kernel | DisableIoMapper, DisableIoMapperMapping | **false** (AppleVTD) |
| Kernel | SetApfsTrimTimeout | -1 |
| UEFI | EnableVectorAcceleration, IgnoreInvalidFlexRatio, ReleaseUsbOwnership, RequestBootVarRouting | true |

UEFI drivers: OpenRuntime, OpenCanopy, HfsPlus, AudioDxe, ResetNvramEntry.

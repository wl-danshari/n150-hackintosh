# 4. Power consumption

Goal: idle power on par with Linux on the same machine. All numbers are **CPU package power**, not wall power, so the fan and the other parts aren't included.

This page goes from [how to measure](#how-to-measure) to the [results](#stages), then the [findings](#findings) behind them. A [Linux-only issue](#wi-fi-card-blocks-deep-idle-linux) has its own section, and the page ends with [power under load](#power-under-load-pl1--pl2).

## How to measure
The CPU keeps its own running totals of energy used and time spent in each idle state, in registers called MSRs. This build reads them with [VoltageShift](https://github.com/sicreative/VoltageShift) at the start and end of a quiet window; the difference gives the average power and the share of time in each state. Nothing runs in between, so measuring doesn't disturb the result. Linux's `turbostat` reads the same registers, so the two systems compare directly.

| MSR | What it counts |
|---|---|
| 0x611 | energy, whole package |
| 0x639 / 0x641 | energy, CPU cores / GPU (the remainder is the rest of the chip, "uncore") |
| 0x60D, 0x3F8, 0x3F9, 0x630, 0x632 | time in package states PC2, PC3, PC6, PC8, PC10 |
| 0x606, 0x10 | energy unit, and the clock that the state times are compared with |

`tools/idle-power.sh` does this: six 30 s windows with the display on, then six with it off. It reports the **best** window (what the hardware can do) and the **average** (what you get in practice).

For a clean result:
- Wait 5+ minutes after login, then quit browsers, applications, and any power monitor. Intel Power Gadget alone adds ~0.1 W.
- Unplug the wireless keyboard's receiver. Two Logitech receivers cost ~0.09 W here, with the display on or off, and the keyboard's is the noisy one: with only the mouse's left in, that cost is gone. `WAIT=60 bash tools/idle-power.sh` leaves a minute to unplug them.
- Keep your hands off the keyboard and mouse until it finishes.
- Run it from the Terminal app.
- Change one thing per boot.
- Check PC8 with the display on: ~80 % is healthy. Near 0 % means the machine is in the [busy-chipset-link state](#busy-chipset-link-07-w), which adds ~0.7 W. Sleep the display once and run it again.

Other tools answer different questions, and their numbers shouldn't be mixed with the ones above:
- **`powermetrics`** estimates power from a model and reads lower than the MSRs. It is useful for logging a whole night.
- **IOReport** (`tools/pkgcause.sh`, `tools/dmiwatch.sh`) shows *why* the package leaves an idle state, not how much power it uses. Its sampling disturbs the result.

## Stages
Each stage adds one thing to the one before. "Fresh install" means macOS with this repo's EFI and BIOS settings, but without TCSSIdle.

| Stage | Display on, average | Display off, best | Display off, average |
|---|---|---|---|
| 1a. Fresh install, [stuck in PC3](#busy-chipset-link-07-w) (busy chipset link) | 1.80 W\*, PC3 ~62 %, PC8 0 % | clears once the display sleeps | clears once the display sleeps |
| 1b. Fresh install, [stuck in PC6](#package-held-in-pc6) | 1.10 W, PC6 ~59 %, PC8 ~6 % | clears once the display sleeps | clears once the display sleeps |
| 2. Fresh install, not stuck | 0.83 W, PC8 ~81 % | 0.67 W, PC8 ~94 % | 0.77 W, PC8 ~91 % |
| **3. With [TCSSIdle](#tcssidle)** (`tccoldauto=1`), this build | **0.34 W**, PC8 ~82 % | **0.19 W**, PC8 ~95 % | **0.31 W**, PC8 ~92 % |
| 4. With the [shader cache fix](#once-a-minute-lock-screen-work-display-off) too (opt-in, not used here) | 0.34 W, PC8 ~82 % | 0.19 W, PC8 ~94 % | 0.24 W, PC8 ~92 % |
| *For comparison:* Linux Mint 22.3, kernel 7.0, Wi-Fi port's latency request ignored | 0.43 W, PC8 ~74 % | 0.16 W, PC8 ~98 % | 0.16 W, PC8 ~98 % |

\* From an earlier setup (6 Dec 2026), before TCSSIdle, so compare it with that day's healthy reading rather than with stage 2: 1.02 W, PC8 ~69 %. Being stuck in PC3 cost ~0.8 W that day, close to the ~0.7 W seen with TCSSIdle.

**Stages 1a and 1b, the stuck states.** Some boots end up in one of them, and both clear once the display has slept. They behave differently, so they are treated as two problems, both [pending investigation](#c-pending-investigation):
- **1a, PC3:** the link between the CPU and the chipset keeps waking up, ~3,000 times a second. Seen on 6 of 8 logged boots in an earlier setup with another monitor, and on none of 8 in the current one.
- **1b, PC6:** the link is quiet. Seen on 3 of 8 fresh boots in the current setup.

TCSSIdle prevents neither: both have also been seen with it on (1.18 W in PC3, 0.74 W in PC6).

**Stage 2 to 3:** TCSSIdle saves about **0.5 W** with the display on or off. PC8 is the same without it, so PC8 alone doesn't show this problem.

**Stage 3 to 4:** the shader cache fix saves ~0.07 W on average, only with the display off.

**Against Linux:** with the display on, macOS now uses less (0.34 W against 0.43 W). With the display off, Linux is still ahead, see [Remaining gap](#remaining-gap). Neither system has ever been seen in PC10.

**How these were measured:** on 21 and 22 Dec 2026 (except 1a) with a Dell U2419H at 60 Hz, macOS with `tools/idle-power.sh` and Linux with `turbostat`. No wireless receivers on Linux; on macOS the mouse's was left in for some runs. Stage 1a is the average of two 30 s windows on 6 Dec, with VoltageShift; its idle-state shares come from `powermetrics`. Stages 1b and 2 are two runs in the same boot, before and after the display had slept once. Stage 3 is one run. Stage 4 is three runs that agree.

## Findings
All of these are about macOS.

| | Finding | Cost | Status |
|---|---|---|---|
| **A** | **Identified, with a fix** | | |
| | [Type-C subsystem never idles](#tcssidle) | ~0.5 W, display on or off | Fixed by TCSSIdle |
| **B** | **Identified, opted out of the fix** | | |
| | [Lock screen rebuilds its shaders every minute](#once-a-minute-lock-screen-work-display-off) | ~0.07 W on average, display off | A fix exists, not used because of its security trade-off |
| **C** | **Pending investigation** | | |
| | [Package held in PC6](#package-held-in-pc6) | ~0.3 W until the display sleeps once | Seen on 3 of 8 fresh boots, cause unknown |
| | [Busy chipset link](#busy-chipset-link-07-w), package held in PC3 | ~0.7 W until the display sleeps once | Not seen since the monitor was changed, cause unknown |
| | [Remaining gap to Linux](#remaining-gap) | ~0.15 W on average, display off; the lock screen shaders are about half of it | Missing display firmware suspected |

## A. Identified, with a fix

### TCSSIdle
A small kext written for this build, installed and in daily use. It resets the Type-C subsystem (TCSS) once after every cold boot, warm boot and wake, because the firmware leaves it in a state that can't idle. It isn't published yet.

**Problem:** the Type-C subsystem (TCSS) never idled under macOS, costing ~0.5 W, even though nothing was plugged into it.

**How it was found:** by comparing with Linux, which powers down PCI devices that nobody is using; the Type-C controller was among them ([full list](#unused-devices-linux-vs-macos)). Disabling TCSS in BIOS then gave an instant saving on macOS at active idle. TCSSIdle keeps TCSS enabled (so its USB 3 lanes still work) and gets the same saving.

**Cause:** after boot and after every S3 resume, the firmware leaves the TCSS xHCI (8086:464E) with status bits pending (USBSTS `0x18`: event interrupt + port change detected). Nothing in macOS clears that state, so the subsystem can't idle. Clearing just the status bits doesn't help.

**Fix:** TCSSIdle runs **one cycle through TC-cold**, 30 s after boot and 30 s after each wake:
1. Halt the controller and save its state (xHCI Controller Save State).
2. Put it in D3hot (`_PS3`, PMCSR), then call the BIOS method `\_SB.PC00.TCOF`, which sets `TD3C` (bit 15 at IOM register 0x40) to request TC-cold.
3. After 1 s: `TCON`, D0, `_PS0`, restore state, run again.

Afterwards the controller runs normally and the subsystem idles on its own until the next S3 resume. Hotplug is fine: a full-speed 5 Gbps transfer and unplug on a TCSS port did not bring the extra power back.

Boot-arg `tccoldauto=1` enables it. Status: `sysctl debug.tccold_status`.

**Across sleep:**
- Before system sleep, restart or shutdown, TCSSIdle makes sure the controller is out of TC-cold, so Apple's USB driver never meets a powered-off controller.
- Tested overnight with maintenance wakes: no problems.
- Open: a maintenance wake lasts ~45 s, so for most of it the 30 s delay hasn't passed yet. During those wakes the package stayed in PC2/PC3 at ~1.1 W for about half the window, then went back to C6/C8. A shorter delay on wake is worth testing.

#### Unused devices: Linux vs macOS
Linux powers down PCI devices that nobody is using, on its own. Its system information tool shows them greyed out. State at idle on 14 Dec 2026:

| Device | Linux | macOS |
|---|---|---|
| Type-C USB controller TXHC (00:0d.0) | D3cold, suspended | doesn't idle on its own; fixed by TCSSIdle |
| eMMC controller (00:1a.0, 8086:54c4; no eMMC fitted) | D3hot, suspended | no driver; power state not checked |
| HD Audio (00:1f.3) | D3hot, suspended | no driver; power state not checked |
| Management Engine interface (00:16.0), SMBus (00:1f.4) | suspended, still in D0 | not checked |

D3hot means switched off but still reachable; D3cold means power removed. This list is what led to TCSSIdle. Whether the other devices cost anything on macOS is not known: best-case idle power with the display on is already below Linux.

The **ISA bridge** (00:1f.0, 8086:5481) is the chipset's eSPI/LPC controller, which connects the ITE IT8613 chip. Linux leaves it in D0 and reports the chipset's SPI/eSPI and eMMC blocks as power-gated.

## B. Identified, opted out of the fix

### Once-a-minute lock screen work (display off)
**Problem:** with the display off, every 30 s window containing the start of a minute used 0.41 W instead of ~0.20 W. The average was 0.31 W, so turning the display off saved almost nothing.

**How it was found:**
1. `tools/idle-power.sh` showed alternating low and high windows with the display off. The high ones all contained a full minute.
2. The system log showed the compiler service (`MTLCompilerService`) building shaders for the lock-screen process (`loginwindow`) at those moments: 39 when the display turned off, then about 15 at every full minute, 900 an hour all night. There were none while the display was on.
3. The same log showed Metal failing to create its cache folder, with `errno 13` (permission denied).
4. `tools/shadercache.sh check` traces file access with `fs_usage`, and showed which folder: 73 refused attempts in 20 s on root's private cache folder.

**Cause:** macOS normally saves finished shaders and reuses them. `loginwindow` starts as root and then acts as the logged-in user, so Metal picks root's cache folder but isn't allowed into it. Nothing gets saved, so the shaders are rebuilt every time, which is CPU work.

**This build leaves it as it is.** It isn't known whether a real Mac does the same, and the fix below has a security trade-off.

**How it can be addressed (optional):** `tools/shadercache.sh fix` lets the logged-in user pass through root's cache folder (not list it), and own the one folder for the lock screen's shaders. Tested here, then undone:

| Display off | Before | After |
|---|---|---|
| Shader builds in 80 s | 55–70 | 0 |
| Average power | 0.31 W | **0.24 W** |
| Windows with a full minute | 0.41 W | ~0.25 W |

- **Trade-off:** any program running as that user could then change the shaders the lock screen loads, and that is where the password is typed. It could also open files in root's cache folder that everyone may read, if it knows their exact names. `tools/shadercache.sh undo` reverts it.
- **It survived a cold boot:** no refusals and only 5 builds, all as the display first turned off.
- `check` shows which folder is refused and `test` counts the builds. Neither changes anything.
- **Left over:** full minutes still cost ~0.05 W more than the rest, probably the lock screen redrawing.
- **Ruled out:** the large lock-screen clock. Setting it to Never (System Settings → Wallpaper) changes nothing.
- **A second process:** after every boot, `mediaanalysisd` (photo and video analysis) has about 1,500 shaders built within 1–2 minutes. It used only 13 s of CPU time in 13 hours, so it isn't worth chasing.
- **On a real Mac:** not checked. The refusal comes from Apple's own code, but the shader compiler here is WhateverXe's, so each rebuild may cost more than on a real Mac.

## C. Pending investigation

### Package held in PC6
**Problem:** on three of eight fresh boots, the package spent 56–60 % of the time in PC6 and only 5–6 % in PC8 with the display on. That costs ~0.3 W. **Letting the display sleep once clears it.** The cause is not known.

The clearest case is a cold boot on 22 Dec 2026, measured twice without restarting (TCSSIdle not loaded):

| Display on, average | Package | PC2 | PC6 | PC8 | DMI wakes |
|---|---|---|---|---|---|
| First run, 7 minutes after boot | 1.10 W | 29 % | 59 % | 6 % | 59/s |
| Second run, after the display had slept once | **0.83 W** | 13 % | 1 % | **81 %** | 7/s |

- **It doesn't go away by waiting:** all six windows of the first run were the same, over three minutes.
- **Only the display-on state is affected.** With the display off, the best window was 0.67 W in both runs.
- **TCSSIdle isn't the cause:** it happened on 2 of 4 boots without it and 1 of 4 with it. That is too few to say whether TCSSIdle makes it rarer.
- **A noisy USB receiver may help trigger it, but doesn't keep it going.** On 22 Dec the wireless keyboard's receiver was plugged in at boot; it was out during both runs, and the package stayed in PC6 until the display slept. On 20 Dec a display sleep cleared it with both receivers still in, and two other boots with both in were fine.
- **It happens after cold boots and after restarts.** A similar reading also came up once later in a boot, with apps running.

It is a different state from the [busy chipset link](#busy-chipset-link-07-w):

| | Held in PC6 | Busy chipset link |
|---|---|---|
| Package sits in | PC6 | PC3 |
| Extra power | ~0.3 W | ~0.7 W |
| Seen in the current setup | 3 of 8 fresh boots | 0 of 8 |
| CPU–chipset link (DMI) | quiet, 59 wakes a second | busy, ~3,000 wakes a second |

A display sleep clears both, so how the display is set up at boot may play a part in both. That isn't proven.

Next: run `tools/pkgcause.sh` while it is held, before any display sleep, to see what stops the package from going deeper.

### Busy chipset link (+0.7 W)
**Problem:** sometimes the package can't reach its deepest idle state (PC8) and sits in PC3, using ~0.7 W more (with the display on, about 1.2 W with TCSSIdle and 1.8 W without). It has been seen right after a fresh boot, after waking from S3, and during normal use. **A display sleep always clears it**, and it stays cleared until it happens again.

**Not seen so far in the current setup** (eight fresh boots, 20–22 Dec 2026). The boots that showed it, 6 of the 8 logged, were at another location with a different setup:

| | When it happened | Now |
|---|---|---|
| Monitor | ViewSonic VA2432 at 100 Hz | Dell U2419H at 60 Hz |
| Keyboard and mouse | wired | wireless |
| Network | another one | current one |

**The ViewSonic is the main suspect**, because a display sleep always clears the state and it hasn't come back since the monitor was changed. Every logged run on it was at 100 Hz with 8-bit colour. At 50, 60 and 75 Hz macOS sends it 10-bit colour, which looks wrong ([ADLN.md](https://github.com/wl-danshari/WhateverXe/blob/adln/ADLN.md#known-issues), issue 2), so those rates weren't used and it isn't known whether they trigger this too. The Dell also gets 8-bit colour, so 8-bit alone isn't the cause. And 100 Hz alone isn't enough: after a display sleep, the same monitor at 100 Hz idled normally (~0.46 W, PC8 ~70 %). If it is the display, how it is set up at boot matters more than the refresh rate itself.

To settle it: connect the ViewSonic with everything else unchanged and restart a few times.

**How it shows up:** IOReport package-C-state break causes (`tools/pkgcause.sh`) show ~3,000–3,600/s `PC2R_DMI_OUT_OF_L1`: the link between the CPU and the chipset (DMI) keeps waking up. Interrupts stay low and no process is busy.

**Ruled out so far** (each tested with the state present):
| Suspect | Test | Result |
|---|---|---|
| Firmware's boot display power wells | WhateverXe test patch released them early | Released, no change |
| Display memory plan, display clock, DDC/GMBUS | Register readouts, stuck vs cleared | Same in both states |
| Audio DSP | BIOS → Audio DSP disabled | Fewer cases at first, but the state still happens |
| HD Audio | BIOS → HD Audio fully disabled | Still happens (14 Dec 2026) |
| Ethernet, USB input devices | Unplugged while stuck (`tools/fresh-bisect.sh`) | No change |
| NVMe | Power-state residency | No change |
| System sleep | Seen without any sleep | Not needed to trigger it |

**Another suspect: the Wi-Fi card**, which causes a very similar but permanent state [on Linux](#wi-fi-card-blocks-deep-idle-linux). The macOS state may have a different cause: there PC8 reaches ~94 % with the display off and the card fitted, which a permanent 61 µs request would prevent.

Next: while macOS is stuck, check whether LTR is on in the card there and switch it off. Booting macOS without the card is the definitive test.

**Tracking it:** `tools/dmiwatch-agent.sh install` runs `tools/dmiwatch.sh` at every login. It samples every 60 s and, when the link becomes busy, saves the break causes, top CPU users and the last 3 minutes of the system log, to find what starts it.

### Remaining gap
With the display off, macOS averages 0.31 W (0.24 W with the optional shader cache fix) and Linux 0.16 W; at best macOS reaches 0.19 W. Both spend over 90 % of the time in PC8. Linux loads Intel's display firmware (DMC), which lets the display engine enter its DC5 power state; WhateverXe doesn't load DMC. That is the likely reason, not proven yet.

## Wi-Fi card blocks deep idle (Linux)
**Problem:** with the BCM94360NG fitted, Linux never reaches PC8 and uses ~0.43 W more with the display on. Before the card was fitted it did reach PC8.

**Cause:** the card sits on root port 7 (00:1c.6), and that root-port group (`SOUTHPORT_B` in Linux's `pmc_core`) asks the chipset for a maximum latency of 61 µs. That is shorter than the time PC8 needs to wake up, so the package stays in PC3. The last two rows are from `ltr-source.sh`, same result in three runs (20–21 Dec 2026):

| Linux, display on | Latency request | Package | PC3 | PC8 |
|---|---|---|---|---|
| Before the card was fitted (2 Dec 2026) | none | 0.40 W | 5 % | 75 % |
| As is | 61,440 ns | 0.85–0.86 W | 86 % | 0 % |
| LTR off in the card and its root port | none | **0.42–0.43 W** | 5 % | **74 %** |

- **Without the card, Linux was slightly lower still:** 0.40 W with the display on and 0.14 W with it off, against 0.42–0.43 W and 0.16 W now with the request ignored. The USB devices, and possibly the monitor, were different then, so the ~0.02 W can't be pinned on the card.
- **Another card means new numbers.** An Intel Wi-Fi card would make its own latency request, so both systems would have to be measured again.
- **The card sends the request.** LTR is on at both ends of the link under Linux, and the root port's override registers read 0, so the BIOS isn't forcing a value.
- **The BIOS setting doesn't help:** LTR on Auto or Disabled for root port 7 gives the same result.
- **The link's power state isn't the problem:** PCIe L1 (ASPM) is already on and changes nothing.
- **Turning the display off doesn't clear it on Linux:** 0.78 W, PC3 96 %, PC8 0 %.

**Workaround:** switch LTR off in the card and its root port, or tell the chipset to ignore the request, as in the Linux results above. Linux needs it again at every boot.

## Power under load (PL1 / PL2)
| Limit | Stock | This build |
|---|---|---|
| PL1, longer loads | 6 W | 10 W (28 s) |
| PL2, short bursts | 25 W | 15 W |

**Why raise PL1 in a build about low power?** The limits are ceilings, not targets: they only act under heavy load, and at idle the package uses about 0.3 W whatever they are. Even one busy core uses ~7.5 W, and all four want 8–12 W, so the stock 6 W would slow down anything that runs longer than a short burst. The cost is more power and heat while such work runs. PL2 went down, not up. Whether a lower PL1 would use less energy for the same work wasn't measured.

The board is actively cooled by **one fan**. A fanless N150 system would probably need lower limits.

The limits apply to the whole package, not just the cores. Measured with Intel Power Gadget on macOS (21 Dec 2026):

| Load | Package | Clock |
|---|---|---|
| One core | ~7.5 W | up to 3.6 GHz |
| All cores, pure arithmetic, 75 s | 8.3 W | 2.9 GHz throughout |
| All cores, H.264 software encode, first ~45 s | 11.8 W | 2.9 GHz |
| The same encode after that | 9.9 W (held by PL1) | 2.7 GHz |

- **PL2 at 15 W is never reached** by the CPU alone: the highest reading was 12.5 W.
- **PL1 at 10 W costs about 7 % speed** in long, heavy all-core work. 12 W would avoid that.
- Temperature isn't the limit: 66 °C at most, with the fan.

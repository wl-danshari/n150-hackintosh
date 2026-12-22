#!/bin/zsh
# Find what keeps the package at PC3 after a fresh boot (before any display sleep).
# Each step logs PCH-link wakeups (PC2R_DMI_OUT_OF_L1/s), PC3 entries/s, PC3:PC8 split,
# interrupt rates (IGPU = display, PXSX = NVMe + both I226) and NVMe power-state residency.
# The key step is 4: sampled automatically WHILE the display is asleep.
#  - DMI wakes stop while dark            -> display path (WhateverXe / framebuffer)
#  - DMI wakes continue while dark        -> NVMe / Ethernet / USB side
# No sudo. Run ~5 min after login, Claude app and Power Gadget quit, BEFORE the display has slept.
# Usage: zsh tools/fresh-bisect.sh [seconds per step=10]
S=${1:-10}; HERE=${0:A:h}
OUT=${LOG:-${0:A:h}/../logs}/fresh-bisect-$(date +%Y%m%d-%H%M).txt
mkdir -p ${OUT:h}
[[ -x $HERE/gpureport ]] || swiftc -O $HERE/gpureport.swift -o $HERE/gpureport || exit 1
sample() {   # $1 = label
  $HERE/gpureport $S pmtelemetry_cpu "Interrupt Statistics (by index)" NVMe 2>/dev/null |
  awk -v s=$S -v label="$1" '
    /PC2R_DMI_OUT_OF_L1 =/ {d=$NF; if (d<0) d+=65536}
    /PKGC_C3_ENTRANCE_COUNTER =/ {c=$NF; if (c<0) c+=65536}
    /MSR_IA32_PKG_C3_RESIDENCY =/ {p3=$NF}
    /MSR_IA32_PKG_C8_RESIDENCY =/ {p8=$NF}
    /\/IGPU .*First Level Interrupt Handler Count =/ {ig+=$NF}
    /\/PXSX .*First Level Interrupt Handler Count =/ {px+=$NF}
    /NVMe Power States/ {sub(/.*total=[0-9]+: /,""); nv=$0}
    END {t=p3+p8; printf "%-26s DMI %5.0f/s  PC3in %5.0f/s  PC3:PC8 %3.0f%%:%3.0f%%  IRQ igpu %4.0f/s pxsx %3.0f/s  NVMe %s\n",
         label, d/s, c/s, t?100*p3/t:0, t?100*p8/t:0, ig/s, px/s, nv}'
}
step() {     # $1 = instruction, $2 = label
  print -n "\n>> $1, then press Return (sampling starts 10 s later; don't touch anything) "; read
  sleep 10; sample "$2" | tee -a $OUT
}
{ echo "fresh-bisect $(date '+%F %T')  uptime:$(uptime | sed 's/.*up//;s/,.*//')  ${S}s per step"
  pmset -g log | grep 'Display is turned' | tail -1 | sed -E 's/ +Notification[[:space:]]+/  /'; } | tee $OUT
echo "(the line above must be from BEFORE this boot, or the fresh state is already gone)"
echo "Hands off keyboard/mouse during each sample: screen redraws raise IGPU IRQs."
sleep 5; sample "1 baseline (fresh)" | tee -a $OUT
step "Unplug the Ethernet cable"                       "2 Ethernet unplugged"
step "Unplug USB keyboard/mouse within 10 s"           "3 + USB input unplugged"
print -n "\n>> Plug everything back in. Press Return: the display sleeps, is sampled dark, then wakes by itself "; read
pmset displaysleepnow; sleep 15
sample "4 display ASLEEP" | tee -a $OUT
caffeinate -u -t 2; sleep 15
sample "5 after display wake" | tee -a $OUT
echo "saved to $OUT"

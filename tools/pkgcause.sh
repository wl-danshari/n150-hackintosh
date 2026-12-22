#!/bin/zsh
# Package C-state break causes and residencies from IOReport pmtelemetry (no sudo).
# Compare a fresh boot with the state after one display sleep/wake.
# Usage: zsh tools/pkgcause.sh <label> [seconds=30]
# Quit the Claude app / Power Gadget first; keep the session idle while it samples.
L=${1:?label, e.g. fresh or afterwake}; S=${2:-30}
OUT=${LOG:-${0:A:h}/../logs}/pkgcause-$L-$(date +%Y%m%d-%H%M).txt
mkdir -p ${OUT:h}
{
echo "label $L  window ${S}s  $(date '+%F %T')  uptime:$(uptime | sed 's/.*up//;s/,.*//')"
ioreg -l -w0 | grep -m1 '"N97FBWMLive" =' >/dev/null && echo "(display state: see wmlive/wellrelease)"
swift ${0:A:h}/gpureport.swift $S pmtelemetry_cpu pmtelemetry_ltr 2>&1 |
  grep -E "cstate_counter|PKG_C[0-9]+_RESIDENCY|PKG_IA_C0_ANY =|PKG_GT_C0_ANY|ltr" | grep -v "= 0$" |
  sed -E 's/^pmtelemetry_[a-z]+\/([a-z_ ]+) \[[^]]*\] /\1: /'
} | tee $OUT
echo "saved to $OUT"

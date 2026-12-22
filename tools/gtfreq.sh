#!/bin/zsh
# Sample WhateverXe's N97GTPowerSample (ADL-N host scheduler) to see where the GPU
# frequency ceiling comes from. Usage: zsh tools/gtfreq.sh [samples] [interval_s]
# Run it while something keeps the GPU busy (e.g. a WebGL demo or a Metal benchmark).
# Each ioreg read takes one sample; WhateverXe allows 512 per boot, so keep runs short.
N=${1:-15}; I=${2:-2}
OUT=${LOG:-${0:A:h}/../logs}/gtfreq-$(date +%H%M%S).txt
mkdir -p ${OUT:h}
u32() { local s=${h:$(( $1*16 )):8}; echo $((16#${s:6:2}${s:4:2}${s:2:2}${s:0:2})); }
{
echo "time      actualMHz  reqMHz  boostMHz  lastSetMHz  RP0MHz  RPnMHz  calls/answered  limits(now|log)"
for i in $(seq $N); do
  h=$(ioreg -l -w0 | grep -m1 '"N97GTPowerSample" =' | sed -E 's/.*<([0-9a-f]+)>.*/\1/')
  [[ -z $h ]] && { echo "N97GTPowerSample not found"; exit 1; }
  [[ $(u32 1) == 1 ]] || { echo "$(date +%T)  sample not valid (read limit reached?)"; sleep $I; continue; }
  rpstat=$(u32 3); caps=$(u32 15); last=$(u32 14)
  act=$(( ((rpstat>>11)&0x1FF)*50/3 ))
  req=$(( $(u32 7)*50 )); boost=$(( $(u32 8)*50 ))
  lastset=$(( (last>>23)*50/3 ))
  rp0=$(( (caps&0xFF)*50 )); rpn=$(( ((caps>>16)&0xFF)*50 ))
  lim="-"
  if (( ${#h} >= 17*16 )); then   # patch 4: slot 16 = GT0_PERF_LIMIT_REASONS
    r=$(u32 16); lim=$(printf "0x%04x|0x%04x" $((r&0xFFFF)) $(((r>>16)&0xFFFF)))
    for bn in 0:PROCHOT 1:THERMAL 5:RATL 6:VR_ALERT 7:VR_TDC 8:PL4 10:PL1 11:PL2; do
      (( (r>>${bn%%:*})&1 )) && lim="$lim ${bn#*:}"
    done
  fi
  printf "%s  %8d  %6d  %8d  %10d  %6d  %6d  %s/%s  %s\n" $(date +%T) $act $req $boost $lastset $rp0 $rpn $(u32 12) $(u32 13) "$lim"
  sleep $I
done
} | tee $OUT
echo "saved to $OUT"

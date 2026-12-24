#!/bin/bash
# Best-case idle: package power and time in each package C-state, display on and then off.
# Reads the CPU's own running counters once at the start and once at the end of each window.
# Nothing runs in between, so the measurement doesn't disturb what it measures.
# The percentages are shares of real time (like turbostat's Pkg%pc8 on Linux).
# Display on and display off are each split into several windows, because macOS starts background jobs at random:
# "best" is the machine truly idle, "average" is what you get in practice.
# Usage: bash idle-power.sh [windows=6] [seconds=30]    same for display on and off; ~7 min; hands off until done
# Fresh boot: WAIT=300 bash idle-power.sh    start it right after login; it waits 300 s with the display kept on,
#   then measures. Needed because the display turns off by itself after a few minutes.
# Label the boot: LABEL=cold bash idle-power.sh   (cold = from power off, warm = restart; macOS can't tell)
# Also logs chipset-link (DMI) wakes for 5 s before the display-on and display-off parts (stuck state = DMI > 1000/s,
#   PC8 ~0), and which processes asked for shader compiles during the run.
# Before: 5+ min after login; quit Claude, Power Gadget, RAPLBar and browsers.
N=${1:-6}; SO=${2:-30}; HERE=$(cd "$(dirname "$0")" && pwd); VS=${VS:-$HERE/voltageshift}
mkdir -p "${LOG:-$HERE/../logs}"; OUT=${LOG:-$HERE/../logs}/idle-power-${LABEL:+$LABEL-}$(date +%Y%m%d-%H%M%S).txt
sudo -v || exit 1
rd() { local v; v=$(sudo "$VS" read "$1" 2>&1 | grep -oE '\(([01]{8} ?){8}\)' | tail -1 | tr -d '() ')
       [ -n "$v" ] || { echo "could not read MSR $1" >&2; exit 1; }; echo $((2#$v)); }
# One set of readings: time, clock (0x10), package/cores/GT energy, PC2 PC3 PC6 PC8 PC10.
# Every read costs a little energy itself, so package energy is read LAST at the start of a window and
# FIRST at its end: the other reads then fall outside the window. Always printed in the same order.
snap() {  # snap start|end
  local t p c g k r2 r3 r6 r8 r10
  if [ "$1" = end ]; then
    t=$(now); p=$(rd 0x611) && c=$(rd 0x639) && g=$(rd 0x641) && k=$(rd 0x10) || return 1
  fi
  r2=$(rd 0x60D) && r3=$(rd 0x3F8) && r6=$(rd 0x3F9) && r8=$(rd 0x630) && r10=$(rd 0x632) || return 1
  if [ "$1" != end ]; then
    k=$(rd 0x10) && g=$(rd 0x641) && c=$(rd 0x639) || return 1; t=$(now); p=$(rd 0x611) || return 1
  fi
  echo "$k $p $c $g $r2 $r3 $r6 $r8 $r10 $t"
}
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
ESU=$(rd 0x606) || exit 1; ESU=$(( (ESU >> 8) & 31 ))
# make sure voltageshift's kext is loaded and everything is read once before the first window
snap start >/dev/null || exit 1
say() { echo "$@" | tee -a "$OUT"; }
window() {  # window <label> <seconds>
  local a b; a=$(snap start) || exit 1; sleep "$2"; b=$(snap end) || exit 1
  echo "$a $b" | awk -v l="$1" -v e="$ESU" '
    function w(i,  d){ d=$(i+10)-$i; if(d<0)d+=4294967296; return d/2^e/($20-$10) }
    function r(i){ return 100*($(i+10)-$i)/($11-$1) }
    { printf "%-12s package %.3f W (cores %.3f, GT %.3f, rest %.3f)   PC2 %.1f%%  PC3 %.1f%%  PC6 %.1f%%  PC8 %.1f%%  PC10 %.1f%%\n",
      l, w(2), w(3), w(4), w(2)-w(3)-w(4), r(5), r(6), r(7), r(8), r(9) }' | tee -a "$OUT"
}
dmi() {  # 5 s IOReport sample, between windows so it never overlaps a measurement
  local g=$HERE/gpureport; [ -x "$g" ] || g="swift $HERE/gpureport.swift"
  $g 5 pmtelemetry_cpu 2>/dev/null | awk -v l="$1" 'function v(x){ return x<0 ? x+65536 : x }
    /PC2R_DMI_OUT_OF_L1 =/{d=v($NF)} /PC7_PCH_NACK =/{n=v($NF)} /PKG_C8_RESIDENCY =/{seen=1}
    END{ if(!seen){printf "%-12s DMI n/a (no IOReport data yet, normal for a few minutes after login)\n",l; exit}
         printf "%-12s DMI %d/s  NACK %d/s%s\n", l, d/5, n/5, (d/5>1000 ? "   <-- STUCK STATE (busy chipset link)" : "") }' | tee -a "$OUT"
}
CAF=""; trap '[ -n "$CAF" ] && kill $CAF 2>/dev/null' EXIT
caffeinate -d & CAF=$!   # keep the display on until the display OFF part
if [ "${WAIT:-0}" -gt 0 ]; then
  echo "waiting $WAIT s with the display on; quit your apps now, then hands off"
  end=$(( $(date +%s) + WAIT )); while [ "$(date +%s)" -lt $end ]; do sudo -v; sleep 20; done
fi
say "# idle  $(date '+%F %T')  uptime$(uptime | sed 's/.*up//;s/,.*//')  on and off ${N}x${SO}s each  label ${LABEL:-none}"
run=$(ps -Axo comm | grep -oE "Claude\.app|Intel Power Gadget\.app|RAPLBar|dmiwatch|Google Chrome\.app|Microsoft Edge\.app|Safari\.app/Contents/MacOS|Visual Studio Code\.app|OneDrive\.app" | sort -u | tr '\n' ' ')
[ -n "$run" ] && say "WARNING: still running: $run(quit these for a clean result)"
say "$(system_profiler SPDisplaysDataType | grep -m1 "UI Looks" | sed 's/^ *//')"
kl=$(ioreg -lw0 -r -n TXHC -d 3 | grep -c '"UsbRTD3Supported" = Yes'); bt=$(sysctl -n kern.boottime | sed -E 's/.*sec = ([0-9]+),.*/\1/')
off=$(pmset -g log | grep 'Display is turned off' | awk -v b="$(date -r "$bt" '+%Y-%m-%d %H:%M:%S')" '$1" "$2 > b' | wc -l | tr -d ' ')
say "TCSSIdle: $([ "$kl" -gt 0 ] && echo active || echo not active)   display turned off since boot: $off times"
echo "hands off now"; sleep 15
T0=$(date "+%Y-%m-%d %H:%M:%S"); dmi "DMI (on)"
for ((i=1; i<=N; i++)); do window "display ON" "$SO"; done
kill $CAF 2>/dev/null; wait $CAF 2>/dev/null; CAF=""
pmset displaysleepnow; sleep 15; dmi "DMI (off)"
for ((i=1; i<=N; i++)); do window "display OFF" "$SO"; done
for m in ON OFF; do
awk -v m="$m" '$1=="display" && $2==m {p=$4; c=$7+0; for(i=1;i<=NF;i++)if($i=="PC8")q=$(i+1); n++; sp+=p; sc+=c; sq+=q+0
     if(n==1||p<bp){bp=p;bc=c;bq=q}}
     END{printf "display %-4s best %.3f W (cores %.3f, PC8 %s)   average %.3f W (cores %.3f, PC8 %.1f%%)\n",tolower(m)":",bp,bc,bq,sp/n,sc/n,sq/n}' "$OUT" | tee -a "$OUT"
done
caffeinate -u -t 2
sc=$(/usr/bin/log show --start "$T0" --style compact --predicate 'process == "MTLCompilerService" AND eventMessage CONTAINS "Compilation BEGIN"' 2>/dev/null |
     grep -oE 'ParentProcessName=[^ )_]+' | sort | uniq -c | awk '{printf "%s %s  ", $2, $1}' | sed 's/ParentProcessName=//g')
say "shader compiles during the run: ${sc:-none}"
say "$(pmset -g log | grep 'Display is turned' | tail -2 | sed -E 's/ +Notification[[:space:]]+/  /;s/ +$//')"
say "(the first line should be \"off\" before the display OFF window, the second \"on\" after it)"
say "saved to $OUT"

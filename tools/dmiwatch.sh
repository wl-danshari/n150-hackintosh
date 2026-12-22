#!/bin/zsh
# Watch for the "stuck in PC3, high DMI wakes" state and catch the moment it starts.
# Every INTERVAL s: a 5 s IOReport sample (no sudo) -> one timestamped line.
# When DMI wakes go above THRESH/s, it also saves the last 3 minutes of the system log,
# the display/lock events and the top CPU users, so we can see what started it.
# Usage: zsh ~/Developer/Hackintosh/tools/dmiwatch.sh [interval=60] [thresh=1000]
# Leave it running in a Terminal tab; Ctrl-C to stop.
I=${1:-60}; T=${2:-1000}; D=${0:A:h}; DIR=${LOG:-${0:A:h}/../logs}; mkdir -p $DIR
for n in {1..60}; do [ -d $DIR ] && break; sleep 5; done   # at login the shared volume may mount late
OUT=$DIR/dmiwatch-$(date +%Y%m%d-%H%M).txt
GR=$D/gpureport; [ -x $GR ] || GR="swift $D/gpureport.swift"
bad=0
hda=$(ioreg -p IOService -lw0 -r -n "HDAS@1F,3" | grep -m1 class-code | grep -oE "<[0-9a-f]+>")
echo "dmiwatch  every ${I}s  threshold ${T}/s  boot $(sysctl -n kern.boottime | sed -E 's/.*\} //')  HD Audio ${hda:-absent (disabled in BIOS)}" | tee $OUT
while true; do
  line=$(${=GR} 5 pmtelemetry_cpu 2>/dev/null | awk '
    function v(x){ return x<0 ? x+65536 : x }
    /PC2R_DMI_OUT_OF_L1 =/{d=v($NF)} /PC7_PCH_NACK =/{n=v($NF)}
    /PKG_C2_RESIDENCY =/{p2=$NF} /PKG_C3_RESIDENCY =/{p3=$NF}
    /PKG_C6_RESIDENCY =/{p6=$NF} /PKG_C8_RESIDENCY =/{p8=$NF}
    END{s=p2+p3+p6+p8; if(s==0)s=1
        printf "%d %d %.0f %.0f %.0f", d/5, n/5, 100*p3/s, 100*p6/s, 100*p8/s}')
  read dmi nack pc3 pc6 pc8 <<< "$line"
  if [[ "$pc3 $pc6 $pc8" == "0 0 0" ]]; then echo "$(date +%T)  (no IOReport data yet: normal for a few minutes after login)" | tee -a $OUT; sleep $(( I - 5 )); continue; fi
  disp=$(pmset -g log | grep -E "Display is turned" | tail -1 | grep -oE "turned (on|off)")
  printf "%s  DMI %5s/s  NACK %4s/s  PC3 %3s%%  PC6 %3s%%  PC8 %3s%%  display %s\n" \
    "$(date +%T)" "$dmi" "$nack" "$pc3" "$pc6" "$pc8" "${disp#turned }" | tee -a $OUT
  if (( dmi > T && ! bad )); then
    bad=1; SNAP=$DIR/dmiwatch-onset-$(date +%Y%m%d-%H%M%S).txt
    echo "  >>> stuck state started; snapshot: $SNAP" | tee -a $OUT
    { echo "== display / lock events"; pmset -g log | grep -E "^20.*(Display is turned|Wake  |Sleep  )" | tail -5
      echo "== package C-state break causes, 10 s"; ${=GR} 10 pmtelemetry_cpu 2>/dev/null | grep -E "cstate_counter|RESIDENCY" | grep -v "= 0$"
      echo "== top CPU"; top -l 2 -s 1 -o cpu -n 12 -stats pid,command,cpu | tail -13
      echo "== system log, last 3 min (noise filtered)"
      /usr/bin/log show --last 3m --style compact 2>/dev/null |
        grep -vE "net\.(tcp|udp)|skywalk|Sandbox|runningboardd|trustd|mdmclient|cfprefsd" | tail -1500
    } > $SNAP
  elif (( pc8 >= 20 && bad )); then   # DMI alone dips while stuck; PC8 coming back is the real sign
    bad=0; echo "  <<< back to normal" | tee -a $OUT
  fi
  sleep $(( I - 5 ))
done

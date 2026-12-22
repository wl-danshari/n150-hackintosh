#!/bin/zsh
# Display-off power with the culprits: sleeps the display, then for each 30 s window
# prints RAPL (rapl-split.sh) and the top CPU / idle-wakeup processes over the same window.
# Don't touch keyboard or mouse until it finishes (any input wakes the display).
# Usage: zsh tools/dispoff.sh [windows=3] [seconds=30]
N=${1:-3}; S=${2:-30}; HERE=${0:A:h}
OUT=${LOG:-${0:A:h}/../logs}/dispoff-$(date +%Y%m%d-%H%M).txt
mkdir -p ${OUT:h}
sudo -v || exit 1
{
echo "dispoff $(date '+%F %T')  uptime:$(uptime | sed 's/.*up//;s/,.*//')  ${N}x${S}s"
pmset -g assertions | grep -E '^ *(PreventUserIdle|PreventSystemSleep|NoDisplaySleep|pid )' | head -12
} | tee $OUT
pmset displaysleepnow; sleep 10
for i in $(seq $N); do
  top -l 2 -s $S -o cpu -n 8 -stats pid,command,cpu,idlew > $OUT.top &
  bash $HERE/rapl-split.sh $S 1 | tee -a $OUT
  wait
  # second top sample = the same window; print its process table
  awk '/^PID/{n++} n==2' $OUT.top | tee -a $OUT
done
rm -f $OUT.top
pmset -g log | grep 'Display is turned' | tail -2 | sed -E 's/ +Notification[[:space:]]+/  /' | tee -a $OUT
echo "(the display must have stayed off between the two lines above for a clean result)"
echo "saved to $OUT"

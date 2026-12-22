#!/bin/bash
# usage: rapl-split.sh [seconds=30] [runs=1]
S=${1:-30}; N=${2:-1}
VS=${VS:-$(cd "$(dirname "$0")" && pwd)/voltageshift}   # put voltageshift next to this script, or set VS=/path/to/voltageshift
rd(){ v=$(sudo "$VS" read $1 2>&1 | grep -oE '\(([01]{8} ?){8}\)' | tail -1 | tr -d '() ')
      [ -z "$v" ] && { echo "could not read MSR $1 with $VS:" >&2; sudo "$VS" read $1 >&2; exit 1; }
      echo $((2#$v)); }
sudo -v
u=$(rd 0x606) || exit 1
E=$(echo "1/2^$(( (u >> 8) & 31 ))" | bc -l)
w(){ echo "scale=3; (($2 - $1 + 4294967296) % 4294967296) * $E / $S" | bc; }
p1=$(rd 0x611); c1=$(rd 0x639); g1=$(rd 0x641)
for ((i=1; i<=N; i++)); do
  sleep $S
  p2=$(rd 0x611); c2=$(rd 0x639); g2=$(rd 0x641)
  P=$(w $p1 $p2); C=$(w $c1 $c2); G=$(w $g1 $g2)
  echo "$(date +%H:%M:%S)  package $P W  cores $C W  GT $G W  uncore/SA $(echo "$P - $C - $G" | bc) W"
  p1=$p2; c1=$c2; g1=$g2
done
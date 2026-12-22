#!/bin/bash
# loginwindow (the lock screen) can't save its Metal shaders, so they are rebuilt every minute with the display off.
# Cause (21 Dec): it starts as root but acts as the logged-in user, and Metal picks root's private cache folder.
# Usage: bash shadercache.sh check    READ-ONLY: which folder is refused (~30 s, display goes off)
#        bash shadercache.sh test     READ-ONLY: count shader builds while the display is off (~90 s)
#        bash shadercache.sh fix      let this user pass through root's cache folder (not list it) and own
#                                     one shader folder inside it: com.apple.loginwindow/com.apple.metal
#        bash shadercache.sh undo     put both back
# fix trade-off: any program running as this user could then change the lock screen's saved shaders.
ME=$(id -un); [ "$ME" = root ] && { echo "run without sudo; it asks for the password itself"; exit 1; }
acl="user:$ME allow search"
folders() { RC=${RC:-$(sudo getconf DARWIN_USER_CACHE_DIR)}; RC=${RC%/}; LW=$RC/com.apple.loginwindow; M=$LW/com.apple.metal
  case "$RC" in */C) ;; *) echo "unexpected cache folder: $RC"; exit 1;; esac; }
state() { echo "now:"; sudo ls -lde "$RC" "$LW" "$M" 2>&1; }
case "${1:-check}" in
fix) sudo -v || exit 1; folders
  sudo test -d "$LW" || { echo "$LW not found; nothing changed"; exit 1; }
  sudo test -e "$M" && ! sudo test -O "$M" && [ "$(sudo stat -f %Su "$M")" != "$ME" ] && { echo "$M exists and belongs to someone else; nothing changed"; exit 1; }
  sudo mkdir -p "$M" && sudo chown "$ME" "$M" && sudo chmod 700 "$M" || exit 1
  sudo ls -lde "$RC" | grep -q "$acl" || sudo chmod +a "$acl" "$RC" || exit 1
  state; echo "fix is on. Next: bash $0 test   Undo any time: bash $0 undo"; exit ;;
undo) sudo -v || exit 1; folders
  while sudo ls -lde "$RC" | grep -q "$acl"; do sudo chmod -a "$acl" "$RC" || exit 1; done
  [ "$(sudo stat -f %Su "$M" 2>/dev/null)" = "$ME" ] && sudo rm -rf "$M"
  state; echo "fix is off (com.apple.metal missing = as before)"; exit ;;
test) t0=$(date "+%Y-%m-%d %H:%M:%S"); echo "display off for 80 s, hands off now"; sleep 2; pmset displaysleepnow; sleep 80; caffeinate -u -t 2
  /usr/bin/log show --start "$t0" --style compact --predicate 'process == "MTLCompilerService" AND eventMessage CONTAINS "Compilation BEGIN" AND eventMessage CONTAINS "loginwindow"' 2>/dev/null |
    awk '/BEGIN/{n++; c[substr($2,1,5)]++} END{printf "loginwindow shader builds: %d (without the fix: about 55-70)\n",n; for(m in c) print "  "m"  "c[m] | "sort"}'
  pmset -g log | grep "Display is turned" | tail -2 | awk '{print "display "$NF" at "$2}'; exit ;;
check) ;;
*) echo "usage: bash $0 check|test|fix|undo"; exit 1 ;;
esac
mkdir -p "${LOG:-$(dirname "$0")/../logs}"; OUT=${LOG:-$(dirname "$0")/../logs}/shadercache-$(date +%Y%m%d-%H%M%S).txt
sudo -v || exit 1
say() { echo "$@" | tee -a "$OUT"; }
pid=$(pgrep -x loginwindow | head -1); RC=$(sudo getconf DARWIN_USER_CACHE_DIR); UC=$(getconf DARWIN_USER_CACHE_DIR)
say "loginwindow: $(ps -o ruser=,user= -p "$pid" | awk '{print "started as "$1", acts as "$2}')"
say "root cache: $RC"; say "user cache: $UC"
say "== root's cache folder, and anything of loginwindow's in it"
sudo ls -lde "$RC" 2>&1 | tee -a "$OUT"
sudo find "$RC" -maxdepth 4 \( -iname '*loginwindow*' -o -iname 'com.apple.metal*' \) -exec ls -lde {} + 2>&1 | tee -a "$OUT"
say "== refused or shader-related file access (display off, 20 s)"
echo "hands off now"; sleep 3
sudo fs_usage -w -f pathname -t 20 "$pid" > "$OUT.raw" 2>&1 & fs=$!
sleep 2; pmset displaysleepnow; wait $fs; caffeinate -u -t 2
grep -iE 'mkdir|metal|\[ *13\]' "$OUT.raw" | sed -E 's/^[0-9:.]+ +//; s/ +[0-9]+\.[0-9]+( W)? +loginwindow.*//; s/ +/ /g' | sort | uniq -c | sort -rn | head -30 | tee -a "$OUT"
[ -s "$OUT.raw" ] || say "(fs_usage recorded nothing)"
say "saved to $OUT (full list: $OUT.raw)"

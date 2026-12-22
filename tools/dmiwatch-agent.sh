#!/bin/zsh
# Start dmiwatch.sh automatically at every login (a per-user LaunchAgent), so a stuck
# state that is already there right after boot gets caught too.
# Usage: zsh ~/Developer/Hackintosh/tools/dmiwatch-agent.sh install | uninstall | status
# Output: ${S:h}/../logs/dmiwatch-<date>.txt, one file per login.
L=local.n150.dmiwatch; P=~/Library/LaunchAgents/$L.plist; S=${0:A:h}/dmiwatch.sh
case $1 in
install)
  cat > $P <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$L</string>
  <key>ProgramArguments</key><array><string>/bin/zsh</string><string>$S</string></array>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardErrorPath</key><string>/tmp/dmiwatch-agent.err</string>
</dict></plist>
PLIST
  launchctl bootout gui/$UID/$L 2>/dev/null; launchctl bootstrap gui/$UID $P && echo "installed and started: $P" ;;
uninstall)
  launchctl bootout gui/$UID/$L 2>/dev/null; rm -f $P; pkill -f "$S"; echo "removed" ;;
status)
  launchctl print gui/$UID/$L 2>/dev/null | grep -E "state =|pid =" || echo "not installed"
  ls -t ${S:h}/../logs/dmiwatch-2* 2>/dev/null | head -1 | xargs tail -3 ;;
*) echo "usage: $0 install | uninstall | status" ;;
esac

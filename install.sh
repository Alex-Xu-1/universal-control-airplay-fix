#!/bin/sh
# universal-control-airplay-fix
#
# macOS turns Universal Control off on a Mac that starts *receiving* AirPlay
# audio from another Mac (it writes Disable=1 to the ByHost
# com.apple.universalcontrol preferences). This installs a tiny launchd agent
# that watches ~/Library/Preferences/ByHost and flips the setting straight
# back on. AirPlay keeps playing.
#
# Install it on the Mac that RECEIVES AirPlay.
#
#   sh install.sh            install (or reinstall)
#   sh install.sh uninstall  remove everything

set -e

LABEL="local.uc-keepalive"
SCRIPT="$HOME/.local/bin/uc-keepalive.sh"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

unload() {
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
}

if [ "$1" = "uninstall" ]; then
  unload
  rm -f "$PLIST" "$SCRIPT"
  echo "Removed $LABEL. Universal Control is back to normal macOS behaviour."
  exit 0
fi

mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents"

# --- the watcher script -------------------------------------------------
cat > "$SCRIPT" <<'EOF'
#!/bin/sh
# Run by launchd whenever something in ~/Library/Preferences/ByHost changes.
# Writing the value back changes the folder again; that second run sees
# Disable != 1 and does nothing, so there is no loop.
if [ "$(defaults -currentHost read com.apple.universalcontrol Disable 2>/dev/null)" = "1" ]; then
  defaults -currentHost write com.apple.universalcontrol Disable -bool false
  logger -t uc-keepalive "Universal Control was disabled; re-enabled"
fi
EOF
chmod 755 "$SCRIPT"

# --- the launchd agent --------------------------------------------------
# Watch the whole ByHost folder: cfprefsd saves by atomic rename, which can
# break a watch on the single file.
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>$SCRIPT</string>
  </array>
  <key>WatchPaths</key>
  <array>
    <string>$HOME/Library/Preferences/ByHost</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>ThrottleInterval</key>
  <integer>2</integer>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null

unload
launchctl bootstrap "$DOMAIN" "$PLIST"

# --- self-check ---------------------------------------------------------
sleep 1
if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  echo "Installed and running: $LABEL"
else
  echo "!! Agent did not load. Check: launchctl print $DOMAIN/$LABEL" >&2
  exit 1
fi
STATE=$(defaults -currentHost read com.apple.universalcontrol Disable 2>/dev/null || echo "not set")
echo "Current Disable value: $STATE  (0 or 'not set' = Universal Control on)"
echo "Activity log:  /usr/bin/log show --last 1h --predicate 'process == \"logger\" AND eventMessage CONTAINS \"re-enabled\"'"

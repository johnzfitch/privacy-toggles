#!/bin/bash
set -euo pipefail

SRCDIR="$(cd "$(dirname "$0")/.." && pwd)"
DAEMON_BIN="/usr/local/libexec/privacy-togglesd"
SERVER_BIN="/usr/local/bin/privacy-server"
DAEMON_PLIST="/Library/LaunchDaemons/com.privacy.togglesd.plist"
AGENT_PLIST="$HOME/Library/LaunchAgents/com.privacy.server.plist"
PF_ANCHOR="/etc/pf.anchors/com.privacy.toggles"
PROFILE_DIR="$HOME/.config/privacy-toggles/profiles"

echo "=== Building PrivacyToggles (release) ==="
cd "$SRCDIR"
swift build -c release 2>&1

RELEASE_DIR="$SRCDIR/.build/release"

echo ""
echo "=== Installing daemon binary ==="
sudo mkdir -p /usr/local/libexec
sudo cp "$RELEASE_DIR/Daemon" "$DAEMON_BIN"
sudo chmod 755 "$DAEMON_BIN"
sudo chown root:wheel "$DAEMON_BIN"
echo "  -> $DAEMON_BIN"

echo ""
echo "=== Installing server binary ==="
sudo mkdir -p /usr/local/bin
sudo cp "$RELEASE_DIR/Server" "$SERVER_BIN"
sudo chmod 755 "$SERVER_BIN"
echo "  -> $SERVER_BIN"

echo ""
echo "=== Installing LaunchDaemon ==="
# Unload existing if present
sudo launchctl bootout system/com.privacy.togglesd 2>/dev/null || true
sudo cp "$SRCDIR/Config/com.privacy.togglesd.plist" "$DAEMON_PLIST"
sudo chown root:wheel "$DAEMON_PLIST"
sudo chmod 644 "$DAEMON_PLIST"
echo "  -> $DAEMON_PLIST"

echo ""
echo "=== Installing LaunchAgent ==="
# Unload existing if present
launchctl bootout gui/$(id -u)/com.privacy.server 2>/dev/null || true
mkdir -p "$HOME/Library/LaunchAgents"
cp "$SRCDIR/Config/com.privacy.server.plist" "$AGENT_PLIST"
echo "  -> $AGENT_PLIST"

echo ""
echo "=== Installing PF anchor ==="
sudo touch "$PF_ANCHOR"
sudo chmod 644 "$PF_ANCHOR"
sudo chown root:wheel "$PF_ANCHOR"

# Add anchor reference to /etc/pf.conf if not present
if ! grep -q "com.privacy.toggles" /etc/pf.conf 2>/dev/null; then
    echo "  Adding anchor to /etc/pf.conf..."
    sudo cp /etc/pf.conf "/etc/pf.conf.backup.$(date +%s)"
    echo 'anchor "com.privacy.toggles"' | sudo tee -a /etc/pf.conf > /dev/null
    echo 'load anchor "com.privacy.toggles" from "/etc/pf.anchors/com.privacy.toggles"' | sudo tee -a /etc/pf.conf > /dev/null
    echo "  -> /etc/pf.conf updated (backup created)"
fi

echo ""
echo "=== Installing profiles ==="
mkdir -p "$PROFILE_DIR"
cp "$SRCDIR/Config/profiles/"*.json "$PROFILE_DIR/" 2>/dev/null || true
echo "  -> $PROFILE_DIR"

echo ""
echo "=== Loading services ==="
sudo launchctl bootstrap system "$DAEMON_PLIST"
echo "  Daemon loaded"
launchctl bootstrap gui/$(id -u) "$AGENT_PLIST"
echo "  Server loaded"

echo ""
echo "========================================="
echo "  Installation complete!"
echo "  Open: http://127.0.0.1:9470"
echo ""
echo "  Daemon log: /var/log/privacy-togglesd.log"
echo "  Server log: /tmp/privacy-server.log"
echo "========================================="

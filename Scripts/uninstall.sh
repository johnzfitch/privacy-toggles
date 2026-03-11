#!/bin/bash
set -euo pipefail

echo "=== Uninstalling PrivacyToggles ==="

echo ""
echo "Stopping services..."
launchctl bootout gui/$(id -u)/com.privacy.server 2>/dev/null || true
sudo launchctl bootout system/com.privacy.togglesd 2>/dev/null || true

echo "Removing binaries..."
sudo rm -f /usr/local/libexec/privacy-togglesd
sudo rm -f /usr/local/bin/privacy-server

echo "Removing plists..."
sudo rm -f /Library/LaunchDaemons/com.privacy.togglesd.plist
rm -f "$HOME/Library/LaunchAgents/com.privacy.server.plist"

echo "Removing socket..."
sudo rm -f /var/run/privacy-toggles.sock

echo "Cleaning /etc/hosts managed entries..."
if [ -f /etc/hosts ]; then
    sudo sed -i "" '/privacy-toggles:managed/d' /etc/hosts
fi

echo "Removing PF anchor..."
sudo rm -f /etc/pf.anchors/com.privacy.toggles
# Note: /etc/pf.conf anchor references are left in place (harmless, won't load missing file)
echo "  Note: /etc/pf.conf references left intact (remove manually if desired)"

echo ""
echo "Removing logs..."
sudo rm -f /var/log/privacy-togglesd.log
rm -f /tmp/privacy-server.log

echo ""
echo "=== Uninstall complete ==="
echo "Profile configs preserved at: ~/.config/privacy-toggles/"

#!/usr/bin/env bash
set -euo pipefail

# Grants the logged-in Ubuntu/Linux desktop user access to /dev/uinput (for sending
# OS-wide keyboard shortcuts on both Wayland and X11) and 8BitDo controllers without sudo.

RULE_PATH="/etc/udev/rules.d/99-keybitdo.rules"

echo "Installing udev rules to ${RULE_PATH}..."
sudo tee "${RULE_PATH}" >/dev/null <<'EOF'
# Allow logged-in desktop user to create a virtual keyboard via /dev/uinput
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"

# Allow logged-in desktop user to read 8BitDo USB & Bluetooth controllers
SUBSYSTEM=="input", ATTRS{idVendor}=="2dc8", TAG+="uaccess"
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="2dc8", TAG+="uaccess"
EOF

echo "Ensuring uinput kernel module loads at boot..."
echo "uinput" | sudo tee /etc/modules-load.d/keybitdo-uinput.conf >/dev/null
sudo modprobe uinput || true

echo "Adding ${USER} to the input group..."
sudo usermod -aG input "${USER}"

echo "Reloading udev rules..."
sudo udevadm control --reload-rules
sudo udevadm trigger

echo ""
echo "Done! Log out and back in once (or replug your 8BitDo controller) for group/uaccess changes to take effect."

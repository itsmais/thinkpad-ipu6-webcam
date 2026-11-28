#!/bin/sh
set -eu

PURGE_SYSTEM=0
if [ "${1:-}" = "--purge-system" ]; then
  PURGE_SYSTEM=1
fi

echo "==> Stopping corrected-webcam.service..."
systemctl --user stop corrected-webcam.service >/dev/null 2>&1 || true

echo "==> Removing user files..."
rm -f "$HOME/.local/bin/corrected-webcam" \
      "$HOME/.local/bin/toggle-webcam" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/corrected-webcam.service" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d/51-ipu6-loopback-camera.conf" \
      "${XDG_DATA_HOME:-$HOME/.local/share}/applications/webcam-toggle.desktop"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/ipu6-webcam"

systemctl --user daemon-reload || true
systemctl --user try-restart wireplumber.service || true

if [ "$PURGE_SYSTEM" -eq 1 ]; then
  echo "==> Removing /etc system rules..."
  sudo rm -f /etc/modprobe.d/v4l2loopback.conf \
             /etc/modules-load.d/v4l2loopback.conf \
             /etc/udev/rules.d/71-intel-ipu6-psys-access.rules
  sudo udevadm control --reload-rules || true
fi

echo "Uninstalled."

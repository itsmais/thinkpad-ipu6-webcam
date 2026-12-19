#!/bin/sh
set -eu

"$(dirname "$0")/configure-brave.sh" --restore
PURGE_SYSTEM=0
if [ "${1:-}" = "--purge-system" ]; then
  PURGE_SYSTEM=1
fi

systemctl --user disable --now ipu6-auto.service || true
rm -f "$HOME/.local/bin/ipu6-auto" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ipu6-auto.service" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d/51-ipu6-loopback-camera.conf" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/ipu6-webcam/config"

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

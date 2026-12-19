#!/bin/sh
set -eu

REPO_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
VIDEO_NR=42
for node in /sys/devices/virtual/video4linux/video*; do
  if [ -r "$node/name" ] && [ "$(cat "$node/name")" = "Intel MIPI Camera" ]; then
    VIDEO_NR=${node##*video}
    break
  fi
done
USER_ONLY=0

usage() {
  cat <<EOF
Usage: ./install.sh [OPTIONS]

Options:
  --video-nr N    v4l2loopback /dev/videoN index to pin (existing Intel loopback or 42)
  --verify-downloads  Check pinned downloads and simulate camera package installation
  --user-only     Only install user-level scripts, systemd unit,
                  and WirePlumber config (skip sudo /etc changes)
  -h, --help      Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --video-nr)
      if [ "$#" -lt 2 ]; then
        echo "Error: --video-nr requires a numeric argument." >&2
        exit 2
      fi
      VIDEO_NR="$2"
      shift 2
      ;;
    --verify-downloads) exec "$REPO_DIR/system/bootstrap.sh" --verify-downloads ;;
    --user-only)
      USER_ONLY=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$VIDEO_NR" in
  ''|*[!0-9]*)
    echo "Error: --video-nr must be a non-negative integer (got '$VIDEO_NR')." >&2
    exit 2
    ;;
esac

if [ "$(id -u)" -eq 0 ]; then
  echo "Please run ./install.sh as your regular desktop user (not root)." >&2

  exit 1
fi

if [ "$USER_ONLY" -eq 0 ]; then
  "$REPO_DIR/system/bootstrap.sh"
  echo "==> Installing system rules (/etc/modprobe.d, /etc/modules-load.d, /etc/udev/rules.d)..."
  TMP_MODPROBE="$(mktemp)"
  trap 'rm -f "$TMP_MODPROBE"' EXIT
  sed "s/@VIDEO_NR@/$VIDEO_NR/g" "$REPO_DIR/system/modprobe-v4l2loopback.conf.in" > "$TMP_MODPROBE"

  sudo install -m 0644 "$TMP_MODPROBE" /etc/modprobe.d/v4l2loopback.conf
  sudo install -m 0644 "$REPO_DIR/system/modules-load-v4l2loopback.conf" /etc/modules-load.d/v4l2loopback.conf
  sudo install -m 0644 "$REPO_DIR/system/71-intel-ipu6-psys-access.rules" /etc/udev/rules.d/71-intel-ipu6-psys-access.rules
  sudo update-initramfs -u -k all
  sudo udevadm control --reload-rules
  sudo udevadm trigger --subsystem-match=intel-ipu6-psys || true
fi

echo "==> Installing user scripts to ~/.local/bin..."
mkdir -p "$HOME/.local/bin"
install -m 0755 "$REPO_DIR/bin/ipu6-auto" "$HOME/.local/bin/ipu6-auto"
echo "==> Writing user config (~/.config/ipu6-webcam/config)..."
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/ipu6-webcam"
cat > "${XDG_CONFIG_HOME:-$HOME/.config}/ipu6-webcam/config" <<EOF
WEBCAM_DEVICE="/dev/video${VIDEO_NR}"
WEBCAM_WIDTH="1280"
WEBCAM_HEIGHT="720"
WEBCAM_FPS="30/1"
EOF

echo "==> Installing systemd user service..."
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
# Upgrade from the manual launcher without leaving a second producer.
systemctl --user disable --now corrected-webcam.service 2>/dev/null || true
rm -f "$HOME/.local/bin/corrected-webcam" "$HOME/.local/bin/toggle-webcam" \
  "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/corrected-webcam.service" \
  "${XDG_DATA_HOME:-$HOME/.local/share}/applications/webcam-toggle.desktop"
install -m 0644 "$REPO_DIR/systemd/ipu6-auto.service" "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ipu6-auto.service"
systemctl --user daemon-reload

echo "==> Installing WirePlumber camera routing rules..."
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d"
sed "s/@VIDEO_NR@/$VIDEO_NR/g" "$REPO_DIR/wireplumber/51-ipu6-loopback-camera.conf.in" \
  > "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d/51-ipu6-loopback-camera.conf"
if [ "$USER_ONLY" -eq 0 ] || [ -x /usr/bin/brave-browser-stable ]; then
  "$REPO_DIR/configure-brave.sh"
fi
systemctl --user enable ipu6-auto.service
if [ -w "/dev/video$VIDEO_NR" ] && [ -w /dev/ipu-psys0 ] &&
   [ -e "/sys/devices/virtual/video4linux/video$VIDEO_NR" ]; then
  systemctl --user restart ipu6-auto.service
fi
echo "Automatic webcam service enabled for /dev/video${VIDEO_NR}. Reboot to apply driver, group and Brave changes."

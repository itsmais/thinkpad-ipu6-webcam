#!/bin/sh
set -eu

REPO_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
VIDEO_NR=0
USER_ONLY=0

usage() {
  cat <<EOF
Usage: ./install.sh [OPTIONS]

Options:
  --video-nr N    v4l2loopback /dev/videoN index to pin (default: 0)
  --user-only     Only install user-level scripts, systemd unit, desktop entry,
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
  echo "It will invoke sudo only when installing /etc system rules." >&2
  exit 1
fi

echo "==> Checking prerequisites..."
MISSING=0
if ! command -v gst-launch-1.0 >/dev/null 2>&1; then
  echo "  [!] gst-launch-1.0 not found (install gstreamer1.0-tools / gstreamer1.0-plugins-base / gstreamer1.0-plugins-good)"
  MISSING=1
elif command -v gst-inspect-1.0 >/dev/null 2>&1 && ! gst-inspect-1.0 icamerasrc >/dev/null 2>&1; then
  echo "  [!] GStreamer 'icamerasrc' plugin not detected yet (install gstreamer1.0-icamera + libcamhal-ipu6ep*)"
  MISSING=1
fi

if [ ! -e /dev/ipu-psys0 ]; then
  echo "  [!] /dev/ipu-psys0 not present (ensure intel_ipu6_psys DKMS module is loaded)"
  MISSING=1
fi

if ! id -nG "$USER" | tr ' ' '\n' | grep -qx "video"; then
  echo "  [!] User '$USER' is not in the 'video' group yet. Run: sudo usermod -aG video $USER (then re-login)"
fi

if [ "$MISSING" -eq 1 ]; then
  echo "  Note: Continuing config installation; see README.md for base IPU6 driver/HAL setup."
fi

if [ "$USER_ONLY" -eq 0 ]; then
  echo "==> Installing system rules (/etc/modprobe.d, /etc/modules-load.d, /etc/udev/rules.d)..."
  TMP_MODPROBE="$(mktemp)"
  trap 'rm -f "$TMP_MODPROBE"' EXIT
  sed "s/@VIDEO_NR@/$VIDEO_NR/g" "$REPO_DIR/system/modprobe-v4l2loopback.conf.in" > "$TMP_MODPROBE"

  sudo install -m 0644 "$TMP_MODPROBE" /etc/modprobe.d/v4l2loopback.conf
  sudo install -m 0644 "$REPO_DIR/system/modules-load-v4l2loopback.conf" /etc/modules-load.d/v4l2loopback.conf
  sudo install -m 0644 "$REPO_DIR/system/71-intel-ipu6-psys-access.rules" /etc/udev/rules.d/71-intel-ipu6-psys-access.rules
  sudo udevadm control --reload-rules
  sudo udevadm trigger --subsystem-match=intel-ipu6-psys || true
fi

echo "==> Installing user scripts to ~/.local/bin..."
mkdir -p "$HOME/.local/bin"
install -m 0755 "$REPO_DIR/bin/corrected-webcam" "$HOME/.local/bin/corrected-webcam"
install -m 0755 "$REPO_DIR/bin/toggle-webcam" "$HOME/.local/bin/toggle-webcam"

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
install -m 0644 "$REPO_DIR/systemd/corrected-webcam.service" \
  "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/corrected-webcam.service"
systemctl --user daemon-reload

echo "==> Installing WirePlumber camera routing rules..."
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d"
sed "s/@VIDEO_NR@/$VIDEO_NR/g" "$REPO_DIR/wireplumber/51-ipu6-loopback-camera.conf.in" \
  > "${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d/51-ipu6-loopback-camera.conf"
systemctl --user try-restart wireplumber.service || true

echo "==> Installing desktop launcher (Webcam On / Off)..."
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ESCAPED_HOME="$(printf '%s' "$HOME" | sed 's/[\/&]/\\&/g')"
sed "s/@HOME@/$ESCAPED_HOME/g" "$REPO_DIR/desktop/webcam-toggle.desktop.in" \
  > "${XDG_DATA_HOME:-$HOME/.local/share}/applications/webcam-toggle.desktop"
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "${XDG_DATA_HOME:-$HOME/.local/share}/applications" >/dev/null 2>&1 || true
fi

echo ""
echo "Done! Installed Intel IPU6 on-demand webcam workflow (/dev/video${VIDEO_NR})."
echo "  - Desktop app: search for 'Webcam On / Off'"
echo "  - CLI toggle : ~/.local/bin/toggle-webcam [on|off|toggle|status]"

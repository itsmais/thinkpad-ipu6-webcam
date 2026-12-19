#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source /etc/os-release
if [[ $ID != debian || ${VERSION_ID:-} != 13 || $(uname -m) != x86_64 ||
      $(uname -r) != 6.12.* || $(cat /sys/class/dmi/id/product_version) != "ThinkPad X1 Carbon Gen 11" ]]; then
    echo "Full setup targets the X1 Carbon Gen 11 on Debian 13 amd64, kernel 6.12. Use --user-only for an existing camera stack." >&2
    exit 1
fi

cache=${IPU6_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/ipu6-webcam}
mkdir -p "$cache"
cache=$(realpath "$cache")
valid_file() {
    [[ -f $1 ]] && echo "$2  $1" | sha256sum --check --status
}

fetch() {
    local url=$1 file=$2 hash=$3
    local bundled="../vendor/ipu6/${file##*/}"
    if valid_file "$file" "$hash"; then
        return
    fi
    if valid_file "$bundled" "$hash"; then
        cp "$bundled" "$file"
    else
        echo "Fetching ${file##*/} from upstream"
        curl --fail --location --proto '=https' --retry 3 --silent --show-error "$url" -o "$file"
    fi
    echo "$hash  $file" | sha256sum --check
}

if [[ ${1:-} != --verify-downloads ]]; then
    sudo apt-get update
    sudo apt-get install -y --no-remove ca-certificates curl dkms build-essential \
        linux-image-amd64 linux-headers-amd64 firmware-intel-graphics firmware-intel-misc \
        v4l2loopback-dkms v4l-utils gstreamer1.0-tools gstreamer1.0-plugins-base \
        gstreamer1.0-plugins-good gstreamer1.0-pipewire pipewire wireplumber \
        xdg-desktop-portal python3 bubblewrap mokutil
    dpkg --compare-versions "$(dpkg-query -W -f='${Version}' v4l2loopback-dkms)" ge 0.15.0 || {
        echo "v4l2loopback 0.15.0 or later required" >&2
        exit 1
    }
fi

rev=9766e218112f4173be9b0f06dfae27cb40c54f40
fetch "https://codeload.github.com/intel/ipu6-drivers/tar.gz/$rev" "$cache/driver.tar.gz" \
    45fc38c7ff5145ea1a94a6d64c276205dcafebc57fdd85b9de748c54596732e8
brave=https://brave-browser-apt-release.s3.brave.com
fetch "$brave/brave-browser-archive-keyring.gpg" "$cache/key" \
    c85e85aa3d1783ffaa649ee8dbbc22af7f87192d304602d37e3018226b394788

# Only these camera packages from the OEM archive. Never add Ubuntu to Debian APT.
debs=()
while read -r hash path; do
    file="$cache/${path##*/}"
    fetch "https://ppa.launchpadcontent.net/oem-solutions-group/intel-ipu6/ubuntu/$path" "$file" "$hash"
    debs+=("$file")
done <camera-packages.sha256
echo "Verified Intel source, Brave key and ${#debs[@]} camera packages."
if [[ ${1:-} == --verify-downloads ]]; then
    apt-get -s --no-remove install "${debs[@]}"
    exit
fi
sudo apt-get install -y --no-remove "${debs[@]}"
gst-inspect-1.0 icamerasrc >/dev/null

src=/usr/src/ipu6-drivers-0.0.0
if [[ ! -d $src ]]; then
    sudo mkdir "$src"
    sudo tar --no-same-owner -xzf "$cache/driver.tar.gz" --strip-components=1 -C "$src"
fi
if [[ ! -d /var/lib/dkms/ipu6-drivers/0.0.0 ]]; then
    sudo dkms add ipu6-drivers/0.0.0
fi
# The latest kernel can be newer than the running installer kernel.
kernel=$(find /lib/modules -mindepth 1 -maxdepth 1 -name '6.12.*-amd64' -printf '%f\n' | sort -V | tail -1)
test -e "/lib/modules/$kernel/build/Makefile"
if ! sudo dkms status ipu6-drivers/0.0.0 -k "$kernel" | grep -q ": installed"; then
    sudo dkms install ipu6-drivers/0.0.0 -k "$kernel"
fi
for module in intel_ipu6_psys v4l2loopback; do
    /usr/sbin/modinfo -k "$kernel" "$module" >/dev/null
done
sudo usermod -aG video "$(id -un)"

if [[ ! -x /usr/bin/brave-browser-stable ]]; then
    key=/usr/share/keyrings/brave-browser-archive-keyring.gpg
    sudo install -m 0644 "$cache/key" "$key"
    printf 'Types: deb\nURIs: %s\nSuites: stable\nComponents: main\nArchitectures: amd64\nSigned-By: %s\n' "$brave" "$key" |
        sudo tee /etc/apt/sources.list.d/brave-browser-release.sources >/dev/null
    sudo apt-get update
    sudo apt-get install -y --no-remove brave-browser
fi
if mokutil --sb-state 2>/dev/null | grep -q 'SecureBoot enabled' &&
   ! sudo mokutil --test-key /var/lib/dkms/mok.pub; then
    echo "Secure Boot needs DKMS key enrollment. Run sudo mokutil --import /var/lib/dkms/mok.pub and confirm enrollment on reboot." >&2
fi

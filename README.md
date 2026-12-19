# Automatic Intel IPU6 webcam for ThinkPad

The camera starts when an app requests video and stops when the app
releases the stream. A virtual camera stays visible between calls.
Previews and background tabs can keep the sensor active. Use the
physical shutter for privacy.

![Camera pipeline](assets/pipeline.svg)

## Tested configuration

ThinkPad X1 Carbon Gen 11 with OV2740, Debian 13 x86-64, Python 3,
v4l2loopback 0.15.0, WirePlumber and Brave. Automatic activation uses
the driver's private client usage event. Older drivers may lack it.

## Prerequisites

> [!IMPORTANT]
> This repository contains **zero proprietary Intel binaries**. Before or after installing these scripts, you need the base IPU6 PSYS kernel module, Intel Camera HAL for your CPU generation (`ipu6ep` for 12th/13th Gen Alder/Raptor Lake, `ipu6epmtl` for Meteor Lake), `gstreamer1.0-icamera`, and `v4l2loopback-dkms`.

### 1. Base packages (Debian 13 Trixie)

```bash
sudo apt update
sudo apt install -y \
  dkms linux-headers-amd64 v4l2loopback-dkms \
  gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
  pipewire wireplumber python3 v4l-utils
sudo usermod -aG video "$USER"
```

### 2. Intel IPU6 PSYS driver & Camera HAL (`icamerasrc`)

On Debian 13 (Kernel `6.12`), `intel_ipu6_isys` is in-tree, while `intel_ipu6_psys` and the userspace HAL come from Intel's upstream repositories or Canonical's OEM IPU6 packages:

* **Kernel PSYS module (`intel_ipu6_psys`):** Install via DKMS from [intel/ipu6-drivers](https://github.com/intel/ipu6-drivers) (note: if UEFI Secure Boot is enabled, enroll your `/var/lib/dkms/mok.pub` key via `mokutil --import`).
* **Userspace HAL + GStreamer plugin:** Build from [intel/ipu6-camera-bins](https://github.com/intel/ipu6-camera-bins), [intel/ipu6-camera-hal](https://github.com/intel/ipu6-camera-hal), and [intel/icamerasrc](https://github.com/intel/icamerasrc), or install the matching `libcamhal-ipu6ep`, `libia-*-ipu6ep0`, and `gstreamer1.0-icamera` packages from Canonical's [`ppa:oem-solutions-group/intel-ipu6`](https://launchpad.net/~oem-solutions-group/+archive/ubuntu/intel-ipu6).

Verify the hardware ISP pipeline can see your camera:

```bash
ls -l /dev/ipu-psys0
gst-inspect-1.0 icamerasrc
```

### 3. Browser WebRTC PipeWire setting

* **Brave / Chrome / Chromium:** Enable `chrome://flags/#enable-webrtc-pipewire-capturer` (or launch with `--enable-features=WebRtcPipeWireCamera`).
* **Firefox:** In `about:config`, verify `media.webrtc.camera.allow-pipewire` is `true`.

---

## Installation

Clone this repository and run `./install.sh` as your regular desktop user:

```bash
git clone https://github.com/itsmais/thinkpad-ipu6-webcam.git
cd thinkpad-ipu6-webcam
./install.sh
```

By default, `./install.sh` pins `v4l2loopback` to `/dev/video0`. If `/dev/video0` is already claimed on boot (or you use an external USB camera), pin a dedicated device index such as `/dev/video42`:

```bash
./install.sh --video-nr 42
```

*(Reboot once after first install if `v4l2loopback` was not already loaded with `exclusive_caps=1`.)*

---

## Usage

The installer enables the automatic service at graphical login and
removes the previous manual launcher and service on upgrade.
Allow a few seconds for the first frame.

### Brave on Debian

If raw cameras appear despite PipeWire filtering, install `bubblewrap`
and run `./configure-brave.sh` after installing the webcam. This backs up
the desktop entry and masks Intel IPU6 ISYS capture nodes inside Brave's
mount namespace. Fully quit Brave and reopen from the desktop launcher.
Other launch paths can bypass this filter. Choose Integrated Camera
(PipeWire) or Intel MIPI Camera (V4L2). Verify with
`~/.local/bin/ipu6-brave --ipu6-list-devices` from v4l-utils.
Run `./configure-brave.sh --restore` to restore the previous launcher.

### Diagnostics

```bash
systemctl --user status ipu6-auto.service
journalctl --user -u ipu6-auto.service -f
wpctl status
```

Open a camera preview and close it. Look for capture start and stop
events in the journal. No images are saved by the service.

Edit `~/.config/ipu6-webcam/config` and restart the service to change
capture settings. Reinstalling resets these settings.

### Uninstall

Run `./uninstall.sh` to restore the previous Brave launcher and remove
the user service and configuration. Add `--purge-system` to remove the
system rules installed by this project.

## License

MIT — see [LICENSE](LICENSE).

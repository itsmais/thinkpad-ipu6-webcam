# Intel IPU6 On-Demand Webcam Workflow (ThinkPad X1 Carbon Gen 11 / Debian 13)

Get **Windows-quality webcam footage** and **reliable Google Meet / WebRTC detection** on Intel IPU6 MIPI laptops (such as the **Lenovo ThinkPad X1 Carbon Gen 11** with the **OmniVision `ov2740`** sensor) — without keeping your camera LED lit and draining battery 24/7.

---

## Why This Exists

Thin-bezel Intel laptops (12th–14th Gen ThinkPad X1 Carbon, Dell XPS, HP Dragonfly) replaced standard USB UVC webcams with raw **MIPI CSI-2 sensors (`ov2740`)** wired directly into Intel's **IPU6** ISP. On Linux — and especially **Debian 13 (Trixie)** — users hit three painful problems:

1. **Green, noisy, flickering video out of the box:** Mainline Linux (`6.10+`) only includes the input capture driver (`intel_ipu6_isys`), *not* the hardware ISP (`intel_ipu6_psys`). Debian 13 falls back to `libcamera` `0.4`'s uncalibrated CPU SoftISP, resulting in heavy green color casts, grain, and pulsing auto-exposure compared to Windows.
2. **Broken Google Meet / browser detection:** Browsers cannot read Intel's `icamerasrc` GStreamer plugin directly, and raw `intel_ipu6_isys` exposes 32 non-functional `/dev/video*` capture nodes (`Intel IPU6 ISYS Capture 0..31`) that confuse apps. Bridging through `v4l2loopback` with `exclusive_caps=1` (required by Chromium/WebRTC) means `/dev/video0` does **not** advertise capture capabilities until frames are actively flowing — so WirePlumber and Google Meet fail to detect the camera unless WirePlumber re-probes after the stream starts.
3. **Privacy LED & battery drain (or `v4l2-relayd` hangs):** Running `icamerasrc -> v4l2loopback` continuously at boot leaves the physical camera LED permanently on and draws ~1–2W of idle power, while `v4l2-relayd` is unavailable in Debian main repositories and frequently deadlocks with PipeWire/WirePlumber.

### How This Workflow Solves It

```mermaid
flowchart LR
    Sensor["OV2740 MIPI Sensor"] --> ISP["Intel IPU6 Hardware ISP\n(intel_ipu6_psys + ipu6ep HAL)"]
    ISP --> GSt["icamerasrc -> YUY2\n(corrected-webcam.service)"]
    GSt --> Loop["/dev/video0\n(v4l2loopback exclusive_caps=1)"]
    Loop --> WP["WirePlumber / PipeWire\n('Integrated Camera')"]
    WP --> Meet["Google Meet / Zoom / Firefox / Brave"]
    Toggle["Desktop App / CLI\n(toggle-webcam)"] -. "Start/Stop + WirePlumber refresh" .-> GSt
```

* **Windows-parity image quality:** Routes the sensor through Intel's hardware ISP (`icamerasrc` + factory `.aiqb` tuning profile) for proper color correction, white balance, auto-exposure, and hardware denoising.
* **Clean device list:** WirePlumber rules hide both the uncalibrated `libcamera` node and all 32 dummy `Intel IPU6 ISYS Capture` nodes, exposing only a single `"Integrated Camera"`.
* **Explicit On / Off desktop & CLI toggle:** Sensor and privacy LED stay completely off by default. Clicking **Webcam On / Off** (or running `toggle-webcam on`) starts the hardware ISP feed, refreshes WirePlumber once `YUY2` frames are live, and sends a desktop notification when ready for Google Meet.

---

## Tested Hardware & OS

* **Laptop:** Lenovo ThinkPad X1 Carbon Gen 11 (`21HN`, 13th Gen Intel Raptor Lake `ipu6ep`)
* **Sensor:** OmniVision `ov2740` (`ov2740 17-0036`)
* **OS:** Debian GNU/Linux 13 (Trixie), Kernel `6.12+` (also works on Ubuntu 24.04+ / PipeWire desktops)
* **Browsers:** Brave / Chromium / Google Chrome, Firefox

---

## Prerequisites

> [!IMPORTANT]
> This repository contains **zero proprietary Intel binaries**. Before or after installing these scripts, you need the base IPU6 PSYS kernel module, Intel Camera HAL for your CPU generation (`ipu6ep` for 12th/13th Gen Alder/Raptor Lake, `ipu6epmtl` for Meteor Lake), `gstreamer1.0-icamera`, and `v4l2loopback-dkms`.

### 1. Base packages (Debian 13 Trixie)

```bash
sudo apt update
sudo apt install -y \
  dkms linux-headers-amd64 v4l2loopback-dkms \
  gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
  pipewire wireplumber libnotify-bin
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

### Desktop Launcher
Open your application launcher (GNOME / KDE / Rofi) and run **Webcam On / Off** (right-click also provides explicit **Turn Webcam On** and **Turn Webcam Off** actions):

1. Click **Webcam On / Off** before joining a call — after ~3 seconds you'll get a notification: *"Intel MIPI Camera is ready for Google Meet / WebRTC."*
2. Join your Google Meet / Zoom / Teams call (`Integrated Camera` will be selected automatically).
3. Click **Webcam On / Off** again when done to power down the sensor and turn off the camera LED.

### Command Line

```bash
~/.local/bin/toggle-webcam on      # Start ISP stream & refresh WirePlumber
~/.local/bin/toggle-webcam off     # Stop stream & power off sensor/LED
~/.local/bin/toggle-webcam toggle  # Toggle current state
~/.local/bin/toggle-webcam status  # Prints 'on' (exit 0) or 'off' (exit 1)
```

Optional resolution/FPS overrides can be edited in `~/.config/ipu6-webcam/config`.

### Uninstall

```bash
./uninstall.sh                # Remove user scripts, service, desktop entry, WirePlumber rule
./uninstall.sh --purge-system # Also remove /etc modprobe, modules-load, and udev rules
```

---

## Hardware ISP (`icamerasrc`) vs. Open-Source `libcamera` SoftISP

| Aspect | This Repo (`icamerasrc` Hardware ISP) | Mainline `libcamera` SoftISP |
| :--- | :--- | :--- |
| **Image quality (`ov2740`)** | Matches Windows (factory `.aiqb` color, AE, hardware denoise) | Poor on Debian 13 (`libcamera` 0.4); newer `0.5+`/`0.7+` requires custom `ov2740.yaml` tuning |
| **CPU usage during calls** | Very low (offloaded to IPU6 PSYS) | Higher (CPU demosaicing & color processing) |
| **Kernel upgrades & Secure Boot** | Requires `ipu6-drivers` DKMS + MOK signing if Secure Boot is on | Pure in-tree (`6.10+`), no out-of-tree DKMS needed |

---

## License

MIT — see [LICENSE](LICENSE).

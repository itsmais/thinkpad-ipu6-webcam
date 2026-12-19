# Automatic ThinkPad IPU6 webcam for Debian 13

The virtual camera stays available between calls. The Intel sensor starts
when an app streams video and stops when the reader releases it. Browser
previews and background tabs can keep it active. Use the physical shutter
for privacy.

## Reinstall on the same laptop

This installer targets a **ThinkPad X1 Carbon Gen 11 with OV2740 and
IPU6EP**, running Debian 13 (Trixie) amd64 with the stock 6.12 kernel.
Use a normal graphical desktop session with systemd, internet access,
Git, sudo and Debian's standard `main` and `non-free-firmware` components.
The tested machine has Secure Boot disabled.

```bash
git clone https://github.com/itsmais/thinkpad-ipu6-webcam.git
cd thinkpad-ipu6-webcam
./install.sh
```

Run as your regular user. Enter your sudo password when prompted.
**Reboot once after installation**, then start Brave from the desktop
application menu. Allow camera access on each site you trust. Choose
**Integrated Camera** (PipeWire) or **Intel MIPI Camera** (direct V4L2).
There is no separate Brave command or daily webcam switch.

With Secure Boot enabled, follow the installer's DKMS key instructions
and confirm enrollment on the firmware screen during reboot. The script
does not disable Secure Boot or automate firmware confirmation.

## What the installer changes

- Installs Debian firmware, the stock kernel and headers, DKMS,
  v4l2loopback (0.15.0 or newer), GStreamer, PipeWire, WirePlumber,
  Bubblewrap and supporting tools.
- Builds the [Intel PSYS driver](https://github.com/intel/ipu6-drivers/tree/9766e218112f4173be9b0f06dfae27cb40c54f40)
  with DKMS. Installs the 24 checksum-pinned camera packages listed in
  [the manifest](system/camera-packages.sha256) from the
  [OEM Solutions Group Noble archive](https://launchpad.net/~oem-solutions-group/+archive/ubuntu/intel-ipu6).
  These include proprietary Intel libraries packaged for Ubuntu 24.04.
  They were tested on this Debian machine. The Ubuntu repository is
  never added to APT. Camera library updates require a new manifest.
- Adds your user to the video group, installs udev and module rules,
  and configures one exclusive loopback. Fresh installs use
  `/dev/video42` to avoid raw IPU6 devices. An existing Intel MIPI
  loopback keeps its number. Override with `./install.sh --video-nr 43`.
- Installs the automatic user service at graphical login and WirePlumber
  rules to hide raw IPU6 and libcamera devices. Reinstalling resets
  capture settings to 1280×720 at 30 fps.
- Installs native Brave from its signed APT repository if missing.
  Backs up the desktop launcher and enables PipeWire capture. The launcher
  masks raw IPU6 video nodes inside Brave using Bubblewrap. Starting Brave
  another way first can bypass the filter. Snap and Flatpak are outside
  this setup.

![Camera pipeline](assets/pipeline.svg)

## Bundled Intel backup

A normal Git clone includes [all 24 camera packages and the matching
Intel driver source](vendor/ipu6/). No separate backup command or Git LFS
is needed. The installer verifies SHA-256 checksums, using the local cache
first, then the clone, then upstream if a file is missing or damaged.
An unverified download stops installation.

Debian packages, Brave and its signing key still need internet on a fresh
system. To keep a second copy, save the whole clone on a separate disk.
Run `./install.sh --verify-downloads` to check the files and simulate APT
installation without sudo. Set `IPU6_CACHE` to override the cache directory
(default `~/.cache/ipu6-webcam` unless XDG_CACHE_HOME is set).

## Verification and maintenance

```bash
systemctl --user status ipu6-auto.service
wpctl status
~/.local/bin/ipu6-brave --ipu6-list-devices
journalctl --user -u ipu6-auto.service -f
```

Expect one camera source on this laptop. Open and close a site preview
and look for capture start and stop events. Allow a few seconds for the
first frame. The service does not save images. If capture fails, check
`/dev/ipu-psys0`, `gst-inspect-1.0 icamerasrc` and `sudo dkms status`.

Use `./install.sh --user-only` to refresh user files on a configured
system. This also configures native Brave when installed.
`./configure-brave.sh --restore` restores the previous desktop entry.
`./uninstall.sh` restores the launcher and removes the user service and
configuration. Add `--purge-system` to remove this project's module and
udev rules. Packages, DKMS driver, group membership, Brave repository
and download cache remain installed.

## License

See [LICENSE](LICENSE). Third-party software retains its own licenses.

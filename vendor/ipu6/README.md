# Intel IPU6EP recovery files

These are unmodified third-party files. Their licenses apply independently
of the project license. See [licenses](licenses/) and the notices inside
each archive.

- [Intel driver source](https://github.com/intel/ipu6-drivers/tree/9766e218112f4173be9b0f06dfae27cb40c54f40)
  is the original GitHub source tarball, including its GPLv2 license.
- The [package manifest](../../system/camera-packages.sha256) lists SHA-256
  hashes and paths relative to the [OEM archive](https://ppa.launchpadcontent.net/oem-solutions-group/intel-ipu6/ubuntu/).
  The packages are for Ubuntu Noble amd64 and all architectures.
- The libia, libgcss and libbroxton packages use the
  [Intel binary redistribution terms and disclaimer](licenses/libia-aiq-ipu6ep0.copyright).
- The [camera HAL](licenses/libcamhal-common.copyright) and
  [GStreamer packages](licenses/gstreamer1.0-icamera.copyright) use
  [Apache 2.0](licenses/Apache-2.0).

Keep the manifest, driver checksum and archives synchronized when updating.

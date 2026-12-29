# Ubuntu 24.04 LTS armhf Server rootfs for Hi3798MV100

Minimal Ubuntu 24.04 (noble) armhf Server rootfs paired with the mainline
kernel 6.12.122 uImage (flash p6) and bootargs with `root=/dev/mmcblk0p9`
(flash p2). This rootfs goes to p9. Back up p2/p6/p9 before flashing.
The simg is an Android sparse container: write it with the in-box
`simg_write.py`, do not write it raw with HiTool unless sparse support is
confirmed. The ext4.gz expands to exactly 3,221,225,472 bytes (3GiB).

## Contents

- systemd + udev + systemd-networkd (eth0 DHCPv4 + DHCPv6/RA) + systemd-resolved
- openssh-server (root password login for bring-up, forced change on first login)
- sudo, curl, ca-certificates, iproute2, iputils-ping, kmod, locales, tzdata
  (Asia/Shanghai), nano, vim-tiny, iw, wpasupplicant, wireless-regdb
- Kernel modules `/lib/modules/6.12.122` and RTL8188FTV firmware
  `/lib/firmware/rtlwifi/rtl8188fufw.bin` taken from the mainline OpenWrt
  build (same build as the uImage). No Ubuntu linux-image package, no desktop.
- Serial console getty on ttyAMA0 (115200) and HDMI console getty on tty1
  (simple-framebuffer, fixed 1920x1080, no EDID/mode switching, no KMS).
  Kernel log on HDMI additionally needs `console=tty0` in bootargs
  (can coexist with `console=ttyAMA0`).
- hostname `hi-op-ubuntu`, apt sources noble ports (main+universe,
  updates, security).

## Build locally

Needs root, debootstrap, qemu-user-static. Root password is injected at
build time and never committed:

```sh
export ROOT_PASSWORD='choose-a-password'   # or ROOT_PASSWORD_HASH='...'
export MODULES_DIR=/path/to/dir-with-lib-modules-and-lib-firmware
sudo -E bash build-ubuntu-rootfs.sh
```

Outputs in `out/`: `.simg`, `.ext4.gz`, `sha256sums-*.txt`.

## Build on GitHub Actions

Workflow `.github/workflows/build-ubuntu-24.04-server.yml`:
manual dispatch or push a tag `ubuntu-v*`. It fetches the mainline
modules/firmware from the published mainline rootfs simg, builds, verifies
(3GiB expanded size, e2fsck, os-release), and publishes a release with
simg + ext4.gz + sha256sums (downloadable without login).

Before dispatching, set a repository secret so the image has a known
root password: `ROOT_PASSWORD` (plaintext) or `ROOT_PASSWORD_HASH`
(pre-hashed). The workflow fails fast if neither is set. First login
forces a password change (`chage -d 0 root`).

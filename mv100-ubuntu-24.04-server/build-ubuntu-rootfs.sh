#!/bin/bash
# Ubuntu 24.04 LTS (noble) armhf Server rootfs for Hi3798MV100 mainline kernel 6.12.122.
# Root partition: /dev/mmcblk0p9, image size fixed 3GiB (786432 x 4096).
#
# Required env (one of):
#   ROOT_PASSWORD       plaintext root password, injected at build time, never committed
#   ROOT_PASSWORD_HASH  pre-hashed root password (chpasswd -e format)
# Optional env:
#   MIRROR              ubuntu-ports mirror (default http://ports.ubuntu.com/ubuntu-ports)
#   MODULES_DIR         dir containing lib/modules/6.12.122 and lib/firmware (from mainline build)
#   WORK_DIR            build workspace (default ./work)
#   OUT_DIR             output dir (default ./out)
# Must run as root (debootstrap/chroot/mke2fs -d ownership). On GitHub Actions use sudo.
set -euo pipefail

SUITE=noble
ARCH=armhf
MIRROR="${MIRROR:-http://ports.ubuntu.com/ubuntu-ports}"
WORK_DIR="${WORK_DIR:-./work}"
OUT_DIR="${OUT_DIR:-./out}"
ROOTFS="$WORK_DIR/rootfs"
IMG_NAME="ubuntu-24.04-armhf-mv100-3gb"
BLOCKS=786432   # 786432 * 4096 = 3221225472 (3GiB)
PACKAGES="systemd systemd-sysv udev systemd-resolved dbus \
openssh-server sudo ca-certificates curl iproute2 iputils-ping kmod \
locales tzdata nano vim-tiny less procps psmisc net-tools ethtool \
wireless-regdb wpasupplicant iw"

if [ -z "${ROOT_PASSWORD:-}" ] && [ -z "${ROOT_PASSWORD_HASH:-}" ]; then
  echo "ERROR: set ROOT_PASSWORD or ROOT_PASSWORD_HASH (build-time injection, do not commit)" >&2
  exit 1
fi
[ "$(id -u)" = 0 ] || { echo "ERROR: must run as root" >&2; exit 1; }
command -v debootstrap >/dev/null || { echo "ERROR: debootstrap missing" >&2; exit 1; }
command -v qemu-arm-static >/dev/null || { echo "ERROR: qemu-user-static missing" >&2; exit 1; }

mkdir -p "$WORK_DIR" "$OUT_DIR"
rm -rf "$ROOTFS"

echo "== debootstrap first stage ($SUITE $ARCH from $MIRROR)"
debootstrap --arch="$ARCH" --variant=minbase --components=main,universe --include=ubuntu-keyring,gpgv,ca-certificates \
  --foreign "$SUITE" "$ROOTFS" "$MIRROR"

cp "$(command -v qemu-arm-static)" "$ROOTFS/usr/bin/"
# binfmt_misc so arm binaries exec inside chroot (F flag: interpreter fd kept for chroot)
if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
  mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc 2>/dev/null || true
  printf ':qemu-arm:M::\\x7fELF\\x01\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00\\x28\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:%s:F' \
    "$(command -v qemu-arm-static)" > /proc/sys/fs/binfmt_misc/register || true
fi
echo "== debootstrap second stage (qemu-arm)"
chroot "$ROOTFS" /bin/sh /debootstrap/debootstrap --second-stage

# Prevent services starting inside chroot during package install
printf '#!/bin/sh\nexit 101\n' > "$ROOTFS/usr/sbin/policy-rc.d"
chmod +x "$ROOTFS/usr/sbin/policy-rc.d"
cp /etc/resolv.conf "$ROOTFS/etc/resolv.conf" 2>/dev/null || echo "nameserver 8.8.8.8" > "$ROOTFS/etc/resolv.conf"
# Inherit host apt proxy config if present (sandbox VMs); no-op on plain runners
for f in /etc/apt/apt.conf.d/*proxy*; do
  if [ -e "$f" ]; then
    cp "$f" "$ROOTFS/etc/apt/apt.conf.d/" 2>/dev/null && chmod 644 "$ROOTFS/etc/apt/apt.conf.d/$(basename "$f")" || true
    # chroot DNS may not resolve the proxy hostname; pin its IPv4 from host /etc/hosts
    PROXY_IP=$(awk '/hatch-egress-proxy/ && $1 ~ /^[0-9.]+$/ {print $1; exit}' /etc/hosts)
    [ -n "$PROXY_IP" ] && sed -i "s/hatch-egress-proxy/$PROXY_IP/" "$ROOTFS/etc/apt/apt.conf.d/$(basename "$f")" || true
  fi
done

cat > "$ROOTFS/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main universe
deb $MIRROR $SUITE-updates main universe
deb $MIRROR $SUITE-security main universe
EOF

run_chroot() {
  chroot "$ROOTFS" /usr/bin/env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY \
    /bin/sh -c "$1"
}

# Bind-mount dev/proc/sys for chroot package maintainer scripts (best effort;
# sandbox VMs may deny mounts - fallbacks below cover apt)
mount --bind /dev "$ROOTFS/dev" 2>/dev/null || true
mount --bind /dev/pts "$ROOTFS/dev/pts" 2>/dev/null || true
mount -t proc proc "$ROOTFS/proc" 2>/dev/null || true
mount -t sysfs sysfs "$ROOTFS/sys" 2>/dev/null || true
# If /dev/null is a regular file (mknod denied), make it writable for apt-key;
# run apt unsandboxed during build (removed in cleanup)
[ -c "$ROOTFS/dev/null" ] || { touch "$ROOTFS/dev/null" "$ROOTFS/dev/zero" "$ROOTFS/dev/full" 2>/dev/null; chmod 666 "$ROOTFS/dev/null" "$ROOTFS/dev/zero" "$ROOTFS/dev/full" 2>/dev/null; }
printf 'Acquire::Sandbox::User "root";\n' > "$ROOTFS/etc/apt/apt.conf.d/99build-sandbox"
chmod 644 "$ROOTFS/etc/apt/apt.conf.d/99build-sandbox"
cleanup_mounts() {
  umount "$ROOTFS/sys" 2>/dev/null || true
  umount "$ROOTFS/proc" 2>/dev/null || true
  umount "$ROOTFS/dev/pts" 2>/dev/null || true
  umount "$ROOTFS/dev" 2>/dev/null || true
}
trap cleanup_mounts EXIT

echo "== apt install server packages"
run_chroot "export DEBIAN_FRONTEND=noninteractive; apt-get update && apt-get install -y --no-install-recommends $PACKAGES"

echo "== configuration"
echo "hi-op-ubuntu" > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/hosts" <<'EOF'
127.0.0.1 localhost
127.0.1.1 hi-op-ubuntu
::1 localhost ip6-localhost ip6-loopback
EOF
cat > "$ROOTFS/etc/fstab" <<'EOF'
/dev/mmcblk0p9 / ext4 defaults,noatime 0 1
EOF
mkdir -p "$ROOTFS/etc/systemd/network"
cat > "$ROOTFS/etc/systemd/network/10-eth0.network" <<'EOF'
[Match]
Name=eth0

[Network]
DHCP=yes
IPv6AcceptRA=yes

[DHCPv4]
UseDNS=yes

[DHCPv6]
UseDNS=yes
EOF
# SSH: root password login allowed for bring-up; change password on first login (forced)
mkdir -p "$ROOTFS/etc/ssh/sshd_config.d"
cat > "$ROOTFS/etc/ssh/sshd_config.d/10-mv100.conf" <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF
# Locale / timezone
run_chroot "echo 'en_US.UTF-8 UTF-8' > /etc/locale.gen && locale-gen en_US.UTF-8 && update-locale LANG=en_US.UTF-8"
ln -sf /usr/share/zoneinfo/Asia/Shanghai "$ROOTFS/etc/localtime"
echo "Asia/Shanghai" > "$ROOTFS/etc/timezone"
# machine-id
head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$ROOTFS/etc/machine-id"
echo >> "$ROOTFS/etc/machine-id"
cp "$ROOTFS/etc/machine-id" "$ROOTFS/var/lib/dbus/machine-id" 2>/dev/null || true

# Enable services via symlinks (systemctl in chroot under qemu is unreliable)
mkdir -p "$ROOTFS/etc/systemd/system/multi-user.target.wants" \
         "$ROOTFS/etc/systemd/system/getty.target.wants" \
         "$ROOTFS/etc/systemd/system/sockets.target.wants" \
         "$ROOTFS/etc/systemd/system/sysinit.target.wants"
ln -sf /lib/systemd/system/systemd-networkd.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/"
ln -sf /lib/systemd/system/systemd-resolved.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/"
ln -sf /lib/systemd/system/ssh.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/"
cat > "$ROOTFS/etc/systemd/system/ssh-host-keygen.service" <<'EOF'
[Unit]
Description=Generate SSH host keys if missing
Before=ssh.service
ConditionPathExists=!/etc/ssh/ssh_host_ed25519_key

[Service]
Type=oneshot
ExecStart=/usr/bin/ssh-keygen -A
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/ssh-host-keygen.service "$ROOTFS/etc/systemd/system/multi-user.target.wants/"
ln -sf /lib/systemd/system/systemd-udevd.service "$ROOTFS/etc/systemd/system/sysinit.target.wants/" 2>/dev/null || true
# Serial console (ttyAMA0 115200) + HDMI console (tty1, simple-framebuffer)
ln -sf /lib/systemd/system/serial-getty@.service "$ROOTFS/etc/systemd/system/getty.target.wants/serial-getty@ttyAMA0.service"
ln -sf /lib/systemd/system/getty@.service "$ROOTFS/etc/systemd/system/getty.target.wants/getty@tty1.service"
mkdir -p "$ROOTFS/etc/systemd/system/serial-getty@ttyAMA0.service.d"
cat > "$ROOTFS/etc/systemd/system/serial-getty@ttyAMA0.service.d/override.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty -L 115200 ttyAMA0 vt220
EOF
# resolved stub resolv.conf
ln -sf /run/systemd/resolve/stub-resolv.conf "$ROOTFS/etc/resolv.conf"

# Root password (injected, forced change on first login)
if [ -n "${ROOT_PASSWORD_HASH:-}" ]; then
  run_chroot "echo 'root:$ROOT_PASSWORD_HASH' | chpasswd -e"
else
  printf '%s' "$ROOT_PASSWORD" > "$ROOTFS/tmp/.rootpw"
  chmod 600 "$ROOTFS/tmp/.rootpw"
  run_chroot 'printf "root:%s\n" "$(cat /tmp/.rootpw)" | chpasswd; rm -f /tmp/.rootpw'
  rm -f "$WORK_DIR/.rootpw"
fi
run_chroot "chage -d 0 root"

# Kernel modules + wifi firmware from mainline build (optional but expected)
if [ -n "${MODULES_DIR:-}" ] && [ -d "$MODULES_DIR/lib/modules" ]; then
  echo "== installing kernel modules from $MODULES_DIR"
  mkdir -p "$ROOTFS/lib/modules" "$ROOTFS/lib/firmware"
  cp -a "$MODULES_DIR/lib/modules/." "$ROOTFS/lib/modules/"
  [ -d "$MODULES_DIR/lib/firmware" ] && cp -a "$MODULES_DIR/lib/firmware/." "$ROOTFS/lib/firmware/"
  for kver in "$ROOTFS"/lib/modules/*/; do
    depmod -b "$ROOTFS" "$(basename "$kver")" || true
  done
else
  echo "WARN: MODULES_DIR not set/found - rootfs will have no /lib/modules (wifi/nft modules missing)"
fi

cleanup_mounts
trap - EXIT
echo "== cleanup"
rm -f "$ROOTFS/usr/bin/qemu-arm-static" "$ROOTFS/usr/sbin/policy-rc.d" \
      "$ROOTFS"/etc/apt/apt.conf.d/*proxy* "$ROOTFS/etc/apt/apt.conf.d/99build-sandbox"
run_chroot "apt-get clean" 2>/dev/null || true
rm -rf "$ROOTFS/var/cache/apt/archives/"*.deb "$ROOTFS/var/lib/apt/lists/"* \
       "$ROOTFS/tmp/"* "$ROOTFS/var/log/"*.log 2>/dev/null || true
# SSH host keys: remove so each device generates its own on first boot
rm -f "$ROOTFS"/etc/ssh/ssh_host_*

du -sh "$ROOTFS" || true

echo "== packing ext4 3GiB"
IMG="$OUT_DIR/$IMG_NAME.ext4"
rm -f "$IMG"
mke2fs -q -t ext4 -b 4096 -d "$ROOTFS" -L ubuntu-rootfs "$IMG" "$BLOCKS"
ls -l "$IMG"
python3 "$(dirname "$0")/make_simg.py" "$IMG" "$OUT_DIR/$IMG_NAME.simg"
python3 "$(dirname "$0")/make_simg.py" --verify "$OUT_DIR/$IMG_NAME.simg"
gzip -n -c "$IMG" > "$OUT_DIR/$IMG_NAME.ext4.gz"
rm -f "$IMG"
(cd "$OUT_DIR" && sha256sum "$IMG_NAME.simg" "$IMG_NAME.ext4.gz" > "sha256sums-$IMG_NAME.txt" && cat "sha256sums-$IMG_NAME.txt")
echo "BUILD_OK $OUT_DIR"

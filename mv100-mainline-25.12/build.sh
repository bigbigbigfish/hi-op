#!/bin/bash
# Build OpenWrt 25.12.7 + mainline kernel 6.12 for Hi3798MV100.
set -e
cd "$(dirname "$0")"
[ -d openwrt ] || git clone --depth 1 --branch v25.12.7 https://github.com/openwrt/openwrt.git openwrt
cp -r target/linux/hisilicon openwrt/target/linux/
cp -r package/kernel/rtl8188fu openwrt/package/kernel/
cp -r files openwrt/files
cd openwrt
./scripts/feeds update -a
./scripts/feeds install luci
cat > .config <<'CFG'
CONFIG_TARGET_hisilicon=y
CONFIG_TARGET_hisilicon_DEVICE_hi3798mv100-bigfish=y
CONFIG_TARGET_ROOTFS_EXT4FS=y
CONFIG_TARGET_EXT4_BLOCKSIZE_4K=y
CONFIG_TARGET_ROOTFS_PARTSIZE=6144
CONFIG_PACKAGE_kmod-rtl8188fu=y
CONFIG_PACKAGE_rtl8188fu-firmware=y
CONFIG_PACKAGE_wpad-basic-mbedtls=y
CONFIG_PACKAGE_iw=y
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_usbutils=y
CONFIG_PACKAGE_kmod-usb2=y
CONFIG_PACKAGE_kmod-usb-ehci=y
CONFIG_PACKAGE_kmod-usb-ohci=y
CONFIG_PACKAGE_kmod-usb-storage=y
CONFIG_PACKAGE_dropbear=y
CFG
make defconfig
make download -j"$(nproc)" || make download -j1 V=s
make -j"$(nproc)" || make -j1 V=s
# Produce 6GB ext4 rootfs as Android sparse image (simg): flashing writes
# only non-zero blocks instead of unpacking/flashing a full 6GB raw image.
# Convert the ext4 image OpenWrt already built, streamed from its .gz, so
# no 6GB raw file is written and root ownership/permissions are preserved.
# (Do not glob *-rootfs.tar.gz here: the build emits two of them,
# *-rootfs.tar.gz and *-targz-rootfs.tar.gz, and tar would treat the
# second match as a member name -- "Not found in archive".)
OUT=bin/targets/hisilicon/generic
ls -lh "$OUT"
set -- "$OUT"/*-ext4-rootfs.img.gz
if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
  echo "expected exactly one *-ext4-rootfs.img.gz in $OUT, got: $*" >&2
  exit 1
fi
python3 ../make_simg.py "$1" "$OUT/hi3798mv100-mainline-rootfs.simg"
python3 ../make_simg.py --verify "$OUT/hi3798mv100-mainline-rootfs.simg"
# Guard: expanded size must be exactly the 6144MiB rootfs partition.
# (A pad-to dd bug once inflated this to 24GiB while structure checks
# still passed; fail the build instead of shipping a bad rootfs.)
python3 - "$OUT/hi3798mv100-mainline-rootfs.simg" <<'PY'
import struct, sys
with open(sys.argv[1], "rb") as f:
    hdr = f.read(28)
magic, _maj, _min, _fh, _ch, blk_sz, total_blks, _chunks, _crc = \
    struct.unpack("<IHHHHIIII", hdr)
expanded = blk_sz * total_blks
print(f"simg expanded size: {expanded} bytes")
if expanded != 6144 * 1024 * 1024:
    raise SystemExit(f"simg expanded size {expanded} != 6442450944 (6144MiB)")
PY
# sha256sums is generated before the simg exists; append its hash.
(cd "$OUT" && sha256sum hi3798mv100-mainline-rootfs.simg >> sha256sums)
# Bootargs env images (p2) ship with the set: the cloud artifact used to
# lack them, so the kernel/rootfs could not be flashed as one set.
# bootargs-mainline.bin: serial console only.
# bootargs-mainline-tty0.bin: also console=tty0 (HDMI kernel log).
cp -v ../bootargs/bootargs-mainline.bin ../bootargs/bootargs-mainline-tty0.bin "$OUT"/
(cd "$OUT" && sha256sum bootargs-mainline.bin bootargs-mainline-tty0.bin >> sha256sums)
ls -lh "$OUT"

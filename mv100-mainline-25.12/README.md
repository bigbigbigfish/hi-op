# Hi3798MV100 mainline OpenWrt 25.12

OpenWrt 25.12.7 + mainline kernel 6.12 for HiSilicon Hi3798MV100,
based on the embedded-re mainline 6.6 port
(github.com/embedded-re/slovak-telekom-magio-go-tv-box-hi3798mv100),
patch rebased to 6.12.

Features: RTL8188FTV AP (HT40, SSID HiOP-8188FTV, change the default
password), LAN DHCP 192.168.1.100-249, wan6 DHCPv6 PD to LAN, LuCI,
ShellCrash (`crash`), 6GB ext4 rootfs, WAN SSH (change root password).

Build: `./build.sh` (clones OpenWrt v25.12.7, copies target/package/files).

WARNING: unlike the 4.4 vendor-kernel build (rootfs-only, mtd8), this
build replaces the kernel partition (p6, uImage at loadaddr 0x02000000,
appended DTB) plus rootfs (p9). Back up eMMC first; flashing risk is
higher and board verification is pending.

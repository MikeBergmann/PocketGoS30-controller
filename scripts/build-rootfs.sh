#!/bin/bash
# Build the SD card image: U-Boot at 8 KiB + one ext4 partition (Alpine minirootfs + our overlay + /boot).
# Run after build-s30.sh, inside WSL:
#   wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build-rootfs.sh
# Result: ~/pocketgo/s30-build/s30pad.img (copied to out/s30pad.img in the repo, git-ignored).
# Write it to a SPARE SD card only. Failure summary: ~/pocketgo/build-rootfs.fail.txt
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
ROOT="$HOME/pocketgo"
WORK="$ROOT/s30-build"
FAIL="$ROOT/build-rootfs.fail.txt"
MIRROR=https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/armv7
IMG_MB=${IMG_MB:-256}
TREE="$WORK/padroot"

fail() { echo "FAILED: $1" | tee "$FAIL"; exit 1; }
rm -f "$FAIL"
for f in boot/zImage boot/sun8i-a33-pocketgo-s30.dtb boot/boot.scr u-boot-sunxi-with-spl.bin; do
  [ -f "$WORK/$f" ] || fail "missing $WORK/$f, run scripts/build-s30.sh first"
done

ver="$(curl -fsSL "$MIRROR/latest-releases.yaml" | awk '/flavor: alpine-minirootfs/{f=1} f&&/file:/{print $2; exit}')"
[ -n "$ver" ] || fail "could not find Alpine minirootfs name"
[ -f "$WORK/$ver" ] || curl -fSL -o "$WORK/$ver" "$MIRROR/$ver" || fail "download $ver"

# Build as fake root so the files in the image are owned by root
cat > "$WORK/mkroot.sh" <<'EOF'
set -e
rm -rf "$TREE"; mkdir -p "$TREE"
tar -xzf "$WORK/$VER" -C "$TREE"
cp -a "$REPO/rootfs/." "$TREE/"
chmod 755 "$TREE/etc/rc.pad" "$TREE/usr/libexec/hid-gadget"
install -D -m 755 "$WORK/hidbridge" "$TREE/usr/bin/hidbridge"
mkdir -p "$TREE/boot" "$TREE/tmp" "$TREE/dev" "$TREE/proc" "$TREE/sys"
cp "$WORK/boot/zImage" "$WORK/boot/sun8i-a33-pocketgo-s30.dtb" "$WORK/boot/boot.scr" "$TREE/boot/"
rm -f "$WORK/rootfs-pad.ext4"
mkfs.ext4 -q -L s30pad -m 0 -E lazy_itable_init=0,lazy_journal_init=0 -d "$TREE" "$WORK/rootfs-pad.ext4" "$((IMG_MB - 1))M"
EOF
arm-linux-gnueabihf-gcc -O2 -Wall -static -o "$WORK/hidbridge" "$REPO/src/hidbridge.c" || fail "compile hidbridge"
TREE="$TREE" WORK="$WORK" VER="$ver" REPO="$REPO" IMG_MB="$IMG_MB" fakeroot bash "$WORK/mkroot.sh" || fail "rootfs"

IMG="$WORK/s30pad.img"
rm -f "$IMG"
truncate -s "${IMG_MB}M" "$IMG"
printf 'label: dos\nstart=1MiB, type=83, bootable\n' | sfdisk -q "$IMG" || fail "partition"
dd if="$WORK/u-boot-sunxi-with-spl.bin" of="$IMG" bs=1k seek=8 conv=notrunc status=none || fail "dd u-boot"
dd if="$WORK/rootfs-pad.ext4" of="$IMG" bs=1M seek=1 conv=notrunc status=none || fail "dd rootfs"
mkdir -p "$REPO/out" && cp "$IMG" "$REPO/out/s30pad.img" || fail "copy to $REPO/out/s30pad.img (file in use by another program?)"
ls -l "$IMG"
sha256sum "$IMG"

#!/bin/bash
# Build the mainline kernel + U-Boot for the PocketGo S30 from release tarballs (config/upstream.env) plus the
# board files in board/. No other repository is needed.
# Run inside WSL:  wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build-s30.sh
# Work dir: ~/pocketgo/s30-build. Result: $WORK/boot/{zImage,*.dtb,boot.scr}, $WORK/u-boot-sunxi-with-spl.bin,
# and MANIFEST.txt (also copied to the repo's out/ dir). On failure read ~/pocketgo/build-s30.fail.txt.
# Re-running is safe: the sources are unpacked fresh and rebuilt each time.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
ROOT="$HOME/pocketgo"
export WORK="$ROOT/s30-build"
DL="$ROOT/downloads"
LOG="$ROOT/build-s30.log"
FAIL="$ROOT/build-s30.fail.txt"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-

fail() {
  { echo "FAILED: $1"; echo "--- last 25 lines of $LOG:"; tail -n 25 "$LOG" 2>/dev/null; } | tee "$FAIL"
  exit 1
}

mkdir -p "$ROOT" "$WORK" "$DL"
rm -f "$FAIL"
: > "$LOG"
# shellcheck disable=SC1091
. "$REPO/config/upstream.env"

fetch() { # url sha256 -> prints path of the verified tarball
  local f="$DL/$(basename "$1")"
  [ -f "$f" ] && echo "$2  $f" | sha256sum -c --status || {
    curl -fSL -o "$f" "$1" >> "$LOG" 2>&1 || fail "download $1"
    echo "$2  $f" | sha256sum -c --status || fail "sha256 mismatch for $f"
  }
  echo "$f"
}

unpack() { # tarball dir
  rm -rf "$2"; mkdir -p "$2"
  tar -xf "$1" -C "$2" --strip-components=1 || fail "unpack $1"
}

echo "== kernel (log: $LOG)"
SRC="$WORK/linux"
unpack "$(fetch "$LINUX_URL" "$LINUX_SHA256")" "$SRC"
B="$REPO/board/linux"
cp "$B/arch/arm/boot/dts/allwinner/sun8i-a33-pocketgo-s30.dts" "$SRC/arch/arm/boot/dts/allwinner/"
# Each driver directory has its sources plus Kconfig.s30 (inserted before the Kconfig's closing endif/endmenu)
# and Makefile.s30 (appended to the Makefile).
for frag in $(cd "$B" && find drivers -name Kconfig.s30); do
  dir="$(dirname "$frag")"
  cp "$B/$dir/"*.c "$SRC/$dir/"
  python3 - "$SRC/$dir/Kconfig" "$B/$frag" <<'EOF' || fail "Kconfig $dir"
import re, sys
kconfig, frag = sys.argv[1:]
s = open(kconfig).read()
end = list(re.finditer(r'^end(if|menu)\b', s, re.M))[-1].start()
open(kconfig, 'w').write(s[:end] + open(frag).read() + s[end:])
EOF
  cat "$B/$dir/Makefile.s30" >> "$SRC/$dir/Makefile"
done
sed -i '0,/^dtb-$(CONFIG_MACH_SUN8I) += \\/s//&\n\tsun8i-a33-pocketgo-s30.dtb \\/' \
  "$SRC/arch/arm/boot/dts/allwinner/Makefile"
grep -q pocketgo-s30 "$SRC/arch/arm/boot/dts/allwinner/Makefile" || fail "could not add dtb to allwinner/Makefile"

make -C "$SRC" sunxi_defconfig >> "$LOG" 2>&1 || fail "sunxi_defconfig"
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$SRC" "$SRC/.config" "$REPO/config/kernel.fragment" >> "$LOG" 2>&1 \
  || fail "merge kernel.fragment"
make -C "$SRC" olddefconfig >> "$LOG" 2>&1 || fail "olddefconfig"
while IFS= read -r line; do
  case "$line" in CONFIG_*=y)
    grep -qx "$line" "$SRC/.config" || fail "option dropped by olddefconfig: $line" ;;
  esac
done < "$REPO/config/kernel.fragment"
make -C "$SRC" -j"$(nproc)" zImage allwinner/sun8i-a33-pocketgo-s30.dtb >> "$LOG" 2>&1 || fail "kernel build"
install -D "$SRC/arch/arm/boot/zImage" "$WORK/boot/zImage"
install -D "$SRC/arch/arm/boot/dts/allwinner/sun8i-a33-pocketgo-s30.dtb" "$WORK/boot/sun8i-a33-pocketgo-s30.dtb"
make -s -C "$SRC" kernelversion > "$WORK/boot/linux.version"

echo "== u-boot"
UB="$WORK/u-boot"
unpack "$(fetch "$UBOOT_URL" "$UBOOT_SHA256")" "$UB"
BU="$REPO/board/u-boot"
for p in "$BU"/patches/*.patch; do
  patch -d "$UB" -p1 -s < "$p" >> "$LOG" 2>&1 || fail "apply $(basename "$p")"
done
cp "$BU/pocketgo_s30_defconfig" "$UB/configs/"
if [ -f "$UB/arch/arm/dts/sun8i-a33.dtsi" ]; then
  cp "$BU/sun8i-a33-pocketgo-s30.dts" "$UB/arch/arm/dts/"
  grep -q pocketgo-s30 "$UB/arch/arm/dts/Makefile" ||
    sed -i '0,/^dtb-$(CONFIG_MACH_SUN8I_A33) += \\/s//&\n\tsun8i-a33-pocketgo-s30.dtb \\/' "$UB/arch/arm/dts/Makefile"
  sed -i '/^CONFIG_OF_UPSTREAM/d' "$UB/configs/pocketgo_s30_defconfig"
  echo '# CONFIG_OF_UPSTREAM is not set' >> "$UB/configs/pocketgo_s30_defconfig"
else
  cp "$BU/sun8i-a33-pocketgo-s30.dts" "$UB/dts/upstream/src/arm/allwinner/"
  sed -i 's|^CONFIG_DEFAULT_DEVICE_TREE=.*|CONFIG_DEFAULT_DEVICE_TREE="allwinner/sun8i-a33-pocketgo-s30"|' \
    "$UB/configs/pocketgo_s30_defconfig"
fi
make -C "$UB" pocketgo_s30_defconfig >> "$LOG" 2>&1 || fail "u-boot defconfig"
make -C "$UB" -j"$(nproc)" >> "$LOG" 2>&1 || fail "u-boot build"
install -D "$UB/u-boot-sunxi-with-spl.bin" "$WORK/u-boot-sunxi-with-spl.bin"
install -D "$UB/tools/mkimage" "$WORK/bin/mkimage"
make -s -C "$UB" ubootversion > "$WORK/u-boot.version"
"$WORK/bin/mkimage" -A arm -O linux -T script -C none -d "$BU/boot.cmd" "$WORK/boot/boot.scr" >> "$LOG" 2>&1 \
  || fail "boot.scr"

M="$WORK/MANIFEST.txt"
{
  echo "built: $(date -u +%FT%TZ)"
  echo "linux: $(cat "$WORK/boot/linux.version") ($LINUX_URL)"
  echo "u-boot: $(cat "$WORK/u-boot.version") ($UBOOT_URL)"
  echo "kernel.fragment:"; grep '^CONFIG_' "$REPO/config/kernel.fragment" | sed 's/^/  /'
  (cd "$WORK" && sha256sum boot/zImage boot/sun8i-a33-pocketgo-s30.dtb boot/boot.scr u-boot-sunxi-with-spl.bin)
} > "$M" || fail "manifest"
mkdir -p "$REPO/out" && cp "$M" "$REPO/out/MANIFEST.txt"
cat "$M"

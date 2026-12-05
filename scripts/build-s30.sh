#!/bin/bash
# Build only the mainline kernel + U-Boot from the pinned bkacjios/pocketgo-s30-cfw clone, plus our kernel fragment.
# Run inside WSL:  wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build-s30.sh
# Work dir: ~/pocketgo/s30-build. Result: $WORK/boot/{zImage,*.dtb,boot.scr}, $WORK/u-boot-sunxi-with-spl.bin,
# and MANIFEST.txt (also copied to the repo's out/ dir). On failure read ~/pocketgo/build-s30.fail.txt.
# Re-running is safe.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(dirname "$HERE")"
ROOT="$HOME/pocketgo"
UP="$ROOT/s30-cfw"
export WORK="$ROOT/s30-build"
LOG="$ROOT/build-s30.log"
FAIL="$ROOT/build-s30.fail.txt"

fail() {
  { echo "FAILED: $1"; echo "--- last 25 lines of $LOG:"; tail -n 25 "$LOG" 2>/dev/null; } | tee "$FAIL"
  exit 1
}

mkdir -p "$ROOT" "$WORK"
rm -f "$FAIL"
: > "$LOG"
# shellcheck disable=SC1091
. "$HERE/../config/upstream.env"

[ -d "$UP/.git" ] || git clone "$UPSTREAM_URL" "$UP" >> "$LOG" 2>&1 || fail "clone upstream"
cd "$UP" || fail "cd $UP"
git checkout -q "$UPSTREAM_COMMIT" >> "$LOG" 2>&1 || { git fetch -q origin >> "$LOG" 2>&1; git checkout -q "$UPSTREAM_COMMIT" >> "$LOG" 2>&1; } \
  || fail "checkout $UPSTREAM_COMMIT"
git submodule update --init --depth 1 external/linux external/u-boot >> "$LOG" 2>&1 || fail "submodule update"

echo "== kernel (log: $LOG)"
bash build/build.sh linux >> "$LOG" 2>&1 || fail "upstream build.sh linux"

# Upstream merges only its own kernel.config; add ours on top and rebuild (incremental).
SRC="$WORK/linux"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$SRC" "$SRC/.config" "$REPO/config/kernel-extra.fragment" >> "$LOG" 2>&1 \
  || fail "merge kernel-extra.fragment"
make -C "$SRC" olddefconfig >> "$LOG" 2>&1 || fail "olddefconfig"
while IFS= read -r line; do
  case "$line" in CONFIG_*=y)
    grep -qx "$line" "$SRC/.config" || fail "option dropped by olddefconfig: $line" ;;
  esac
done < "$REPO/config/kernel-extra.fragment"
make -C "$SRC" -j"$(nproc)" zImage allwinner/sun8i-a33-pocketgo-s30.dtb >> "$LOG" 2>&1 || fail "kernel rebuild"
install -D "$SRC/arch/arm/boot/zImage" "$WORK/boot/zImage"
install -D "$SRC/arch/arm/boot/dts/allwinner/sun8i-a33-pocketgo-s30.dtb" "$WORK/boot/sun8i-a33-pocketgo-s30.dtb"
make -s -C "$SRC" kernelversion > "$WORK/boot/linux.version"

echo "== u-boot"
bash build/build.sh uboot >> "$LOG" 2>&1 || fail "upstream build.sh uboot"

M="$WORK/MANIFEST.txt"
{
  echo "built: $(date -u +%FT%TZ)"
  echo "upstream: $UPSTREAM_URL @ $UPSTREAM_COMMIT"
  echo "linux: $(cat "$WORK/boot/linux.version")"
  echo "u-boot: $(cat "$WORK/u-boot.version" 2>/dev/null)"
  echo "kernel-extra.fragment:"; grep '^CONFIG_' "$REPO/config/kernel-extra.fragment" | sed 's/^/  /'
  (cd "$WORK" && sha256sum boot/zImage boot/sun8i-a33-pocketgo-s30.dtb boot/boot.scr u-boot-sunxi-with-spl.bin)
} > "$M" || fail "manifest"
mkdir -p "$REPO/out" && cp "$M" "$REPO/out/MANIFEST.txt"
cat "$M"

#!/bin/bash
# Build the PocketGo S30 SD card image with Buildroot. Run inside WSL, e.g. from Windows:
#   wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build.sh
# Everything is built under ~/pocketgo (WSL ext4), never under /mnt/d.
# Full log: ~/pocketgo/build.log. On failure a short summary is written to ~/pocketgo/build.fail.txt:
# read that file, not the whole log. Result: ~/pocketgo/buildroot/output/images/sdcard.img
# Re-running is safe: make resumes where it stopped.
set -u
# Buildroot aborts if PATH contains spaces; WSL appends the Windows PATH ("C:\Program Files\..."). Use a clean one.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$HOME/pocketgo"
BR="$ROOT/buildroot"
LOG="$ROOT/build.log"
FAIL="$ROOT/build.fail.txt"
GH=https://github.com/PocketGo-S30-CFW

fail() { echo "FAILED: $1" | tee "$FAIL"; exit 1; }

mkdir -p "$ROOT"
rm -f "$FAIL"

[ -d "$BR" ] || git clone --depth 1 -b pocketgo-s30 "$GH/buildroot.git" "$BR" || fail "clone buildroot"
# Shallow clones: Buildroot's own git download would fetch the full kernel history (several GB).
# Limitation: shallow, so no git history; deepen with `git fetch --unshallow` if you need it.
for r in linux u-boot; do
  [ -d "$ROOT/$r" ] || git clone --depth 1 -b pocketgo-s30 "$GH/$r.git" "$ROOT/$r" || fail "clone $r"
done

cd "$BR" || fail "cd $BR"
# Buildroot does NOT apply BR2_GLOBAL_PATCH_DIR patches to an *_OVERRIDE_SRCDIR tree, so apply them here
# (-N skips patches that are already applied). The dtc patch drops the dt_binding_check/libyaml requirement.
for p in "$BR"/board/pocketgo/pocketgo-s30/patches/linux/*.patch; do
  if patch -p1 -N --dry-run -d "$ROOT/linux" < "$p" > /dev/null 2>&1; then
    patch -p1 -N -d "$ROOT/linux" < "$p" || fail "apply $p"
    # The stale copy in output/build would not pick the change up (.stamp_rsynced is created only once).
    rm -rf "$BR/output/build/linux-custom"
  fi
done
printf 'LINUX_OVERRIDE_SRCDIR = %s/linux\nUBOOT_OVERRIDE_SRCDIR = %s/u-boot\n' "$ROOT" "$ROOT" > local.mk

make pocketgo_s30_defconfig > "$LOG" 2>&1 || fail "defconfig, see $LOG"
cat "$HERE/../config/buildroot.fragment" >> .config
make olddefconfig >> "$LOG" 2>&1 || fail "olddefconfig, see $LOG"
grep -q '^BR2_PACKAGE_ANDROID_TOOLS_ADBD=y' .config || fail "adbd option was dropped from .config"

# Live output goes to the terminal and the log; the caller only needs the exit code and the summary file.
make -j"$(nproc)" 2>&1 | tee -a "$LOG"
rc=${PIPESTATUS[0]}

if [ "$rc" -ne 0 ]; then
  {
    echo "make exit code $rc"
    echo "--- first errors:"
    grep -n -m12 -E 'error:|Error [0-9]|\*\*\*|fatal error|undefined reference|No such file' "$LOG"
    echo "--- last 25 lines:"
    tail -n 25 "$LOG"
  } > "$FAIL"
  echo "BUILD FAILED (exit $rc), summary in $FAIL"
  exit "$rc"
fi

ls -lh output/images/
echo "BUILD OK"

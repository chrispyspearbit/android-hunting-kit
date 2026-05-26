#!/usr/bin/env bash
#
# clone_pixel.sh — Clone the Pixel 9 family memory-bug hunting source set.
#
# Usage:
#   bash clone_pixel.sh                          # clones into ~/hunting/pixel-src
#   DEST=/Volumes/MySSD/pixel bash clone_pixel.sh
#   DEVICE=pixel8 bash clone_pixel.sh            # use pixel8 branches instead
#
# What it does:
#   - Clones 27 repos from android.googlesource.com (Pixel 9 Pro defaults).
#   - Uses --depth=1 so total stays ~5-6 GB.
#   - Continues past individual clone failures.
#   - Reports per-tier and total size at the end.
#
# Notes:
#   - The "GitHub" name people use for these repos is wrong — they are on
#     Google's Gerrit at android.googlesource.com. `git clone` works the same.
#   - Branch names roll forward each Android Security Bulletin. If a clone
#     fails with "remote branch not found", check
#     `git ls-remote --heads <url> | head -20` to find the current name.
#
set -u  # not -e: we want failures to be non-fatal

DEST="${DEST:-$HOME/hunting/pixel-src}"
DEVICE="${DEVICE:-pixel9pro}"

case "$DEVICE" in
  pixel9pro|pixel9)        KBRANCH="android-gs-caimito-6.1-android16"; SOC="zumapro"; BOARD="caimito" ;;
  pixel9profold|pixel9pf)  KBRANCH="android-gs-comet-6.1-android16";   SOC="zumapro"; BOARD="comet"   ;;
  pixel9a)                 KBRANCH="android-gs-tegu-6.1-android16";    SOC="zumapro"; BOARD="tegu"    ;;
  pixel8|pixel8pro)        KBRANCH="android-gs-shusky-6.1-android16";  SOC="zuma";    BOARD="shusky"  ;;
  pixel8a)                 KBRANCH="android-gs-akita-6.1-android16";   SOC="zuma";    BOARD="akita"   ;;
  *) echo "Unknown DEVICE=$DEVICE. Valid: pixel9pro, pixel9profold, pixel9a, pixel8, pixel8a" >&2; exit 1 ;;
esac

GKIBRANCH="android14-6.1"
AOSPBRANCH="android-16.0.0_r4"

echo "============================================================"
echo " Pixel source clone"
echo " Device:        $DEVICE"
echo " Kernel branch: $KBRANCH"
echo " SoC tree:      $SOC"
echo " Board overlay: $BOARD"
echo " GKI branch:    $GKIBRANCH"
echo " AOSP branch:   $AOSPBRANCH"
echo " Destination:   $DEST"
echo "============================================================"

mkdir -p "$DEST"
cd "$DEST" || { echo "cannot cd $DEST"; exit 1; }

FAILED=()

clone() {
  # clone <branch> <url> <local-dir>
  local branch="$1" url="$2" dir="$3"
  if [ -d "$dir/.git" ]; then
    echo "[SKIP] $dir already exists"
    return 0
  fi
  echo ""
  echo "[CLONE] $dir   ($branch)"
  if git clone --depth=1 -b "$branch" "$url" "$dir" 2>&1 | tail -4; then
    echo "[OK]    $dir"
  else
    echo "[FAIL]  $dir"
    FAILED+=("$dir <- $url @ $branch")
  fi
}

# ---------- Tier 1: vendor kernel modules ----------
mkdir -p tier1-vendor-kernel && cd tier1-vendor-kernel || exit 1

clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/gpu                            gpu
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/video/gchips                   gchips
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/aoc                            aoc
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/edgetpu/rio                    edgetpu-rio
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/wlan/bcmdhd/bcm4398            wlan-bcm4398
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/bluetooth/broadcom             bt-broadcom
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/nfc                            nfc
clone "$KBRANCH" https://android.googlesource.com/kernel/google-modules/trusty                         trusty-kmod
clone "$KBRANCH" "https://android.googlesource.com/kernel/devices/google/$SOC"                         "soc-$SOC"
clone "$KBRANCH" "https://android.googlesource.com/kernel/devices/google/$BOARD"                       "board-$BOARD"

cd "$DEST" || exit 1

# ---------- Tier 2: GKI common kernel ----------
mkdir -p tier2-gki && cd tier2-gki || exit 1
clone "$GKIBRANCH" https://android.googlesource.com/kernel/common                                       common
cd "$DEST" || exit 1

# ---------- Tier 3: AOSP native parsers ----------
mkdir -p tier3-parsers && cd tier3-parsers || exit 1
clone "$AOSPBRANCH" https://android.googlesource.com/platform/frameworks/av                             frameworks-av
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libavc                           libavc
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libhevc                          libhevc
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libvpx                           libvpx
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libgav1                          libgav1
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libdav1d                         libdav1d
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libmpeg2                         libmpeg2
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/sonivox                          sonivox
cd "$DEST" || exit 1

# ---------- Tier 4: Mainline (Play-updatable) modules ----------
mkdir -p tier4-mainline && cd tier4-mainline || exit 1
clone "$AOSPBRANCH" https://android.googlesource.com/platform/packages/modules/Bluetooth                Bluetooth
clone "$AOSPBRANCH" https://android.googlesource.com/platform/packages/modules/Media                    Media
clone "$AOSPBRANCH" https://android.googlesource.com/platform/packages/modules/Wifi                     Wifi
clone "$AOSPBRANCH" https://android.googlesource.com/platform/packages/modules/NeuralNetworks           NeuralNetworks
cd "$DEST" || exit 1

# ---------- Tier 5: support / cross-reference ----------
mkdir -p tier5-support && cd tier5-support || exit 1
clone "$AOSPBRANCH" https://android.googlesource.com/platform/system/core                               system-core
clone "$AOSPBRANCH" https://android.googlesource.com/platform/hardware/interfaces                       hardware-interfaces
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/libnfc-nci                       libnfc-nci
clone "$AOSPBRANCH" https://android.googlesource.com/platform/external/wpa_supplicant_8                 wpa_supplicant_8
cd "$DEST" || exit 1

# ---------- Summary ----------
echo ""
echo "============================================================"
echo " DONE"
echo "============================================================"
du -sh tier*/ 2>/dev/null
echo ""
echo "Total in $DEST:"
du -sh . 2>/dev/null
echo ""

if [ "${#FAILED[@]}" -gt 0 ]; then
  echo "FAILURES (${#FAILED[@]}):"
  for f in "${FAILED[@]}"; do
    echo "  - $f"
  done
  echo ""
  echo "For each failure, run:"
  echo "  git ls-remote --heads <url> | head -20"
  echo "to find a current branch name."
  exit 1
fi

echo "All clones succeeded."
exit 0

# Pixel Source Cloning Guide

A hands-on walkthrough for getting Pixel 9-family source code onto your laptop and ready to hunt for memory-corruption bugs.

**Target hardware:** MacBook Pro M4 Pro / 48 GB / 89 GiB free
**Goal:** ~14 GB of curated source covering the highest-yield memory-bug surface on currently-shipping Pixels
**Time to download:** 30–90 min on a ~55 Mbit/s link
**Time to actually start hunting:** today

---

## 0. TL;DR — just run this

```bash
mkdir -p ~/hunting/pixel-src && cd ~/hunting/pixel-src
bash ~/Desktop/hunting/andriod/clone_pixel.sh
```

The script in this directory does everything below. Read on if you want to understand what's happening or customize it.

---

## 1. Prerequisites

### Disk space
- Need: ~14 GiB free for a single Pixel 9 branch
- Need ~30 GiB if you want Pixel 8 + Pixel 9 branches side-by-side
- Check: `df -h ~`

### Tools required
- `git` (you have it: `2.39.5 (Apple Git-154)`)
- That's it. No `repo`, no JDK, nothing else for cloning.

### Where to put the source
Don't put it inside `~/Desktop/` (Spotlight indexes Desktop heavily — wastes CPU). Use a flat `~/hunting/` or, better, an external SSD if you have one mounted.

```bash
mkdir -p ~/hunting/pixel-src
cd ~/hunting/pixel-src
```

---

## 2. The clone command pattern

Everything below uses one pattern:

```bash
git clone --depth=1 -b <branch> <url> <local-folder-name>
```

| Flag | Effect | Why |
|---|---|---|
| `--depth=1` | Only fetch the latest commit, not full history | Cuts size 5–20×. You can `git fetch --unshallow` later if needed. |
| `-b <branch>` | Check out this specific branch immediately | Avoid downloading the wrong tree. |
| `<local-folder>` | Where to put it locally | Optional; defaults to the repo's last URL segment. |

These repos live on **`android.googlesource.com`** — Google's Gerrit instance, not GitHub. Same `git clone` works.

---

## 3. Branch reference table

| Tier | What | Branch |
|---|---|---|
| 1 | Pixel 9 Pro vendor kernel | `android-gs-caimito-6.1-android16` |
| 2 | GKI (Generic Kernel Image) common | `android14-6.1` |
| 3 | AOSP userspace | `android-16.0.0_r4` |
| 4 | Mainline / Play-updatable modules | `android-16.0.0_r4` |
| 5 | Support repos | `android-16.0.0_r4` |

For other Pixel models, change the Tier 1 branch only:

| Device | Branch | SoC tree |
|---|---|---|
| Pixel 9 / 9 Pro / 9 Pro XL | `android-gs-caimito-6.1-android16` | `zumapro` |
| Pixel 9 Pro Fold | `android-gs-comet-6.1-android16` | `zumapro` |
| Pixel 9a | `android-gs-tegu-6.1-android16` | `zumapro` |
| Pixel 8 / 8 Pro | `android-gs-shusky-6.1-android16` | `zuma` |
| Pixel 8a | `android-gs-akita-6.1-android16` | `zuma` |
| Pixel 10 family | **Not yet public** as of 2026-05-22. Check `https://android.googlesource.com/kernel/manifest/+refs` |

---

## 4. The repos, tier by tier

### Tier 1 — Vendor kernel modules (~720 MB)

The highest-density LPE target on Pixel. These are **Pixel-unique** drivers; closed-source vendors haven't pre-audited them; almost every recent Pixel-specific security bulletin entry maps here.

```bash
B="android-gs-caimito-6.1-android16"
mkdir -p tier1-vendor-kernel && cd tier1-vendor-kernel

git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/gpu                          gpu
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/video/gchips                gchips
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/aoc                         aoc
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/edgetpu/rio                 edgetpu-rio
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/wlan/bcmdhd/bcm4398         wlan-bcm4398
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/bluetooth/broadcom          bt-broadcom
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/nfc                         nfc
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/google-modules/trusty                      trusty-kmod
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/devices/google/zumapro                     soc-zumapro
git clone --depth=1 -b "$B" https://android.googlesource.com/kernel/devices/google/caimito                     board-caimito
cd ..
```

| Repo | What's in it | Why memory bugs are likely |
|---|---|---|
| `gpu` | Mali kbase + Pixel `mali_pixel` shim | Most 2024–2025 in-the-wild Pixel chains used Mali. IOCTL surface, large. |
| `gchips` | Samsung MFC video codec driver | Parses untrusted bitstreams in kernel context. Repeatedly patched. |
| `aoc` | Always-On Compute (audio/sensor coprocessor) | Pixel-only, novel, few reviewers, IPC surface. |
| `edgetpu-rio` | EdgeTPU (ML accelerator) driver | IOCTLs + buffer mgmt. |
| `wlan-bcm4398` | Broadcom DHD WLAN | Historical CVE machine across all Broadcom devices. |
| `bt-broadcom` | Bluetooth controller driver | OTA-reachable. |
| `nfc` | NFC kernel driver | Proximity-reachable, tiny, high impact. |
| `trusty-kmod` | Kernel side of TEE IPC | Gateway between Android and Trusty. |
| `soc-zumapro` | Tensor G4 SoC tree (clocks, IOMMU, power) | The plumbing other drivers sit on. |
| `board-caimito` | Pixel 9 Pro board overlay | Device-specific config. |

### Tier 2 — GKI common kernel (~1 GB)

```bash
mkdir -p tier2-gki && cd tier2-gki
git clone --depth=1 -b android14-6.1 https://android.googlesource.com/kernel/common common
cd ..
```

The **generic** Linux kernel that Pixel layers on. Contains:
- `drivers/android/binder.c` (the Binder driver — kernel LPE gold)
- All upstream Linux drivers Pixel uses
- Memory management, scheduler, syscalls

### Tier 3 — AOSP native parsers (~1.5 GB)

**Stagefright-class** RCE territory. These parse untrusted media files in privileged native processes.

```bash
B="android-16.0.0_r4"
mkdir -p tier3-parsers && cd tier3-parsers

git clone --depth=1 -b "$B" https://android.googlesource.com/platform/frameworks/av                     frameworks-av
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libavc                   libavc
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libhevc                  libhevc
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libvpx                   libvpx
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libgav1                  libgav1
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libdav1d                 libdav1d
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libmpeg2                 libmpeg2
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/sonivox                  sonivox
cd ..
```

| Repo | Codec / format | Bug class |
|---|---|---|
| `frameworks-av` | MediaCodec, NuPlayer dispatch | Parcel handling, codec orchestration |
| `libavc` | H.264 | OOB read/write, integer overflow → memcpy |
| `libhevc` | H.265 | Same |
| `libvpx` | VP8/VP9 | Same |
| `libgav1` | AV1 (Google) | Same |
| `libdav1d` | AV1 (VideoLAN) | Same |
| `libmpeg2` | MPEG-2 | Same, older code = more dust |
| `sonivox` | MIDI/SMF | Long-standing parser bugs |

**Bonus:** `libavc`, `libhevc`, `libvpx`, `libgav1` all build **standalone** with libFuzzer harnesses — you don't need Android or NDK to fuzz them locally on macOS. They are the easiest possible starter.

### Tier 4 — Mainline (Play-updatable) modules (~850 MB)

These ship as **APEX modules** updated via Google Play. They are a hot 2025/2026 attack-surface focus because they update independently of carrier OTAs.

```bash
B="android-16.0.0_r4"
mkdir -p tier4-mainline && cd tier4-mainline

git clone --depth=1 -b "$B" https://android.googlesource.com/platform/packages/modules/Bluetooth        Bluetooth
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/packages/modules/Media           Media
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/packages/modules/Wifi            Wifi
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/packages/modules/NeuralNetworks  NeuralNetworks
cd ..
```

- `Bluetooth` = Gabeldorsche/Floss (the **current** stack — `system/bt`/Fluoride is dead code on supported Pixels).
- `Media` = MediaProvider, lots of recent EoP CVEs.
- `Wifi` = framework + supplicant glue.
- `NeuralNetworks` = NNAPI runtime, ML data ingestion surface.

### Tier 5 — Support / cross-reference (~700 MB)

Helper repos for understanding how the above plug into the system. Don't hunt here directly first, but you'll grep these constantly.

```bash
B="android-16.0.0_r4"
mkdir -p tier5-support && cd tier5-support

git clone --depth=1 -b "$B" https://android.googlesource.com/platform/system/core                  system-core
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/hardware/interfaces          hardware-interfaces
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/libnfc-nci          libnfc-nci
git clone --depth=1 -b "$B" https://android.googlesource.com/platform/external/wpa_supplicant_8    wpa_supplicant_8
cd ..
```

---

## 5. Verifying the clone

After the script finishes:

```bash
cd ~/hunting/pixel-src
du -sh tier*/
du -sh .
```

Expected output (approximate):

```
720M    tier1-vendor-kernel/
1.0G    tier2-gki/
1.5G    tier3-parsers/
850M    tier4-mainline/
700M    tier5-support/
4.8G    .
```

Wait — that adds to ~4.8 GB, not 14 GB. That's because the `--depth=1` flag keeps each working tree tiny. The "14 GB" figure was an upper estimate; you'll likely come in around **5–6 GB total**, which is even better.

**Sanity check** one repo built OK:

```bash
cd tier1-vendor-kernel/gpu
ls
git log --oneline -5
git branch -v
```

You should see a single branch checked out and 5 recent commits.

---

## 6. What to do AFTER cloning

### Step 1 — Read recent patches in each repo

For each tier-1 repo, see what Google has been patching:

```bash
cd ~/hunting/pixel-src/tier1-vendor-kernel/gpu
git log --since=2025-01-01 --oneline | head -50
```

Every commit with a CVE ID, "fix", "OOB", "UAF", "overflow", or "leak" in the subject is a bug class worth understanding.

### Step 2 — Map patches to Android Security Bulletin

For each interesting commit, search `https://source.android.com/docs/security/bulletin/pixel` for the CVE — that tells you the impact rating and whether it was exploited in the wild.

### Step 3 — Variant analysis

Once you understand one bug pattern, grep the **same repo** for the same pattern elsewhere. Most of bug bounty income comes from variant analysis, not from finding novel bug classes.

Useful starter Semgrep query (run against `~/hunting/pixel-src/tier3-parsers/libavc`):

```bash
brew install semgrep   # already installed for you
cd ~/hunting/pixel-src/tier3-parsers/libavc
semgrep --config=p/c --severity=ERROR .
```

### Step 4 — Standalone fuzzing on the easy parsers

For `libavc`, `libhevc`, `libvpx`, `libgav1`:

```bash
cd ~/hunting/pixel-src/tier3-parsers/libavc
# Each codec lib has fuzzers in fuzzer/ or test/fuzzer/
ls fuzzer/ 2>/dev/null
# Build with libFuzzer + ASan locally on macOS clang:
clang++ -g -O1 -fsanitize=address,fuzzer fuzzer/avc_dec_fuzzer.cpp -Iinc/ -Icommon/ ... -o avc_fuzz
./avc_fuzz corpus/
```

(The exact include paths vary by repo — read each repo's `Android.bp` to learn what gets compiled in.)

### Step 5 — Kernel work needs a build environment

The Tier 1/2 kernel repos require Google's kernel build toolchain to actually compile. For just *reading* code, you don't need it. For building (and later fuzzing/syzkaller), follow `https://source.android.com/docs/setup/build/building-pixel-kernels` later.

---

## 7. Adding history later

If you decided `--depth=1` was too restrictive (e.g. you want to study a 2-year patch history):

```bash
cd <some-repo>
git fetch --unshallow
```

This pulls the rest of the history. Expect 2–10x growth per repo.

---

## 8. Adding Pixel 8 alongside Pixel 9

If you also want Pixel 8 source for comparison:

```bash
cd ~/hunting/pixel-src
mkdir -p tier1-vendor-kernel-pixel8 && cd tier1-vendor-kernel-pixel8

B8="android-gs-shusky-6.1-android16"
git clone --depth=1 -b "$B8" https://android.googlesource.com/kernel/google-modules/gpu       gpu
git clone --depth=1 -b "$B8" https://android.googlesource.com/kernel/devices/google/zuma      soc-zuma
git clone --depth=1 -b "$B8" https://android.googlesource.com/kernel/devices/google/shusky    board-shusky
# ...repeat for other modules; SoC tree is `zuma`, not `zumapro`
```

Comparing Pixel 8 vs Pixel 9 driver code reveals which bugs were silently patched in one and not the other — a very productive activity.

---

## 9. Troubleshooting

### A clone fails with "remote branch X not found"
Branch names roll forward each ASB. Check the live list:

```bash
git ls-remote --heads https://android.googlesource.com/kernel/google-modules/gpu | head -20
```

Pick the most recent `android-gs-caimito-*` and substitute it.

### "Repository not found"
The repo was moved or renamed. `webfetch https://android.googlesource.com/` and search.

### Clone is incredibly slow
Wi-Fi can be the culprit. Switch to Ethernet via a USB-C dongle for the big repos (`kernel/common` is the worst). Or run the script overnight.

### Disk fills up
Check: `df -h ~`. Remove unused tiers, or clone to an external SSD instead:

```bash
mkdir -p /Volumes/MySSD/hunting/pixel-src
cd /Volumes/MySSD/hunting/pixel-src
# ... run script
```

### macOS APFS case sensitivity
Default APFS volumes on macOS are **case-insensitive**. AOSP/kernel sources include files that differ only by case in some subtrees. This rarely breaks reads/greps but can break builds. If you plan to compile: create a case-sensitive APFS volume:

```
Disk Utility → File → New Image → Sparse Disk Image → Case-sensitive APFS
```

Mount it and clone in there. Not needed for reading/static analysis.

---

## 10. What you have at the end

A `~/hunting/pixel-src/` directory laid out like:

```
~/hunting/pixel-src/
├── tier1-vendor-kernel/
│   ├── gpu/                  # Mali — start here
│   ├── gchips/               # Samsung MFC video
│   ├── aoc/
│   ├── edgetpu-rio/
│   ├── wlan-bcm4398/
│   ├── bt-broadcom/
│   ├── nfc/
│   ├── trusty-kmod/
│   ├── soc-zumapro/
│   └── board-caimito/
├── tier2-gki/
│   └── common/               # GKI Linux kernel
├── tier3-parsers/
│   ├── frameworks-av/
│   ├── libavc/               # H.264 — your standalone fuzz target
│   ├── libhevc/
│   ├── libvpx/
│   ├── libgav1/
│   ├── libdav1d/
│   ├── libmpeg2/
│   └── sonivox/
├── tier4-mainline/
│   ├── Bluetooth/
│   ├── Media/
│   ├── Wifi/
│   └── NeuralNetworks/
└── tier5-support/
    ├── system-core/
    ├── hardware-interfaces/
    ├── libnfc-nci/
    └── wpa_supplicant_8/
```

About 5–6 GB. Search-indexable in seconds with `ripgrep` (you have it via `brew`).

---

## 11. Suggested first session (60–90 min)

1. Clone everything (~30 min download).
2. `cd ~/hunting/pixel-src/tier1-vendor-kernel/gpu && git log --since=2025-01-01 --oneline | head -30` — read the last 30 commits to the Mali driver.
3. Pick one commit that says "fix" — `git show <hash>` — understand what was wrong and what fixed it.
4. Grep the rest of the tree for the same pattern: `rg <suspicious-function-or-pattern>`.
5. Repeat for `gchips`, `aoc`, `bt-broadcom`.
6. End the session by writing down 3 things in `~/Desktop/hunting/andriod/notes/` about what you saw.

This single session calibrates more than 10 hours of reading random AOSP would. From there: keep widening, eventually pick ONE driver to own, and build a fuzz harness for it.

---

## References

- Android Security Bulletins (Pixel): https://source.android.com/docs/security/bulletin/pixel
- Pixel kernel build instructions: https://source.android.com/docs/setup/build/building-pixel-kernels
- AOSP build numbers ↔ source tags: https://source.android.com/docs/setup/about/build-numbers
- Full repo target list (this repo): `./PIXEL_TARGETS.md`
- Machine readiness report: `./ANDROID_RESEARCH_READINESS.md`
- The runnable script: `./clone_pixel.sh`

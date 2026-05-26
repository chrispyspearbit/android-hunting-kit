# Pixel memory-corruption hunting: source map

Date compiled: 2026-05-22
All "OK" / "FAIL" reachability checks against `android.googlesource.com` performed live.

> **Repo host note.** Pixel-relevant source lives on **`android.googlesource.com`** (Gerrit, plain `git` over HTTPS). GitHub mirrors exist (e.g., GrapheneOS) but the authoritative trees are on googlesource. There is no AOSP repo on github.com — do not waste time grepping GitHub for `platform/frameworks/av`.

---

## 1. Current Pixel lineup (May 2026)

Marketing name → internal codename (device) → SoC platform codename → SoC → launch → current Android → kernel base.

| Marketing | Codename | Manifest grouping | SoC | SoC code | Launch | Android | Kernel |
|---|---|---|---|---|---|---|---|
| Pixel 8 | shiba | shusky | Tensor G3 | zuma | Oct 2023 | 15 (16 rolling) | 6.1 (GKI `android14-6.1`) |
| Pixel 8 Pro | husky | shusky | Tensor G3 | zuma | Oct 2023 | 15 (16 rolling) | 6.1 |
| Pixel 8a | akita | akita | Tensor G3 | zuma | May 2024 | 15 (16 rolling) | 6.1 |
| Pixel 9 | tokay | caimito | Tensor G4 | zumapro | Aug 2024 | 16 | 6.1 |
| Pixel 9 Pro | caiman | caimito | Tensor G4 | zumapro | Aug 2024 | 16 | 6.1 |
| Pixel 9 Pro XL | komodo | caimito | Tensor G4 | zumapro | Aug 2024 | 16 | 6.1 |
| Pixel 9 Pro Fold | comet | comet | Tensor G4 | zumapro | Sept 2024 | 16 | 6.1 |
| Pixel 9a | tegu | tegu | Tensor G4 | zumapro | Apr 2025 | 16 | 6.1 |
| Pixel 10 | frankel | (laguna, see §3.3) | Tensor G5 | laguna | Aug 2025 | 16 | 6.6 (per GrapheneOS prebuilts) |
| Pixel 10 Pro | blazer | (laguna) | Tensor G5 | laguna | Aug 2025 | 16 | 6.6 |
| Pixel 10 Pro XL | mustang | (laguna) | Tensor G5 | laguna | Aug 2025 | 16 | 6.6 |
| Pixel 10 Pro Fold | rango | (laguna) | Tensor G5 | laguna | Oct 2025 | 16 | 6.6 |

Notable platform shifts versus prior generations:
- **Pixel 10 GPU is Imagination PowerVR DXT-48-1536** — NOT ARM Mali. This is the first Pixel without Mali. Hunt PowerVR sources for laguna, Mali sources for shiba/husky/akita/tokay/caiman/komodo/comet/tegu (zuma + zumapro).
- **Tensor G5 is fabbed at TSMC N3E**, with a Google-designed core layout (no longer Exynos-derived). Architectural changes likely shift the kernel surface; expect rebased drivers.

---

## 2. Source-of-truth references

| Resource | URL |
|---|---|
| Build numbers / tag table | https://source.android.com/docs/setup/about/build-numbers |
| Build Pixel kernels | https://source.android.com/docs/setup/build/building-pixel-kernels |
| Build kernels (generic) | https://source.android.com/docs/setup/build/building-kernels |
| Android Security Bulletins index | https://source.android.com/docs/security/bulletin |
| Pixel Update Bulletins index | https://source.android.com/docs/security/bulletin/pixel |
| Most recent ASB (May 2026) | https://source.android.com/docs/security/bulletin/2026/2026-05-01 |
| Most recent Pixel bulletin (May 2026) | https://source.android.com/docs/security/bulletin/pixel/2026/2026-05-01 |
| Factory images | https://developers.google.com/android/images |
| Driver binaries | https://developers.google.com/android/drivers |
| Gerrit code search | https://cs.android.com |
| Kernel manifest refs | https://android.googlesource.com/kernel/manifest/+refs |

Build numbers ground truth, most recent ~8 rows (verified live):

| Build ID | Tag | Android | Patch | Devices |
|---|---|---|---|---|
| BP4A.251205.006 | android-16.0.0_r4 | 16 | 2025-12-05 | (Pixel 10 family path) |
| BP3A.250905.014 | android-16.0.0_r3 | 16 | 2025-09-05 | (Pixel 10 family path) |
| BP2A.250605.031.A3 | android-16.0.0_r2 | 16 | 2025-06-05 | — |
| BP2A.250605.031.A2 | android-16.0.0_r1 | 16 | 2025-06-05 | — |
| BP1A.250505.005.D1 | android-15.0.0_r36 | 15 | 2025-05-05 | Pixel 9, 9 Pro, 9 Pro Fold, 9 Pro XL |
| BP1A.250505.005.A1 | android-15.0.0_r33 | 15 | 2025-05-05 | Pixel 9, 9 Pro, 9 Pro Fold, 9 Pro XL |
| BD4A.250505.003 | android-15.0.0_r31 | 15 | 2025-05-05 | Pixel 9a |
| BP1A.250405.007.B1 | android-15.0.0_r28 | 15 | 2025-04-05 | Pixel 7, 7a, 7 Pro, 8, 8a, 8 Pro, Fold |

---

## 3. Kernel source map (primary target)

The Pixel kernel is **not** built from `repo init platform/manifest`. It uses a separate kernel manifest at `kernel/manifest` with a per-device-group branch (`android-gs-<group>-<kernelver>-<platform>`). The GKI part lives in `kernel/common`, vendor surface lives in `kernel/devices/google/*` and `kernel/google-modules/*` (the manifest groups them under `private/...` namespaces).

Live `git ls-remote` confirmed the following branches exist as of 2026-05-22:

```
android-gs-shusky-6.1-android16     # Pixel 8 / 8 Pro
android-gs-akita-6.1-android16      # Pixel 8a
android-gs-caimito-6.1-android16    # Pixel 9 / 9 Pro / 9 Pro XL
android-gs-comet-6.1-android16      # Pixel 9 Pro Fold
android-gs-tegu-6.1-android16       # Pixel 9a
```

### 3.1 Tensor G3 (zuma) — Pixel 8 / 8 Pro / 8a

```
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-shusky-6.1-android16
repo sync -c --no-tags    # Pixel 8 / 8 Pro
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-akita-6.1-android16
repo sync -c --no-tags    # Pixel 8a
```

Concrete per-device project paths (manifest-verified):
- `kernel/common` (GKI; checks out branch `android14-6.1`) — `git ls-remote OK`
- `kernel/devices/google/zuma` — SoC platform tree (gs201-successor) — `OK`
- `kernel/devices/google/shusky` — shared Pixel 8 / 8 Pro overlays — `OK`
- `kernel/devices/google/akita` — Pixel 8a overlay — `OK`
- `kernel/devices/google/common` — `OK`

`kernel/common` `--depth=1` is ~1.0 GB; per-device trees are ~50-150 MB each.

### 3.2 Tensor G4 (zumapro) — Pixel 9 / 9 Pro / 9 Pro XL / 9 Pro Fold / 9a

```
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-caimito-6.1-android16   # tokay/caiman/komodo
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-comet-6.1-android16    # 9 Pro Fold
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-tegu-6.1-android16     # 9a
repo sync -c --no-tags
```

- `kernel/devices/google/zumapro` — Tensor G4 SoC tree — `OK`
- `kernel/devices/google/caimito` — `OK`
- `kernel/devices/google/comet` — `OK`
- `kernel/devices/google/tegu` — `OK`

### 3.3 Tensor G5 (laguna) — Pixel 10 family

**No public `android-gs-laguna-*` kernel manifest branch exists at `android.googlesource.com/kernel/manifest` as of 2026-05-22** (verified via `git ls-remote --heads` — 506 branches total, zero matching `laguna`, zero matching `frankel|blazer|mustang|rango`). Google has historically delayed Pixel kernel publishing 1-3 months after device launch; for the Pixel 10 series (launched Aug-Oct 2025) the public release is overdue but not yet shipped. **Recheck after each monthly ASB.**

Workable proxies for laguna in the meantime:
- **GrapheneOS prebuilts** at `https://github.com/GrapheneOS/device_google_laguna-kernels_6.6` carries the binary kernel + headers GrapheneOS shipped on Pixel 10 (branch `16-qpr2`). These are prebuilts, not source, but headers + structures are present.
- Mainline-Linux porting effort: see https://www.hackster.io/news/google-releases-early-patches-for-running-mainline-linux-on-its-pixel-10-smartphone-family-124cd3210699 — Google posted early patches to `linux-next` for laguna; you can grep `lkml.org` for `laguna` patches from Google senders (2025-Q4 onwards).
- Action: file the gap explicitly. Until Google publishes `android-gs-laguna-*`, the **Pixel 10 vendor kernel surface is not auditable from source**; only the GKI portion (kernel/common, see §3.4) is.

### 3.4 GKI common kernel

All current Pixels ship a kernel based on `kernel/common` branch `android14-6.1` (verified live — branch HEAD `b07bd8273426d5d3b9dc3cf6eea8afa2221ad8d5`). Pixel 10 ships 6.6, which corresponds to `android16-6.6` on `kernel/common` (also present).

```
git clone --depth=1 -b android14-6.1 https://android.googlesource.com/kernel/common
git clone --depth=1 -b android16-6.6 https://android.googlesource.com/kernel/common kernel-6.6
```

Approximate `--depth=1` size: ~1.0 GB per branch (full Linux source tree).

### 3.5 google-modules — vendor kernel surface (the highest-yield target)

Manifest-verified projects under `private/google-modules/...` (paths checked out under `kernel/google-modules/...`):

| Path on googlesource | Domain | Bug-class hint |
|---|---|---|
| `kernel/google-modules/gpu` | ARM Mali driver (Bifrost/Valhall — varies by SoC) | OOB write, UAF in CSF/jobs (CVE-2022-22706, CVE-2023-26083, CVE-2023-48409 lineage); kernel-side exploit primitive |
| `kernel/google-modules/video/gchips` | Samsung S5P MFC video codec (decoder/encoder for h264/h265/vp9) | Userspace-to-kernel ioctl OOB; integer overflow in buffer allocation; this is where the **VPU / MFC** Pixel bulletin CVEs live |
| `kernel/google-modules/edgetpu/rio` (zumapro) | EdgeTPU driver | Buffer mgmt, mmap surface |
| `kernel/google-modules/gxp/zuma` | GXP DSP driver | Memory mapping, IOCTL |
| `kernel/google-modules/wlan/bcmdhd/bcm4398` | Broadcom DHD WLAN | Frame parsing, OOB in management-frame handlers |
| `kernel/google-modules/bluetooth/broadcom` | Broadcom BT firmware loader | UART/HCI parsing |
| `kernel/google-modules/nfc` | ST21NFC NFC driver | I2C frame parsing |
| `kernel/google-modules/trusty` | Trusty IPC kernel-side | Smc/IPC parsing |
| `kernel/google-modules/aoc` | Always-on compute | Shared-memory IPC parsing — historic source of Pixel-specific kernel CVEs |
| `kernel/google-modules/soc/gs` | gs / Tensor SoC core | Power, clock, scheduler — less direct memory surface |
| `kernel/google-modules/touch/common` | Touch | I2C input parsing |
| `kernel/google-modules/bms` | Battery management | Documented Pixel CVE source (e.g., `GsBatteryService`) |
| `kernel/google-modules/display/samsung` | Samsung display | DRM/KMS, DSI parsing |

All `--depth=1` clones are individually small (10-200 MB each). The hot ones for a memory-corruption-only campaign are **gpu, video/gchips, aoc, wlan, bluetooth, nfc, trusty**.

---

## 4. AOSP framework / system / packages — memory-bug-relevant subset

All reachability checks live. `--depth=1` sizes are rough estimates (most fit comfortably under 1 GB each).

| Repo | URL | `--depth=1` | Why hunt here |
|---|---|---|---|
| `platform/frameworks/av` | https://android.googlesource.com/platform/frameworks/av | ~600 MB | MediaCodec / NuPlayer / MediaExtractor — the Stagefright lineage. Native parsers + IPC binders. Highest historical RCE yield in Android. **OK** |
| `platform/external/libavc` | https://android.googlesource.com/platform/external/libavc | ~200 MB | H.264 software decoder. OOB read/write goldmine. Parser-heavy. **OK** |
| `platform/external/libhevc` | https://android.googlesource.com/platform/external/libhevc | ~200 MB | H.265 software decoder. Same as above. **OK** |
| `platform/external/libvpx` | https://android.googlesource.com/platform/external/libvpx | ~200 MB | VP8/VP9 decoder. **OK** |
| `platform/external/libgav1` | https://android.googlesource.com/platform/external/libgav1 | ~50 MB | AV1 (Google's). **OK** |
| `platform/external/libdav1d` | https://android.googlesource.com/platform/external/libdav1d | ~50 MB | AV1 (VideoLAN's, also used in Android). **OK** |
| `platform/external/libmpeg2` | https://android.googlesource.com/platform/external/libmpeg2 | ~80 MB | MPEG-2 decoder. **OK** |
| `platform/external/libaom` | https://android.googlesource.com/platform/external/libaom | ~150 MB | AV1 reference. **OK** |
| `platform/external/sonivox` | https://android.googlesource.com/platform/external/sonivox | ~30 MB | EAS audio engine (MIDI / SMF parser — classic Stagefright sibling). **OK** |
| `platform/external/libnfc-nci` | https://android.googlesource.com/platform/external/libnfc-nci | ~50 MB | NFC NCI parser. **OK** |
| `platform/external/wpa_supplicant_8` | https://android.googlesource.com/platform/external/wpa_supplicant_8 | ~200 MB | Wi-Fi supplicant + EAP — frame parsing on hostile networks. **OK** |
| `platform/external/boringssl` | https://android.googlesource.com/platform/external/boringssl | ~250 MB | TLS/crypto — generally hardened but still occasional OOB. **OK** |
| `platform/external/sqlite` | https://android.googlesource.com/platform/external/sqlite | ~150 MB | SQLite parser surface (FTS, JSON). **OK** |
| `platform/packages/modules/Bluetooth` | https://android.googlesource.com/platform/packages/modules/Bluetooth | ~400 MB | **CURRENT** Bluetooth stack (Gabeldorsche / Floss). Replaces system/bt for code that ships via Mainline module. Default since Android 13. **OK** |
| `platform/system/bt` | https://android.googlesource.com/platform/system/bt | ~250 MB | Legacy Fluoride. Still exists as a repo, no longer the live target on current Pixels (Pixel 9/10 ship the Mainline `Bluetooth` module). Useful as historical context only. **OK** |
| `platform/system/nfc` | https://android.googlesource.com/platform/system/nfc | ~30 MB | System-side NFC bindings. **OK** |
| `platform/packages/apps/Nfc` | https://android.googlesource.com/platform/packages/apps/Nfc | ~100 MB | Nfc app, NCI dispatch. **OK** |
| `platform/system/core` | https://android.googlesource.com/platform/system/core | ~150 MB | init, libcutils, fastboot, adbd. CVE-2026-0073 (May 2026 ASB) was an adbd RCE. **OK** |
| `platform/hardware/interfaces` | https://android.googlesource.com/platform/hardware/interfaces | ~300 MB | HAL HIDL/AIDL definitions. Surface where untrusted clients hit privileged HAL implementations. **OK** |
| `platform/packages/modules/NeuralNetworks` | https://android.googlesource.com/platform/packages/modules/NeuralNetworks | ~150 MB | NNAPI — model-graph parser, DSP dispatch. **OK** |
| `platform/packages/modules/NetworkStack` | https://android.googlesource.com/platform/packages/modules/NetworkStack | ~50 MB | DHCP, DNS, packet parsing. Mainline updatable. **OK** |
| `platform/packages/modules/Connectivity` | https://android.googlesource.com/platform/packages/modules/Connectivity | ~150 MB | Mainline updatable. Tethering, IP stack glue. **OK** |
| `platform/packages/modules/Wifi` | https://android.googlesource.com/platform/packages/modules/Wifi | ~250 MB | Mainline Wi-Fi framework + supplicant glue. **OK** |
| `platform/packages/modules/Media` | https://android.googlesource.com/platform/packages/modules/Media | ~50 MB | MediaProvider Mainline module — has been HOT in 2025/2026 ASBs (5+ EoP CVEs in March 2026 alone). **OK** |

**Bluetooth stack reality check.** Verified via live `git ls-remote`: both `platform/system/bt` and `platform/packages/modules/Bluetooth` exist on googlesource. Current Pixels (Android 13+, so all currently-supported devices) ship the **Mainline `packages/modules/Bluetooth` module** which contains the Gabeldorsche/Floss stack. `system/bt` is effectively dead-code on a current device — clone only if you're auditing a regression that landed pre-Android 13.

**libwebp / libavif / libheif gotcha.** `https://android.googlesource.com/platform/external/libwebp` returns 404 (verified). Google upstreams these — clone from `https://chromium.googlesource.com/webm/libwebp` (verified OK), `https://aomedia.googlesource.com/libavif`, and `https://github.com/strukturag/libheif`. Same code lands on Pixel via prebuilt or external import.

---

## 5. Mali GPU driver (Pixel 8 / 8a / 8 Pro / 9 / 9a / 9 Pro / 9 Pro XL / 9 Pro Fold)

**Where it lives on a Pixel.** The Mali kbase driver source is checked into the per-SoC kernel tree at `kernel/google-modules/gpu` (manifest path `private/google-modules/gpu`). After `repo sync` this lands under `private/google-modules/gpu/mali_kbase/` and `private/google-modules/gpu/mali_pixel/`. The Pixel-specific `mali_pixel` shim contains custom memory management hooks added by Google on top of upstream ARM `kbase`.

```
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/gpu
```

Reachability: `OK` (verified).

**Driver versions per SoC** (based on ARM Mali product naming + Tensor SoC):
- Tensor G3 (zuma): Mali-G715 (Immortalis-G715 on Pixel 8 Pro) — **Valhall** architecture, **CSF** (Command Stream Frontend, not legacy JM)
- Tensor G4 (zumapro): Mali-G715 derivative — Valhall / CSF
- Tensor G5 (laguna): **no Mali**. Imagination PowerVR DXT-48-1536 instead.

**Bug-class focus.** The Mali Valhall CSF driver has been one of the most prolific Android kernel-LPE sources for the past three years. Recent bulletin patterns (2026-03 ASB included `CVE-2025-2879` — Arm Mali, High, EoP). The `mali_pixel` shim is *Pixel-only* and has had multiple high CVEs — start there before mali_kbase since you'll be reading code that has had fewer eyes per LOC.

**Pixel 10 GPU note.** No Mali on Pixel 10. Imagination PowerVR-GPU CVEs (March 2026 ASB had 6: CVE-2025-10865, -13952, -58407, -58408, -58409, -58411 — all High) target this surface. Imagination's Rogue/PowerVR DDK source isn't on `android.googlesource.com`; what ships on the device is closed-source for now. The kernel headers shipped in GrapheneOS prebuilts are your best public window.

---

## 6. Trusty TEE

```
repo init -u https://android.googlesource.com/trusty/manifest -b master   # full Trusty tree
repo sync -c --no-tags
```

| Repo | URL | Status |
|---|---|---|
| Trusty manifest | https://android.googlesource.com/trusty/manifest | OK |
| Trusty (the kernel) | https://android.googlesource.com/trusty/external/trusty | OK |
| `platform/external/trusty` | https://android.googlesource.com/platform/external/trusty | **FAIL** (does NOT exist) |
| Trusty kernel-side (in Pixel kernel manifest) | `kernel/google-modules/trusty` | OK |

**On-device reality.** Pixels run Trusty as the TEE OS on the Tensor application processor; the **Titan M2** secure element runs a separate closed-firmware. So the audit-able surface is:
1. `trusty/external/trusty` — Trusty kernel + TIPC + libc
2. `kernel/google-modules/trusty` — the Linux-side driver for IPC
3. Trusty Trusted Applications (TAs) — partially open in `trusty/` namespace; Google's StrongBox TA is closed.

Titan M2 firmware is closed-source. Don't go looking for it. CVE-2025-48651 (April 2026, High, StrongBox) tells you Google still wants reports on StrongBox-adjacent behavior — but you can only blackbox it.

---

## 7. Mapping build → source: worked example

**Build picked:** `BP1A.250505.005.D1` (tag `android-15.0.0_r36`, security patch `2025-05-05`, devices = Pixel 9 / 9 Pro / 9 Pro Fold / 9 Pro XL). Verified live in §2.

To clone exactly what shipped on that build of a Pixel 9 Pro:

```
# AOSP platform source at that exact tag
mkdir aosp-android-15.0.0_r36 && cd aosp-android-15.0.0_r36
repo init -u https://android.googlesource.com/platform/manifest -b android-15.0.0_r36
repo sync -c --no-tags -j8     # ~250 GB, skip for surgical hunt

# OR surgically clone the high-yield platform repos at that tag:
git clone --depth=1 -b android-15.0.0_r36 https://android.googlesource.com/platform/frameworks/av
git clone --depth=1 -b android-15.0.0_r36 https://android.googlesource.com/platform/packages/modules/Bluetooth
# ... etc.

# Pixel 9 Pro (caiman, caimito group) kernel for the same era
mkdir caimito-kernel && cd caimito-kernel
repo init -u https://android.googlesource.com/kernel/manifest -b android-gs-caimito-6.1-android16
repo sync -c --no-tags -j8     # ~5-8 GB
```

If you want the kernel branch that *exactly* matches the 2025-05 patch, look at `kernel/common` tag history on `android14-6.1` near 2025-05-05 — Google does not tag kernel snapshots with build IDs, so use the branch HEAD as of the same calendar week. The `kernel/manifest` branch was `android-gs-caimito-6.1-android15-qpr1` *at that point in time*; today's `-android16` is the rolling successor.

Caveat: AOSP tags trail Pixel-shipped fingerprint. Google publishes the tag a few weeks **after** the build is on devices. Build numbers without a tag on the build-numbers page = source not yet released.

---

## 8. Recent CVE → repo cross-reference

Drawn from the March 2026 ASB + Pixel bulletin (most recent ones with detail extracted; April/May had not yet exposed full tables at fetch time). Memory-corruption-relevant only:

| CVE | Severity | Type | Component | Clone target |
|---|---|---|---|---|
| CVE-2026-0006 | Critical | RCE | System / OpenAPV codec | `platform/frameworks/av` (or external OpenAPV import) |
| CVE-2024-43859 | Critical | EoP | Kernel / f2fs | `kernel/common` (filesystem path) |
| CVE-2026-0037 / 0038 / 0027 / 0028 / 0030 / 0031 | Critical | EoP | pKVM / Hypervisor | `kernel/common` (arch/arm64/kvm) |
| CVE-2025-38618 | High | EoP | Kernel / vsock | `kernel/common` (net/vmw_vsock) |
| CVE-2025-39682 / 39946 / 38616 | High | EoP | Kernel / TLS | `kernel/common` (net/tls) |
| CVE-2025-2879 | High | (Arm-disclosed) | Mali GPU | `kernel/google-modules/gpu` |
| CVE-2025-10865 / 13952 / 58407 / 58408 / 58409 / 58411 | High | (Img-disclosed) | PowerVR GPU | (Pixel 10 only; closed-source DDK) |
| CVE-2026-0114 / 0120 | Critical | RCE | Modem / Baseband | closed-source (Samsung Shannon) |
| CVE-2026-0116 / 0117 | High | RCE/EoP | MFC (Samsung MFC video codec) | `kernel/google-modules/video/gchips` |
| CVE-2026-0112 / 0121 | High | EoP/ID | VPU | `kernel/google-modules/video/gchips` |
| CVE-2026-0108 | High | ID | GPU | `kernel/google-modules/gpu` |
| CVE-2026-0109 | Mod | DoS | Wifi | `kernel/google-modules/wlan/bcmdhd/bcm4398` |
| CVE-2026-0123 | Mod | EoP | AOC | `kernel/google-modules/aoc` |
| CVE-2026-0073 | Critical | RCE | adbd | `platform/system/core` |
| CVE-2024-43766 | High | ID | Bluetooth | `platform/packages/modules/Bluetooth` |
| CVE-2025-48641 | High | EoP | NFC | `platform/system/nfc` + `platform/packages/apps/Nfc` |
| CVE-2025-48544 / 48567 / 48578 / 48579 / 48582 / 0035 | High | EoP | MediaProvider | `platform/packages/modules/Media` |

Read: Mainline modules (Media, Bluetooth, Connectivity), the Pixel `gchips` MFC driver, `pKVM`, and Mali GPU continue to be the highest-density vein. Modem and Titan-side issues are real but **closed-source**, do not waste cycles.

---

## 9. Recommended hunting set

Total ~14 GB. Order = best expected memory-bug yield per GB and per hour-of-reading.

```bash
# === Tier 1: vendor kernel modules — highest LPE yield, mostly Pixel-unique ===
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/gpu                       # Mali kbase + mali_pixel shim. ~120 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/video/gchips              # Samsung MFC — multiple recent CVEs. ~80 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/aoc                       # Always-on compute — Pixel-only kernel surface. ~50 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/edgetpu/rio               # EdgeTPU driver. ~40 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/wlan/bcmdhd/bcm4398       # Broadcom DHD WLAN. ~150 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/bluetooth/broadcom        # BT controller driver. ~30 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/nfc                       # NFC kernel driver. ~10 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/google-modules/trusty                    # Trusty IPC kernel-side. ~10 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/devices/google/zumapro                   # Tensor G4 SoC tree. ~200 MB
git clone --depth=1 -b android-gs-caimito-6.1-android16 \
    https://android.googlesource.com/kernel/devices/google/caimito                   # Pixel 9 board overlay. ~30 MB

# === Tier 2: GKI common kernel — generic Linux surface, also high yield ===
git clone --depth=1 -b android14-6.1 \
    https://android.googlesource.com/kernel/common                                    # GKI for Pixel 8/9/9a. ~1.0 GB

# === Tier 3: AOSP userspace native parsers — Stagefright-class RCE ===
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/frameworks/av                          # MediaCodec / NuPlayer. ~600 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libavc                        # H.264. ~200 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libhevc                       # H.265. ~200 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libvpx                        # VP8/VP9. ~200 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libgav1                       # AV1 (Google). ~50 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libdav1d                      # AV1 (VideoLAN). ~50 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libmpeg2                      # MPEG-2. ~80 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/sonivox                       # MIDI/SMF parser. ~30 MB

# === Tier 4: Mainline modules — Play-updatable, hot in 2025/2026 ASBs ===
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/packages/modules/Bluetooth             # Gabeldorsche/Floss BT. ~400 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/packages/modules/Media                 # MediaProvider — many recent EoP. ~50 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/packages/modules/Wifi                  # Wi-Fi framework + supplicant glue. ~250 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/packages/modules/NeuralNetworks        # NNAPI. ~150 MB

# === Tier 5: support, used for cross-reference / native-IPC plumbing ===
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/system/core                            # init, adbd, libcutils. ~150 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/hardware/interfaces                    # HAL definitions. ~300 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/libnfc-nci                    # NFC NCI parser. ~50 MB
git clone --depth=1 -b android-16.0.0_r4 \
    https://android.googlesource.com/platform/external/wpa_supplicant_8              # Wi-Fi supplicant. ~200 MB
```

**Estimated total: ~14 GB**, comfortably inside the 10-30 GB budget. Drop Tier 5 to land closer to 12 GB; add `kernel/devices/google/zuma` + `kernel/google-modules/gpu` rebuilt for `android-gs-shusky-6.1-android16` if you care about Pixel 8 Pro specifically (~200 MB total extra).

**For Pixel 8 / 8 Pro coverage** (zuma, shusky), substitute `android-gs-shusky-6.1-android16` for the manifest branch in every Tier-1 clone. For Pixel 8a use `android-gs-akita-6.1-android16`. For Pixel 9 Pro Fold use `android-gs-comet-...`, Pixel 9a use `android-gs-tegu-...`. The `kernel/google-modules/*` repos are shared across these branches with branch-specific tips — re-cloning per branch is cheap (most are <200 MB).

**Justification order recap:**
1. Vendor kernel modules (Tier 1) — Pixel-unique, low LoC density of recent reviewers, every recent Pixel-specific bulletin entry maps here.
2. GKI common kernel — broader audience but pKVM/f2fs/tls have repeatedly yielded Critical EoP.
3. Native codec parsers — Stagefright lineage, untrusted-media surface, RCE potential.
4. Mainline modules — Play-updatable, fast patch cycles, frequent EoPs (MediaProvider especially).
5. Support repos — read these to follow ioctl/binder calls, not as primary hunting ground.

---

## 10. Caveats / closed-source gaps

Ships on a Pixel, NOT in any public Google git repo:

| Component | Why it's closed | Practical implication |
|---|---|---|
| Samsung Shannon modem firmware (Pixel 8/9; Pixel 10 uses Samsung modem too) | Samsung proprietary, distributed as opaque blob | Modem RCEs (CVE-2026-0114 / 0120 / 0122 etc.) are not source-auditable; binary diff vs the [factory image](https://developers.google.com/android/images) ↔ [drivers](https://developers.google.com/android/drivers) page. |
| Titan M2 secure-element firmware | Closed Google firmware | StrongBox bugs (CVE-2025-48651) are blackbox-only. |
| Imagination PowerVR DDK (Pixel 10 GPU) | Imagination proprietary | Pixel 10 GPU CVEs (CVE-2025-10865 etc.) — only kernel-side headers in GrapheneOS prebuilts give visibility. |
| Bootloader (LK / abl) | Closed Google fork of LK | RCE-in-bootloader (CVE-2026-0124) not auditable; recover via image dumps. |
| GMS / Google Play Services | Closed Google app suite | Routinely contains privileged IPC surface — not in AOSP. |
| Closed HAL implementations (camera HAL3, fingerprint, sensors) | Per-vendor blobs | HIDL/AIDL **definitions** in `platform/hardware/interfaces` are open; the implementation behind the HAL is not. |
| `vendor.img` / `vendor_dlkm.img` partitions | Per-build closed binaries | Pull from factory images and analyze with Ghidra; not from source. |
| Mali userspace driver (`libGLES_mali.so`, Vulkan ICD) | ARM proprietary blob | Only kernel-side `mali_kbase` is public; userspace half lives in vendor partition. |
| AOC firmware blob | Closed Google firmware | Open-source bits are only the kernel driver + IPC. |

Also worth flagging:
- **Pixel 10 kernel manifest is not yet public** at `android.googlesource.com/kernel/manifest` (no `android-gs-laguna-*` branches as of 2026-05-22). Recheck monthly. Until it lands, treat the Pixel 10 vendor kernel as a closed-source gap — only GKI (`kernel/common` `android16-6.6`) is visible.
- **Mainline Linux laguna patches** have been posted by Google to `linux-next` / `lkml.org`. These give some structural visibility before the manifest publishes.
- **`platform/external/libwebp` does NOT exist on android.googlesource.com** (verified 404). Pull libwebp from `chromium.googlesource.com/webm/libwebp` instead. Same code lands via Soong external-import.

---

### Appendix: branch references at compile time

Live on `android.googlesource.com/kernel/manifest` (verified by `git ls-remote`, 2026-05-22):
- `android-gs-shusky-6.1-android16` (head `e33231175e22…`)
- `android-gs-akita-6.1-android16` (head `03613e807e23…`)
- `android-gs-caimito-6.1-android16` (head `cdef6011c864…`)
- `android-gs-comet-6.1-android16` (head `59f8f9fd1ba9…`)
- `android-gs-tegu-6.1-android16` (head `893fbfd2192b…`)

Live on `android.googlesource.com/kernel/common`:
- `android14-6.1` (head `b07bd82734…`) — current Pixel 8/9 GKI
- `android16-6.6` — Pixel 10 GKI

Live on `android.googlesource.com/platform/manifest`:
- `android-16.0.0_r4` — latest tagged AOSP at fetch time

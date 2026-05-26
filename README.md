# android-hunting-kit

Source snapshot + methodology for memory-corruption bug hunting on currently-shipping Pixel phones (Pixel 8 / 8a / 8 Pro / 9 / 9a / 9 Pro / 9 Pro XL / 9 Pro Fold).

**This is a frozen snapshot — not a live mirror.** The authoritative source is `android.googlesource.com`. Re-run `clone_pixel.sh` to refresh from upstream.

## What's in here

```
.
├── README.md                            this file
├── CLONE_GUIDE.md                       step-by-step walkthrough
├── PIXEL_TARGETS.md                     full repo map + CVE cross-reference
├── clone_pixel.sh                       script that reproduces the source tree from android.googlesource.com
├── tier1-vendor-kernel/                 Pixel-specific kernel drivers — highest LPE yield
│   ├── gpu/                             Mali kbase + Pixel mali_pixel shim
│   ├── gchips/                          Samsung MFC video codec
│   ├── aoc/                             Always-On Compute
│   ├── edgetpu-rio/                     EdgeTPU ML accelerator
│   ├── wlan-bcm4398/                    Broadcom DHD WLAN
│   ├── bt-broadcom/                     Bluetooth controller
│   ├── nfc/                             NFC kernel driver
│   ├── trusty-kmod/                     Trusty TEE IPC
│   ├── soc-zumapro/                     Tensor G4 SoC tree
│   └── board-caimito/                   Pixel 9 Pro board overlay
├── tier2-gki/
│   └── common/                          GKI Linux kernel (android14-6.1)
├── tier3-parsers/                       Stagefright-class RCE territory
│   ├── frameworks-av/                   MediaCodec, NuPlayer
│   ├── libavc/                          H.264 decoder
│   ├── libhevc/                         H.265 decoder
│   ├── libvpx/                          VP8/VP9
│   ├── libgav1/                         AV1 (Google)
│   ├── libdav1d/                        AV1 (VideoLAN)
│   ├── libmpeg2/                        MPEG-2
│   └── sonivox/                         MIDI/SMF
├── tier4-mainline/                      Play-updatable APEX modules
│   ├── Bluetooth/                       Gabeldorsche/Floss BT stack
│   ├── Media/                           MediaProvider
│   ├── Wifi/                            Wi-Fi framework
│   └── NeuralNetworks/                  NNAPI
└── tier5-support/                       Cross-reference repos
    ├── system-core/                     init, adbd, libcutils
    ├── hardware-interfaces/             HAL definitions
    ├── libnfc-nci/                      NFC NCI parser
    └── wpa_supplicant_8/                Wi-Fi supplicant
```

## Source provenance

Every directory under `tier*/` is an unmodified snapshot of one repo on `android.googlesource.com`:

| Tier | Branch | Notes |
|---|---|---|
| 1 | `android-gs-caimito-6.1-android16` | Pixel 9 Pro vendor kernel |
| 2 | `android14-6.1` | GKI common kernel |
| 3 | `android-16.0.0_r4` | AOSP userspace |
| 4 | `android-16.0.0_r4` | Mainline modules |
| 5 | `android-16.0.0_r4` (libnfc-nci on `main`) | Support repos |

To regenerate from authoritative source instead of cloning this snapshot:

```bash
bash clone_pixel.sh
```

`DEVICE=pixel8 bash clone_pixel.sh` for the Pixel 8 family. See `CLONE_GUIDE.md` §3 for all device branches.

## Licenses

All cloned code retains its original license. The vast majority is **GPL-2.0** (kernel + drivers) or **Apache-2.0** (AOSP userspace). License headers are intact in every source file. This snapshot does not add, remove, or modify any license.

## Quickstart for hunting

```bash
git clone https://github.com/chrispyspearbit/android-hunting-kit
cd android-hunting-kit/tier1-vendor-kernel/gpu/mali_kbase
ls
```

Then read `CLONE_GUIDE.md` §11 — "Suggested first session (60–90 min)" — for a calibrated starting walkthrough.

## Why this repo exists

A single `git clone` reproduces the exact source tree we are hunting on, on any machine. Faster than running `clone_pixel.sh` against `android.googlesource.com` on a slow link; same content.

## When to refresh

The Android Security Bulletin lands the first Monday of each month. After each bulletin:

```bash
bash clone_pixel.sh    # pulls latest tip of each branch from googlesource
# optionally re-snapshot into this repo
```

This snapshot does **not** auto-update.

# Ubuntu Touch device repo — Google Pixel Fold (felix)

Halium 16 / Ubuntu Touch 24.04-2.x adaptation for the Google Pixel Fold (`felix`, Tensor G2 / GS201), on the Android 16 vendor.

> **Status:** 🚧 work in progress — kernel build not tested yet, no flashable images.

Project notes, device analysis and progress log: [sandrrei/ubuntu-touch-pixel-fold](https://github.com/sandrrei/ubuntu-touch-pixel-fold).

## Base

This repo is modelled on UBports' Pixel 9 port ([`google-zumapro`](https://gitlab.com/ubports/porting/community-ports/android16/google-pixel-9/google-zumapro)) and builds the same way:

- kernel: UBports `kernel-android-common`, branch `android14-6.1-halium` (GKI 6.1);
- device and module trees: UBports' `kernel-google-gs-6.1-devices` and `kernel-google-gs-6.1-google-modules` (`halium-16.0`), which already include `google/gs201` and `google/felix`;
- build tools: `halium-generic-adaptation-build-tools`, branch `personal/notkit/build-kleaf-modules`.

felix-specific values:

- defconfigs `gs201_defconfig` + `felix_defconfig`;
- `BCMDHD=4389`;
- the GS201 DTBs and felix DTBOs;
- UFS controller `14700000.ufs`, earlycon `0x10A00000`;
- `vendor_kernel_boot` module list taken from the stock Android 16 image.

## Requirements on the device

- Android 16 factory image `CP1A.260505.005` flashed (vendor, firmware) without touching the bootloader or radio. The Android 17 bootloader stays.
- Unlocked bootloader.

## Build

```bash
./build.sh -b workdir
```

## Support

This port is a personal, unpaid project built in my spare time on my own device. If it is useful to you, you can support the work:

[![Donate using Liberapay](https://liberapay.com/assets/widgets/donate.svg)](https://liberapay.com/sandrrei/donate)

## Credits

UBports and the Pixel 9 port maintainers, whose kernel trees, patches and build tools this port relies on.

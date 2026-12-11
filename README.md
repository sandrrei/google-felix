# Ubuntu Touch device repo — Google Pixel Fold (felix)

> **Note:** This port is developed with the help of an AI assistant (Claude).
> All changes are tested by me on my own Pixel Fold before they are published.

Halium 16 / Ubuntu Touch 24.04-2.x adaptation for the Google Pixel Fold (`felix`, Tensor G2 / GS201), on the Android 16 vendor.

> **Status:** 🚧 work in progress — builds and boots Ubuntu Touch 24.04 to the Lomiri UI, with SSH over USB. Lomiri uses one panel at a time (inner when open, cover when closed) and switches live on fold/unfold, upright on both. Speaker and microphone work; calls, SMS and LTE mobile data work. No public images. Flashing steps: [docs/08-first-boot.md](https://github.com/sandrrei/ubuntu-touch-pixel-fold/blob/main/docs/08-first-boot.md).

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
./build/prepare-fake-ota.sh out/device_felix.tar.xz ota
./build/system-image-from-ota.sh ota/ubuntu_command out
```

## felix-specific changes

- `kernel/felix-halium.config`: RNDIS USB gadget, needed by usb-moded and the initrd telnet.
- `overlay/system/etc/usb-moded/90-device-specific-config.ini`: default to `developer_mode` (GKI has no `f_mtp`).
- `overlay/system/etc/udev/rules.d/99-felix-touch.rules`: inner touch (`fst2`) rotation.
- `overlay/system/etc/systemd/logind.conf.d/50-felix.conf`: power key and fold (lid) are left to the session.
- Two built-in panels, one at a time:
  - `overlay/system/usr/lib/aarch64-linux-gnu/libqt5mir1server.so.1`: qtmir (`ubports/24.04-2.x`, commit `59ab057`) with [patches 0001–0008](https://github.com/sandrrei/ubuntu-touch-pixel-fold/tree/main/tools/qtmir-build/patches): one panel at a time, orientation, live fold switching, logging of display configuration errors, a new screen starts in the sensor's orientation, the panel that comes into use is switched on only once the shell has drawn on it (no ghost frame), and a fold switch that left the compositor stopped (black screen) is re-applied. With `QTMIR_FOLDABLE_PANELS=1`, only the panel picked by the Hall sensor is used, so Lomiri sees one screen and runs the normal phone/tablet shell with the on-screen keyboard. **Temporary:** a qtmir package upgrade overwrites it; it will move to a proper package.
  - `overlay/system/etc/environment`: `QTMIR_FOLDABLE_PANELS=1`, `QTMIR_INNER_SENSOR_ROTATION=270` (the inner panel scans out in portrait while the accelerometer reference is the landscape-held device) and `QTMIR_COVER_SENSOR_MIRROR=1` (the cover faces away from that reference, so left and right are swapped). Both need `0002-native-orientation.patch`.
  - Boot logo: `overlay/system/usr/bin/lomiri-system-compositor-spinner` (wrapper: panel in use, `SPINNER_LOGO_GU=26`, `SPINNER_LOGO_BREATHE=0.04`), `overlay/system/usr/libexec/felix/lomiri-system-compositor-spinner.real` (spinner built with [this patch](https://github.com/sandrrei/ubuntu-touch-pixel-fold/tree/main/tools/lsc-spinner)) and `overlay/system/usr/share/felix/boot-logo.png` (Yumi, the UBports robot, with "Pixel Fold"). **Temporary:** a lomiri-system-compositor upgrade overwrites the spinner.
  - `overlay/system/usr/libexec/lxc-android-config/device-hacks`: no longer waits for `bcmdhd*/idauth_enable` (from the Pixel 9a overlay; the felix driver `bcmdhd4389` has no such parameter, and the wait held lightdm back 5.5 s on every boot).
  - `overlay/system/usr/share/repowerd/device-configs/config-felix.xml`: auto-brightness curve for the under-display light sensors (cover sensor when folded, inner sensor when open, chosen by sensorfw). Values are panel backlight units: `config_screenBrightnessSettingMaximum` is 3584, the panels' `max_brightness` (with 4095 repowerd scaled the curve down and the top only reached 3137). Outdoor shade (~1000–3000 lux) is bright, the maximum is reached from ~6000 lux and `felix-brightness-sync` then turns on the high brightness mode (from 3500). Getting darker waits 4 s, getting brighter 1 s. Apply changes with a reboot: restarting repowerd left its light sensor in a bad state (brightness went the wrong way).
  - `overlay/system/etc/UPower/UPower.conf`: `IgnoreLid=true`. UPower reported the Hall sensor as a laptop lid, and repowerd then switched the display off on "lid closed" (and refused to switch it on), exactly when the cover panel should light up.
  - `overlay/system/usr/share/halium-overlay/vendor/etc/init/hw/init.felix.rc`: the vendor's `init.felix.rc` with `hall_sensor/enable 1` instead of `0` (the stock file switches the Hall sensor off `on init`, after udev switched it on).
  - `overlay/system/etc/udev/rules.d/99-felix-hall.rules`: Hall sensor `enable=1` at boot, and write access for the session (group `android_input`) to the Hall `enable`, both panels' `bl_power`, panel1 `brightness` and the touchscreens' `inhibited`, used by qtmir to switch the unused panel off.
  - `overlay/system/etc/environment` also sets `QTMIR_FOLD_ENABLE_PATH`, `QTMIR_*_PANEL_POWER`, `QTMIR_*_TOUCH_NAME`, `QTMIR_FOLD_SWITCH_COMMAND` (restart the keyboard after a switch) and `QTMIR_BRIGHTNESS_SOURCE` / `QTMIR_COVER_BRIGHTNESS` (repowerd only drives panel0).
  - `overlay/system/etc/environment` also sets `QTMIR_PANEL_ON_FRAMES=2` (switch the new panel on after the shell has drawn 2 frames on it), `QTMIR_PANEL_ON_DELAY_MS=1500` (fallback when no frame comes) and `QTMIR_FOLD_SETTLE_MS=300` (time qtmir lets the hinge settle; 100 ms froze the system compositor in tests). `QTMIR_FOLD_CHECK_MS` (default 4000, 0 = off): how long after a fold switch qtmir checks that the compositor runs again.
  - `overlay/system/usr/libexec/felix/felix-panel-power` + `felix-panel-power.service`: keeps only the panel in use powered through the system compositor's D-Bus API. On a fold/unfold it switches the panel that comes into use on (`TurnOn`) with its backlight off, so the compositor's old frame is never shown; qtmir switches the backlight on (fallback after `FELIX_PANEL_DARK_MS`, 3000 ms). The other panel goes off 5 s later.
  - `overlay/system/usr/share/lomiri/OrientedShell.qml`, `ShellScreen.qml`, `Rotation/RotationStates.qml`: Lomiri with [lomiri-shell 0002](https://github.com/sandrrei/ubuntu-touch-pixel-fold/blob/main/tools/lomiri-shell/0002-shell-start-a-new-screen-in-the-right-orientation.patch): the shell of a new panel starts in the sensor's orientation without an animation, stays hidden until that orientation is applied, and no shell is built for the panel going away. **Temporary:** a Lomiri package upgrade overwrites them.
  - `overlay/system/etc/default/lsc-wrapper.d/60-felix.conf`: `MIR_SERVER_DISPLAY_CONFIG=sidebyside` for the system compositor only, so the unused panel stays dark instead of cloning the active one.

- Audio (PulseAudio with `pulseaudio-modules-droid`, which loads the vendor HIDL audio HAL in-process):
  - `overlay/system/usr/share/halium-overlay/vendor/etc/audio_policy_configuration.xml`: the vendor file adapted to the module (built for API 30 / Android 11): `AUDIO_OUTPUT_FLAG_SPATIALIZER` replaced by `DIRECT`, the Bluetooth module include disabled, the BLE device ports and their routes removed (the module skips the unknown BLE devices but the routes still point at them, and it crashes on the NULL sink), and a `PCM_16_BIT` profile added to `primary output` and `deep buffer` (their only profile is `PCM_FLOAT`, which the module ignores, so the speaker output could not be opened).
  - `overlay/system/etc/systemd/user/pulseaudio.service.d/hybris.conf`: `LD_PRELOAD=libtls-padding.so` and `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=4096`, as `lsc-wrapper` does for the compositor. Without them the Bionic TLS of the vendor libraries corrupts PulseAudio.
  - `overlay/system/usr/libexec/felix/felix-headset-jack.py` + `felix-headset-jack.service` + `99-felix-audio.rules`: a `uinput` device with the headset switches, always "unplugged". The Pixel Fold has no 3.5 mm jack, so jack detection found no input device and `module-droid-card` aborted while cleaning up.
- `overlay/system/usr/lib/aarch64-linux-gnu/libgbinder-radio.so.1.6.6`: upstream 1.6.6 with [Steffen Deusch's patch](https://github.com/sandrrei/ubuntu-touch-pixel-fold/blob/main/tools/gbinder-radio/0001-accept-non-standard-indication-types.patch) from the Pixel 9a port. The Samsung RIL sends radio indications with non-standard `type` values, which the stock library drops, so ofono never saw network or data-registration changes: stuck on EDGE, no mobile data after a call. **Temporary:** a package upgrade overwrites it.
- Display cutouts (rounded corners, cover punch-hole) per panel:
  - `overlay/system/etc/deviceinfo/devices/felix.yaml`: `DisplayCutoutsCollapsed` / `DisplayCutoutsExpanded` as one comma-separated string (`"x y w h,x y w h"`). This `libdeviceinfo` (0.2.4) cannot read YAML lists, and Lomiri only loads its cutout-aware panel when `DeviceInfo::contains("DisplayCutoutsCollapsed")` is true. Never leave a backup copy (e.g. `felix.yaml.bak`) in `/etc/deviceinfo/devices/`: libdeviceinfo picks a device file by its top-level `felix:` key, not by file name, and may read the backup.
  - `overlay/system/usr/libexec/felix/felix-cutouts` + `felix-cutouts.service`: writes the active panel's cutouts to `/run/felix-deviceinfo/felix.yaml` at boot (Hall sensor `SW_LID`), and after every fold switch (`felix-fold-switch`, run by qtmir) asks Lomiri to re-read it (`com.lomiri.Shell.Debugging.ReloadDeviceInfo`). `overlay/system/etc/environment` points Lomiri to it with `DEVICEINFO_DEVICE_PATH=/run/felix-deviceinfo`.
- `overlay/system/etc/sysctl.d/99-mali-stream-name-pid.conf`: `kernel.pid_max = 65535` (systemd raises it to 4194304). The Mali blob needs 5-digit pids to name its sync timeline (a 6-digit pid kills the camera HAL), and Waydroid's 32-bit zygote aborts on any pid above 65535 (`32-bit pthread_mutex_t only supports pids <= 65535`): `system_server` then fails `boot_completed` and Android reboots in a loop.
- `overlay/system/usr/libexec/felix/felix-bt-helper` + `felix-bt-helper.service`: Bluetooth workarounds.
  - Firmware recovery: turning Bluetooth off blocks the `nitrous_bluetooth` rfkill, which cuts power to the BCM chip; after the unblock the chip has no firmware (HCI Reset times out, -110) and the adapter stays off. If the adapter is still unpowered 3 s after an unblock, or bluetoothd logs `Failed to set mode` on a power-on, it restarts `bluebinder` (the HAL reloads `BCM.hcd`) and powers the adapter on. A lock, a 30 s cooldown and at most 3 attempts in a row avoid a restart loop (the Android HAL toggles the same rfkill while starting).
  - Car audio: some head units connect Handsfree first, open A2DP and close it again, leaving no audio sink. When a device offering `Audio Sink` connects, the A2DP profile is (re)connected after 5 s.
- Phone call audio in Bluetooth car kits and headsets (HFP). On Tensor Pixels the call audio goes from the modem through the audio DSP (AoC) to the Bluetooth chip over PCM; three things the Android Bluetooth stack does were missing, so the car got no audio at all (the car's call screen worked):
  - `overlay/system/usr/sbin/bluebinder`: bluebinder 1.0.20 with `tools/bluebinder/0001-felix-sco-pcm-data-path.patch` from ubuntu-touch-pixel-fold. BlueZ opens the voice link with HCI_Enhanced_Setup_Synchronous_Connection and the HCI data path (`0x00`); nobody sends SCO data over HCI on Halium (PulseAudio uses the fake SCO sink), so the chip sent nothing. bluebinder rewrites the input/output data path to PCM (`0x01`), as Android does, and logs `Enhanced Setup Synchronous Connection: data path in 0x00 out 0x00 -> 0x01`. `BLUEBINDER_SCO_DATA_PATH` selects another value (0 turns it off). **Temporary:** a package upgrade overwrites it.
  - `overlay/system/usr/libexec/felix/felix-call-audio` + `felix-call-audio.service`: follows ofono calls. On the first call, if a Bluetooth device with the handsfree profile is connected, it sets the AoC mixer control `BT Mode` to `SCO` with 8 kHz (CVSD) **before** the audio HAL opens the voice route (otherwise the AoC refuses it for the whole call: `SinkBT: Mode has not been configured!`, `BT SCO Mics (0 ms processed)`), and switches the Bluetooth card to `handsfree_head_unit` (nobody did, so no SCO link was opened). When the last call ends it restores the card's profile. If something plays in Waydroid when a call starts (Android Auto media, a radio app), it is paused (Android Auto may already pause it when the car takes the audio for the call) and resumed after the call once mobile data is back: Android apps do not know about Ubuntu Touch calls, and without VoLTE calls fall back to 2G (`NETWORK_UPDATE: ... RAT_GSM` in the audio HAL log), where mobile data is suspended during the call, so an internet radio stream is lost and stays in `CONNECTING`. `FELIX_CALL_BT_MODE=ESCO` (16 kHz) for wideband (mSBC) headsets. Tested with the AC8227L car radio (CVSD only).
- `overlay/system/usr/libexec/bluetooth/obexd`: obexd from BlueZ 5.85 with `tools/obexd/0001-obexd-phonebook-ebook-set-err-on-success.patch` from ubuntu-touch-pixel-fold. Car kits could list the contacts over PBAP but not download them: `phonebook_pull()` in `phonebook-ebook.c` does not set the error code on success, so obexd read an uninitialised value and answered `open(/telecom/pb.vcf): Unknown error ...`, `Internal Server Error`. Tested with the AC8227L radio: contacts appear in its phone app. **Temporary:** a bluez package upgrade overwrites it.
- `overlay/system/usr/libexec/felix/felix-indicator-network-kick` + user unit `felix-indicator-network-kick.service`: at some boots the mobile data icon was missing from the panel although data worked; `lomiri-indicator-network` had started before ofono had the modems ready ("Waiting for modem to be ready") and a restart brought the icon back. After boot it waits until a `ril_*` connection is up (at most 3 min) and restarts the indicator once.
- `overlay/system/usr/libexec/felix/felix-data-watchdog` + `felix-data-watchdog.service`: the network can end the data session (ofonod: "Clearing active context") while NetworkManager keeps the `ril_*` connection "activated" with a dead `rmnet0` route. On Wi-Fi nothing shows; on the car's Android Auto Wi-Fi (no internet) nothing resolved until a reboot. The watchdog follows ofonod's log and checks once a minute that ofono's internet context is active whenever NetworkManager says `ril_*` is connected; if not, it takes the connection down and up again (at most once every 2 min).
- `felix-waydroid-power`: does nothing on screen on/off while wireless Android Auto runs (`felix-aa-headunit` active). Putting Android to sleep and into deep Doze, and waking it again, while it projected cut the car's audio for a moment each time a notification lit the screen.
- `overlay/system/usr/libexec/felix/felix-aa-wireless` + `felix-aa-wireless.service`: wireless Android Auto to a car head unit, with Android Auto running in Waydroid (tested with an AC8227L radio running ZLink5). It waits for a connected Bluetooth device that publishes the Android Auto wireless UUID (`4de17a00-52cb-11e6-bdf4-0800200c9a66`), connects to it by RFCOMM and answers the head unit's handshake (`WifiVersionRequest` → `WifiStartRequest` → `WifiInfoRequest`/`Response`), joins the head unit's Wi-Fi on wlan0 with `nmcli` (`ipv4.never-default`, so mobile data stays the default route), then relays the head unit's TCP stream to Android Auto's developer head unit server in Waydroid (`192.168.240.112:5277`, `DeveloperHeadUnitNetworkService`, started by the script when needed). On stop it closes the session and leaves the head unit Wi-Fi. Android Auto itself (18.2, arm64) is installed by hand in Waydroid; after a session that ended badly the radio may refuse new connections until ZLink5 is reopened. `--debug` logs the raw handshake, which includes the head unit's Wi-Fi key.
- `overlay/system/usr/libexec/felix/felix-waydroid-camera-follow` + `felix-waydroid-camera-follow.service`: the camera follows the screen between Ubuntu Touch and Waydroid. The Pixel camera provider takes one camera service at a time: with Halium's `camera_service` (Ubuntu Touch apps) attached, Waydroid's `cameraserver` deadlocked (`CameraService may be deadlocked`, Waydroid restarted by the system_server watchdog). Each switch stops one side, restarts the provider (`vendor.camera-provider-2-7-google`) and starts the other, then sends the fold state to the new side. Camera to Ubuntu Touch while an Ubuntu Touch camera app runs (`lomiri-app-watch` Started/Resumed; prefixes in `~/.config/felix/ut-camera-apps`), back to Waydroid when that app is closed (Stopped: a Paused app is only SIGSTOPped and keeps the camera open), to Ubuntu Touch when Waydroid is not running or the service stops. An Android camera app open during a switch keeps a frozen image: reopen it. Requires the Waydroid image built with the libbinder host thread-pool patch (callbacks from the host camera provider over `/dev/host_binder`), see the waydroid-a16 felix patches.
- `felix-fold-camera` (fold state for the front logical camera): reports the state to whichever camera service runs (Halium `camera_service` or Waydroid's `cameraserver`); `service call` on a missing service waits forever and those calls piled up.
- `overlay/system/usr/libexec/felix/felix-usb-reconnect` + `felix-usb-reconnect.service`: at boot usb-moded starts in `developer_mode` (RNDIS only, PID 0004) before adbd is ready, and the selected `rndis_adb` mode was only applied after replugging the cable. 40 s after boot this applies the selected mode (`get_config`) when it differs: `rndis_adb` with Developer Mode on (adb, PID 0005), `rndis` with it off (which also stops the boot default's rescue SSH on USB). It switches directly: going through `charging_only`, or leaving `developer_mode` while Lomiri was still starting, closed the Lomiri session. If the host still has not enumerated the gadget a few seconds later (UDC `not attached` with power present), it falls back to USB 2 (`force_speed` `high-speed` on the dwc3 glue): with the cable plugged in during boot the USB 3 link stayed dead until a replug (no event at all on the host), while a gadget toggle limited to high speed enumerated at once; going back to `super-speed-plus` failed again.
- `overlay/system/usr/lib/systemd/user/maliit-server.service.d/felix-restart.conf`: keep retrying the on-screen keyboard server when it starts before Lomiri (after a lightdm restart).

Known issue: `lomiri-system-compositor` aborts at roughly every second boot with `corrupted double-linked list` (glibc heap corruption; the failing `free()` is called from `libGLES_mali.so`). This has happened since the first boot; neither Steffen Deusch's Mali TLS `libhybris-common` (Pixel 9a port), preloading `libhybris-common.so.1`, nor a 64 KB `glibc.rtld.optional_static_tls` changed the rate. After an abort the Android `vendor.hwcomposer-3` service is left in a bad state (still `running`) and every new compositor dies with signal 11, which used to give a black screen. `overlay/system/etc/default/lsc-wrapper.d/60-felix.conf` now restarts the hwcomposer before any compositor start after the first one in a boot, so the session comes back on the first retry, a few seconds later. By hand:

```bash
sudo systemctl stop lightdm; sudo setprop ctl.restart vendor.hwcomposer-3; sleep 4
sudo systemctl reset-failed lightdm; sudo systemctl start lightdm
```

## Support

This port is a personal, unpaid project built in my spare time on my own device. If it is useful to you, you can support the work:

[![Donate using Liberapay](https://liberapay.com/assets/widgets/donate.svg)](https://liberapay.com/sandrrei/donate)

## Credits

UBports and the Pixel 9 port maintainers, whose kernel trees, patches and build tools this port relies on. The `overlay/`, `ramdisk-overlay/` and `ramdisk-recovery-overlay/` trees started as a copy of `google-zumapro` (Apache License 2.0, see [LICENSE](LICENSE)). They were adapted to felix:
- second-stage module list from stock Android 16;
- `bcmdhd4389`;
- `14700000.ufs` recovery fstab;
- felix USB gadget HAL override;
- no `modem_ml_svc_sit`;
- felix device info.

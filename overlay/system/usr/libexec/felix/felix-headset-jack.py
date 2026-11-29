#!/usr/bin/env python3
# felix: virtual headset-jack switch for pulseaudio-modules-droid.
# The Pixel Fold has no 3.5 mm jack, so no input device reports
# SW_HEADPHONE_INSERT. module-droid-card then fails jack detection and
# aborts (bug in pa_droid_extevdev_free). This creates a uinput device
# with the headset switches, always reporting "unplugged".
import fcntl, os, struct, signal, time

UI_SET_EVBIT = 0x40045564
UI_SET_SWBIT = 0x4004556d
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502
EV_SYN, EV_SW = 0, 5
SW_HEADPHONE_INSERT, SW_MICROPHONE_INSERT, SW_LINEOUT_INSERT = 2, 4, 6

fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
fcntl.ioctl(fd, UI_SET_EVBIT, EV_SYN)
fcntl.ioctl(fd, UI_SET_EVBIT, EV_SW)
for sw in (SW_HEADPHONE_INSERT, SW_MICROPHONE_INSERT, SW_LINEOUT_INSERT):
    fcntl.ioctl(fd, UI_SET_SWBIT, sw)
# struct uinput_user_dev: name[80], input_id (4 x u16), ff_effects_max, abs arrays
dev = struct.pack("80sHHHHi", b"felix-headset-jack", 0x06, 0x18d1, 0x0001, 1, 0)
dev += b"\0" * (4 * 64 * 4)
os.write(fd, dev)
fcntl.ioctl(fd, UI_DEV_CREATE)

def stop(*_):
    fcntl.ioctl(fd, UI_DEV_DESTROY)
    os.close(fd)
    raise SystemExit(0)

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)
while True:
    time.sleep(3600)

#!/bin/bash
# Is everything in the overlay that git does not hold? Run by build.sh: the image of
# 2026-12-29 was built without things that only the test phone had.
cd "$(dirname "$0")/overlay/system" || exit 1
bad=0
need() { [ -e "$1" ] || { echo "MISSING $1"; echo "        bring it with: $2"; bad=1; }; }
need usr/share/felix/linauto-ut/VERSION "ubuntu-touch-pixel-fold/tools/linauto-image/import.py"
need usr/libexec/felix/vowifi/swu_emulator.py "ubuntu-touch-pixel-fold/tools/felix-vowifi/build.sh --overlay"
need usr/libexec/felix/vowifi/vendor "ubuntu-touch-pixel-fold/tools/felix-vowifi/build.sh --overlay"
need usr/share/felix/waydroid-magisk "make-payload.sh"
# what a unit starts has to be in the overlay
for u in etc/systemd/system/*.service usr/lib/systemd/user/*.service; do
    for x in $(grep -hoE '^Exec[A-Za-z]*=[-+!@:]*/usr/(bin|libexec/felix)/felix[^ ]*' "$u" | sed -E 's/^[^=]*=[-+!@:]*//'); do
        [ -e ".$x" ] || { echo "MISSING $x, started by $u"; bad=1; }
    done
done
[ $bad = 0 ] && echo "overlay: complete" || { echo "Not built. To build without it: SKIP_CHECK=1 ./build.sh ..."; exit 1; }

#!/bin/bash
set -xe

[ -d build ] || git clone -b "${BUILD_TOOLS_BRANCH:-personal/notkit/build-kleaf-modules}" \
    https://gitlab.com/ubports/porting/community-ports/halium-generic-adaptation-build-tools.git build

# The build tools copy overlay/ with `cp -a`, so working-tree modes (0600/0700
# from umask 077, scp or editors) end up in the rootfs and can lock the phablet
# user out of system dirs such as /usr/lib/aarch64-linux-gnu. Normalise first:
# dirs 0755, files 0644, executables 0755 (build tools still set prop.halium 0600).
chmod -R u+rwX,go+rX,go-w overlay ramdisk-overlay ramdisk-recovery-overlay 2>/dev/null || true

[ -n "$SKIP_CHECK" ] || ./check-overlay.sh

./build/build.sh "$@"

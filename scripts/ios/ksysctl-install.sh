#!/bin/sh
# Build scripts/ios/ksysctl.c for the phone and install it as /usr/sbin/sysctl. Run on the Mac:
#   sh scripts/ios/ksysctl-install.sh PHONE_IP
set -eu
H=${1:?phone address}
here=$(cd "$(dirname "$0")/../.." && pwd)
W=$(mktemp -d /tmp/ksysctl.XXXXXX)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=17.0 -isysroot "$SDK" -O2 -Wall "$here/scripts/ios/ksysctl.c" -o "$W/sysctl"
codesign -f -s - "$W/sysctl"
python3 "${LOWER_MACHO:-$here/../relish-shim/tools/pac/lower-macho.py}" "$W/sysctl"
codesign --verify --strict "$W/sysctl"
ssh -o HostName=$H guac 'cat > /usr/sbin/sysctl.new && chmod 755 /usr/sbin/sysctl.new && mv /usr/sbin/sysctl.new /usr/sbin/sysctl && sysctl kern.ostype hw.ncpu' < "$W/sysctl"

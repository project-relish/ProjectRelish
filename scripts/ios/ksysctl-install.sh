#!/bin/sh
# Build tools/ksysctl.c for the phone and install it as /usr/sbin/sysctl. Run on the Mac in the repo folder.
set -eu
cd "$(dirname "$0")/.."
W=$(mktemp -d /tmp/ksysctl.XXXXXX)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$SDK" -O2 -Wall tools/ksysctl.c -o "$W/sysctl"
codesign -f -s - "$W/sysctl"
python3 tools/pac/lower-macho.py "$W/sysctl"
ssh -o HostName=192.168.0.69 guac 'cat > /usr/sbin/sysctl && chmod 755 /usr/sbin/sysctl && sysctl kern.ostype hw.ncpu' < "$W/sysctl"

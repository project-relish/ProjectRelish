#!/bin/sh
# Frame-rate test over SSH, no reboot: installs /var/local/kdmesg (reads the kernel message buffer) if missing,
# gives a 25 s window to swipe/scroll, then prints the framebuffer's 5 s frame counts (SWEET FB: 5s lines).
# Run on the Mac in the repo folder:  sh tools/fps-test.sh
set -eu
cd "$(dirname "$0")/.."
H="-o HostName=192.168.0.69 guac"
if ! ssh $H '[ -x /var/local/kdmesg ]' 2>/dev/null; then
	W=$(mktemp -d /tmp/kdmesg.XXXXXX)
	SDK=$(xcrun --sdk iphoneos --show-sdk-path)
	xcrun --sdk iphoneos clang -arch arm64e -mios-version-min=16.0 -isysroot "$SDK" -O2 tools/kdmesg.c -o "$W/kdmesg"
	codesign -f -s - "$W/kdmesg"
	python3 tools/pac/lower-macho.py "$W/kdmesg"
	ssh $H 'cat > /var/local/kdmesg && chmod 755 /var/local/kdmesg' < "$W/kdmesg"
	echo "installed /var/local/kdmesg"
fi
ssh $H '/var/local/kdmesg | grep -c . ; echo "GO: swipe home pages for 12 s, then fling Settings"; sleep 25; echo STOP; /var/local/kdmesg | grep -e "SWEET FB.*Hz" -e "SWEET FB: 5s: [0-9]* swaps" -e "SWEET FB: 5s: vsyncs" | tail -14'

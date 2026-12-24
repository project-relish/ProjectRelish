#!/usr/bin/env python3
"""Venus decode test: turn the kernel's first decoded picture (kern.sweet_venus_step=5 writes
/var/tmp/venus-frame0.nv12) into a PPM that Preview opens. No packages needed.

  python3 nv12-to-ppm.py venus-frame0.nv12 WIDTH HEIGHT STRIDE SCANLINES out.ppm

WIDTH HEIGHT STRIDE SCANLINES are in kern.sweet_venus_state's "first picture" line.
Layout: STRIDE x SCANLINES luma, then interleaved CbCr rows of STRIDE bytes (NV12, BT.601 limited range).
"""
import sys

def main():
    if len(sys.argv) != 7:
        sys.exit(__doc__)
    src, w, h, st, sc, out = sys.argv[1], *map(int, sys.argv[2:6]), sys.argv[6]
    d = open(src, "rb").read()
    need = st * sc + st * ((h + 1) // 2)
    if len(d) < need:
        sys.exit(f"{src}: {len(d)} bytes, need {need}")
    clip = bytes(max(0, min(255, v)) for v in range(-512, 768))
    px = bytearray(w * h * 3)
    o = 0
    for y in range(h):
        yr = y * st
        cr = st * sc + (y // 2) * st
        for x in range(w):
            c = (d[yr + x] - 16) * 298
            u = d[cr + (x & ~1)] - 128
            v = d[cr + (x & ~1) + 1] - 128
            px[o] = clip[512 + ((c + 409 * v + 128) >> 8)]
            px[o + 1] = clip[512 + ((c - 100 * u - 208 * v + 128) >> 8)]
            px[o + 2] = clip[512 + ((c + 516 * u + 128) >> 8)]
            o += 3
    with open(out, "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (w, h))
        f.write(px)
    print(f"wrote {out} ({w}x{h})")

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""sensormodule.py FILE.bin            what a Qualcomm camera sensor module file (com.qti.sensormodule.*.bin) says: its lists of writes
sensormodule.py FILE.bin ID [ID..]  those lists as C rows: {register, value, bytes | milliseconds to wait after << 8}

The files are on the phone (Android's /vendor/lib64/camera); they are not in the repo. The start tables of sweet_camhw_imx481.h and
sweet_camhw_s5k3m5.h are the longest list (the init) and the first (the full-size mode) of the Semco modules' files. Checked with the main and
the front camera: the same lists of theirs are exactly what Android was recorded writing.

The format: at 0xa8 the table of symbols and its size, at 0xc0 the data's start. A symbol is 72 bytes: id, name[32], ..., offset (56), size (64).
A "regSetting" is 80-byte writes: words 4 register, 6 count and 8 id of the value, 10 address bytes, 12 value bytes, 16/18 the wait's count and id."""
import struct, sys


class Module:
    def __init__(self, path):
        d = self.d = open(path, 'rb').read()
        q = lambda o: struct.unpack_from('<Q', d, o)[0]
        table, size, self.base = q(0xa8), q(0xb0), q(0xc0)
        self.entries, self.order = {}, []
        for o in range(table, table + size - 71, 72):
            self.entries[q(o)] = (d[o + 8:o + 40].split(b'\0')[0].decode('latin1'), q(o + 56), q(o + 64))
            self.order.append(q(o))

    def words(self, i):
        _, o, n = self.entries[i]
        return struct.unpack_from('<%dI' % (n // 4), self.d, self.base + o)

    def writes(self, i):
        """(register, value, bytes of the value, microseconds to wait after)"""
        w, out = self.words(i), []
        for k in range(0, len(w), 20):
            e = w[k:k + 20]
            wait = self.words(e[18]) if e[16] else ()
            out.append((e[4], self.words(e[8])[0] if e[6] else 0, e[12], wait[0] if wait else 0))
        return out


m = Module(sys.argv[1])
if len(sys.argv) == 2:
    for i in m.order:
        if m.entries[i][0] == 'regSetting':
            w = m.writes(i)
            print('%6d: %4d writes, %s' % (i, len(w), ', '.join('%04x=%x' % x[:2] for x in w[:6]) + (' ...' if len(w) > 6 else '')))
for i in sys.argv[2:]:
    for r, v, n, us in m.writes(int(i)):
        print('\t{0x%04x, 0x%04x, 0x%x},' % (r, v, (us + 999) // 1000 << 8 | n))

#pragma once
enum NXByteOrder { NX_UnknownByteOrder, NX_LittleEndian, NX_BigEndian };
#define OSSwapInt32(x) __builtin_bswap32(x)
#define OSSwapInt64(x) __builtin_bswap64(x)

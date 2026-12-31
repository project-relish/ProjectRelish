#pragma once
#include <mach/machine.h>
#include <architecture/byte_order.h>
typedef struct {
	const char *name;
	cpu_type_t cputype;
	cpu_subtype_t cpusubtype;
	enum NXByteOrder byteorder;
	const char *description;
} NXArchInfo;
static inline const NXArchInfo *
NXGetLocalArchInfo(void)
{
	static const NXArchInfo a = { "arm64", CPU_TYPE_ARM64, CPU_SUBTYPE_ARM64_ALL, NX_LittleEndian, "arm64" };
	return &a;
}

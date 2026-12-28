#pragma once
/* Everything made here is little-endian, and so is the machine: nothing is ever swapped. */
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <mach-o/fat.h>
#if __BYTE_ORDER__ != __ORDER_LITTLE_ENDIAN__
#error little-endian machines only
#endif
#define swap_mach_header(h, o) abort()
#define swap_mach_header_64(h, o) abort()
#define swap_segment_command(h, o) abort()
#define swap_segment_command_64(h, o) abort()
#define swap_section(h, n, o) abort()
#define swap_section_64(h, n, o) abort()
#define swap_symtab_command(h, o) abort()
#define swap_uuid_command(h, o) abort()
#define swap_load_command(h, o) abort()
#define swap_nlist(h, n, o) abort()
#define swap_nlist_64(h, n, o) abort()

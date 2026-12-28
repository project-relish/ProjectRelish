/* Linux only, in front of every source of XNU's build helpers (SETUP/) and mig: the bits of macOS's libc they use. */
#pragma once
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/mman.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

#define __private_extern__ __attribute__((visibility("hidden")))
#define getprogname() program_invocation_short_name
typedef uintptr_t vm_offset_t, vm_address_t;
typedef uintptr_t vm_size_t;
typedef int integer_t;
typedef unsigned int natural_t;

static inline size_t
relish_strlcat(char *d, const char *s, size_t n)
{
	size_t l = strnlen(d, n), k = strlen(s);
	if (l < n) {
		size_t c = k < n - l - 1 ? k : n - l - 1;
		memcpy(d + l, s, c);
		d[l + c] = 0;
	}
	return l + k;
}
#define strlcat relish_strlcat
static inline size_t
relish_strlcpy(char *d, const char *s, size_t n)
{
	size_t k = strlen(s);
	if (n) {
		size_t c = k < n - 1 ? k : n - 1;
		memcpy(d, s, c);
		d[c] = 0;
	}
	return k;
}
#define strlcpy relish_strlcpy

#pragma once
/* the page size of what is written, not of this machine */
#define mach_vm_round_page(x) (((uint64_t)(x) + 0x3fff) & ~(uint64_t)0x3fff)

/* kextsymboltool checks symbol lists by writing to /dev/null, where Linux stays at 0 after a seek and macOS does not */
static inline off_t
relish_lseek(int fd, off_t to, int how)
{
	struct stat s;
	off_t r = lseek(fd, to, how);
	return r == 0 && fstat(fd, &s) == 0 && S_ISCHR(s.st_mode) ? to : r;
}
#define lseek relish_lseek

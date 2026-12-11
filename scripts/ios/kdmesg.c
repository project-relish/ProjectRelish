/* kdmesg: print the kernel message buffer (what dmesg shows), for the phone, which has no dmesg.
 * Needs root. Built and installed by tools/fps-test.sh. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <sys/sysctl.h>
int proc_kmsgbuf(void *buffer, uint32_t buffersize);   /* libproc, in libSystem */
int main(void)
{
	int size = 0;
	size_t len = sizeof(size);
	if (sysctlbyname("kern.msgbuf", &size, &len, NULL, 0) != 0 || size <= 0) size = 1 << 20;
	char *buf = calloc(1, (size_t)size + 1);
	if (!buf) return 1;
	int n = proc_kmsgbuf(buf, (uint32_t)size);
	if (n <= 0) { perror("proc_kmsgbuf"); return 1; }
	fwrite(buf, 1, (size_t)n, stdout);
	return 0;
}

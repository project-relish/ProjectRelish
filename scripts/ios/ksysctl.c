/* ksysctl: minimal sysctl for the phone, which has none. Installed as /usr/sbin/sysctl by tools/ksysctl-install.sh.
 *   sysctl NAME            print (string or integer)
 *   sysctl -n NAME         value only
 *   sysctl -w NAME=VALUE   set (integer if VALUE is a number, else string; NAME= sets an empty string)
 *   sysctl NAME=VALUE      same as -w */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <sys/sysctl.h>

static int show(const char *name, int bare)
{
	/* 2026-12-21: sized from the kernel (kern.sweet_log_prev is 256 KiB; an 8 KiB buffer gave ENOMEM) */
	size_t len = 0;
	if (sysctlbyname(name, NULL, &len, NULL, 0) != 0) { fprintf(stderr, "%s: %s\n", name, strerror(errno)); return 1; }
	len += 4096;
	unsigned char *buf = malloc(len + 1);
	if (!buf || sysctlbyname(name, buf, &len, NULL, 0) != 0) { fprintf(stderr, "%s: %s\n", name, strerror(errno)); return 1; }
	buf[len] = 0;
	if (len > 4096) {	/* a log: as it is */
		fwrite(buf, 1, len, stdout);
		if (buf[len - 1] != '\n') printf("\n");
		free(buf);
		return 0;
	}
	int text = len > 0;
	for (size_t i = 0; i < len; i++)
		if (buf[i] == 0 ? i != len - 1 : (buf[i] < 0x20 && buf[i] != '\n' && buf[i] != '\t')) { text = 0; break; }
	if (!bare) printf("%s: ", name);
	if (text) printf("%s\n", (char *)buf);
	else if (len == 4) printf("%d\n", *(int *)buf);
	else if (len == 8) printf("%lld\n", *(long long *)buf);
	else if (len == 0) printf("\n");
	else { for (size_t i = 0; i < len; i++) printf("%02x", buf[i]); printf("\n"); }
	return 0;
}

static int set(char *arg)
{
	char *eq = strchr(arg, '=');
	*eq = 0;
	const char *name = arg, *val = eq + 1;
	char *end;
	long long n = strtoll(val, &end, 0);
	int rc;
	if (*val && *end == 0) {
		int i = (int)n;
		rc = sysctlbyname(name, NULL, NULL, &i, sizeof(i));
		if (rc != 0 && errno == EINVAL) rc = sysctlbyname(name, NULL, NULL, &n, sizeof(n));
	} else {
		rc = sysctlbyname(name, NULL, NULL, (void *)val, strlen(val) + 1);
	}
	if (rc != 0) { fprintf(stderr, "%s: %s\n", name, strerror(errno)); return 1; }
	return show(name, 0);
}

int main(int argc, char **argv)
{
	int bare = 0, rc = 0;
	for (int i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "-n")) { bare = 1; continue; }
		if (!strcmp(argv[i], "-w")) continue;
		rc |= strchr(argv[i], '=') ? set(argv[i]) : show(argv[i], bare);
	}
	return rc;
}

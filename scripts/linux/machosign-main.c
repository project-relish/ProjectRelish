/* machosign IN OUT IDENTIFIER ENTITLEMENTS|- [Info.plist]: relish-userland's ios/settings/machosign.c from the command line, for bin/codesign. MIT. */
#include <stdio.h>
#include <stdlib.h>
#include "machosign.h"

static uint8_t *rd(const char *p, size_t *n)
{
	FILE *f = fopen(p, "rb");
	long l;
	if (!f || fseek(f, 0, SEEK_END) || (l = ftell(f)) < 0) { perror(p); exit(1); }
	rewind(f);
	uint8_t *b = malloc((size_t)l + 1);
	if (!b || fread(b, 1, (size_t)l, f) != (size_t)l) { perror(p); exit(1); }
	fclose(f);
	*n = (size_t)l;
	return b;
}

int main(int c, char **v)
{
	size_t n, xn = 0, in = 0;
	uint64_t on = 0;
	uint8_t *o = NULL;
	if (c < 5) { fprintf(stderr, "machosign IN OUT IDENTIFIER ENTITLEMENTS|- [Info.plist]\n"); return 2; }
	const uint8_t *d = rd(v[1], &n), *x = v[4][0] == '-' && !v[4][1] ? NULL : rd(v[4], &xn), *i = c > 5 ? rd(v[5], &in) : NULL;
	const char *e = macho_sign(d, n, v[3], (const char *)x, xn, i, in, NULL, 0, &o, &on);
	if (e) { fprintf(stderr, "%s: not signed: %s\n", v[1], e); return 1; }
	FILE *f = fopen(v[2], "wb");
	if (!f || fwrite(o, 1, on, f) != on || fclose(f)) { perror(v[2]); return 1; }
	return 0;
}

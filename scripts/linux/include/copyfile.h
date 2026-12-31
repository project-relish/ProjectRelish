#pragma once
#define COPYFILE_DATA 8
static inline int
fcopyfile(int from, int to, void *state, unsigned flags)
{
	char b[65536];
	ssize_t n;
	while ((n = read(from, b, sizeof(b))) > 0) {
		for (ssize_t o = 0, w; o < n; o += w) {
			if ((w = write(to, b + o, (size_t)(n - o))) < 0) {
				return -1;
			}
		}
	}
	return n < 0 ? -1 : 0;
}

/* installfile is only ever given octal modes */
static inline void *
setmode(const char *s)
{
	char *e;
	mode_t *m = malloc(sizeof(*m));         /* the caller frees it */
	*m = (mode_t)strtol(s, &e, 8);
	return *s && !*e ? m : NULL;
}
static inline mode_t
getmode(const void *set, mode_t old)
{
	(void)old;
	return *(const mode_t *)set;
}

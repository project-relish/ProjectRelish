#pragma once
static inline void
uuid_generate(unsigned char *u)
{
	int f = open("/dev/urandom", O_RDONLY);
	if (f < 0 || read(f, u, 16) != 16) {
		abort();
	}
	close(f);
	u[6] = (u[6] & 0x0f) | 0x40;
	u[8] = (u[8] & 0x3f) | 0x80;
}

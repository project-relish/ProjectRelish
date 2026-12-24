/*
 * venus-uc-test: decodes a raw H.264 or HEVC (Annex B) file through the kernel's SweetVenus user client (relish35),
 * the path the VideoToolbox plug-in uses. Writes the first picture to /var/tmp/venus-uc-frame0.nv12 and prints its
 * size (for tools/venus/nv12-to-ppm.py), the pictures decoded, the time and the copy cost per picture.
 *   venus-uc-test [file.264|file.265]      (default /var/tmp/venus-test.264; .265/.hevc: HEVC)
 * relish38: if FILE.crc exists (one CRC32 per line, hex, of each picture's visible luma in display order: made with
 * ffmpeg by scripts/ios/venus-clips.sh), every picture is checked against it.
 * Build: scripts/ios/venus-uc-test-build.sh. The message layout is kernel bsd/dev/sweet_venus_abi.h (ios-redfin, MIT).
 */
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

/* IOKit, declared here (the iPhoneOS SDK may not ship IOKitLib.h) */
typedef mach_port_t io_object_t;
typedef io_object_t io_service_t;
typedef io_object_t io_connect_t;
extern CFMutableDictionaryRef IOServiceMatching(const char *name);
extern io_service_t IOServiceGetMatchingService(mach_port_t mainPort, CFDictionaryRef matching);
extern kern_return_t IOServiceOpen(io_service_t service, task_port_t owningTask, uint32_t type, io_connect_t *connect);
extern kern_return_t IOServiceClose(io_connect_t connect);
extern kern_return_t IOObjectRelease(io_object_t object);
extern kern_return_t IOConnectCallMethod(mach_port_t connection, uint32_t selector, const uint64_t *input,
    uint32_t inputCnt, const void *inputStruct, size_t inputStructCnt, uint64_t *output, uint32_t *outputCnt,
    void *outputStruct, size_t *outputStructCnt);

#define SV_MAGIC 0x444e4556u
enum { MSG_OPEN = 1, MSG_FRAME = 2, MSG_DECODED = 3, MSG_EOS = 4, MSG_EOS_DONE = 5, MSG_CLOSE = 6, MSG_ERROR = 7 };
struct msg {
	uint32_t magic;
	uint16_t type, version;
	uint32_t len;
	int32_t status;
	uint64_t pts;
	uint32_t flags;
	uint32_t codec, width, height;
	uint32_t stride, scanlines, crop_x, crop_y;
	uint32_t filled, pic_type, seq, frames;
	uint32_t fbd_w, fbd_h, fbd_x, fbd_y;
	uint32_t copy_us, surface;
};
struct info {
	uint32_t abi_version, kernel_active, hw_up, pc_down, fault, sess_state, sess_enc, sess_hevc, clients,
	    sessions_total, pc_count, frames_total;
	int32_t last_err;
	uint32_t width, height, rsvd;
};
_Static_assert(sizeof(struct msg) == 96, "msg");
_Static_assert(sizeof(struct info) == 64, "info");

static io_connect_t conn;
static uint8_t *pic;
static const size_t pic_cap = 64u << 20;
static unsigned got, copy_us_total, crc_ok, crc_bad, nref;
static uint32_t *ref;
static int done_eos, saved, hevc;

static double
now_ms(void)
{
	static mach_timebase_info_data_t tb;
	if (!tb.denom) {
		mach_timebase_info(&tb);
	}
	return (double)mach_absolute_time() * tb.numer / tb.denom / 1e6;
}

static kern_return_t
sv_send(uint16_t type, uint64_t pts, const uint8_t *p, uint32_t len)
{
	struct msg m = { .magic = SV_MAGIC, .type = type, .version = 3, .len = len, .pts = pts, .codec = hevc ? 2u : 1u };
	uint64_t in[3] = { (uint64_t)(uintptr_t)p, len, 2000 };
	return IOConnectCallMethod(conn, 0, in, 3, &m, sizeof(m), NULL, NULL, NULL, NULL);
}

/* one message (0), or 1 when none came within timeout_ms */
static int
recv1(uint32_t timeout_ms, struct msg *m)
{
	uint64_t in[3] = { (uint64_t)(uintptr_t)pic, pic_cap, timeout_ms }, out[1] = { 0 };
	uint32_t outn = 1;
	size_t sz = sizeof(*m);
	kern_return_t kr = IOConnectCallMethod(conn, 1, in, 3, NULL, 0, out, &outn, m, &sz);
	if (kr == (kern_return_t)0xe00002d6) {           /* kIOReturnTimeout */
		return 1;
	}
	if (kr) {
		fprintf(stderr, "RECV failed: %#x\n", kr);
		exit(1);
	}
	if (sz == 0) {
		fprintf(stderr, "RECV: picture needs %llu bytes\n", (unsigned long long)out[0]);
		exit(1);
	}
	return 0;
}

static void
handle(const struct msg *m)
{
	if (m->type == MSG_DECODED) {
		if (!saved) {
			FILE *f = fopen("/var/tmp/venus-uc-frame0.nv12", "wb");
			if (f) {
				fwrite(pic, 1, m->len, f);
				fclose(f);
			}
			saved = 1;
			printf("first picture: %ux%u stride %u scanlines %u (%u bytes, copy %u us) -> /var/tmp/venus-uc-frame0.nv12\n",
			    m->width, m->height, m->stride, m->scanlines, m->len, m->copy_us);
		}
		if (ref && m->len) {
			uLong c = crc32(0L, Z_NULL, 0);
			const uint8_t *y = pic + (size_t)m->crop_y * m->stride + m->crop_x;
			for (uint32_t r = 0; r < m->height; r++) {
				c = crc32(c, y + (size_t)r * m->stride, m->width);
			}
			if (got < nref && (uint32_t)c == ref[got]) {
				crc_ok++;
			} else {
				if (crc_bad < 5) {
					printf("picture %u: luma crc32 %08x, expected %08x\n", got, (uint32_t)c, got < nref ? ref[got] : 0);
				}
				crc_bad++;
			}
		}
		got++;
		copy_us_total += m->copy_us;
	} else if (m->type == MSG_EOS_DONE) {
		done_eos = 1;
	} else if (m->type == MSG_ERROR) {
		fprintf(stderr, "decode error %#x\n", m->status);
		exit(1);
	} else {
		printf("reply type %u status %d\n", m->type, m->status);
	}
}

/* next access unit in an Annex B stream (same split as the kernel's step-5 test) */
static int
next_au(const uint8_t *s, size_t len, size_t pos, size_t *a, size_t *b)
{
	size_t i = pos;
	while (i + 3 <= len && !(s[i] == 0 && s[i + 1] == 0 && s[i + 2] == 1)) {
		i++;
	}
	if (i + 3 > len) {
		return 0;
	}
	*a = i > 0 && s[i - 1] == 0 ? i - 1 : i;
	int vcl_seen = 0;
	for (size_t j = i; j + 3 <= len; j++) {
		if (s[j] == 0 && s[j + 1] == 0 && s[j + 2] == 1 && j + 3 < len) {
			int t, vcl, first, boundary;
			if (hevc) {	/* type in bits 1..6; VCL 0..31; first_slice_segment_in_pic_flag after the 2-byte header */
				t = (s[j + 3] >> 1) & 0x3f;
				vcl = t < 32;
				first = vcl && j + 5 < len && (s[j + 5] & 0x80);
				boundary = (t >= 32 && t <= 35) || t == 39 || first;	/* VPS SPS PPS AUD, prefix SEI */
			} else {
				t = s[j + 3] & 0x1f;
				vcl = t == 1 || t == 5;
				first = vcl && j + 4 < len && (s[j + 4] & 0x80);
				boundary = t == 9 || t == 7 || t == 8 || t == 6 || first;
			}
			if (vcl_seen && boundary) {
				*b = s[j - 1] == 0 ? j - 1 : j;
				return 1;
			}
			vcl_seen |= vcl;
			j += 2;
		}
	}
	*b = len;
	return 1;
}

int
main(int argc, char **argv)
{
	const char *path = argc > 1 ? argv[1] : "/var/tmp/venus-test.264";
	size_t pl = strlen(path);
	hevc = (pl > 4 && !strcmp(path + pl - 4, ".265")) || (pl > 5 && !strcmp(path + pl - 5, ".hevc"));
	char crcp[1024];
	snprintf(crcp, sizeof(crcp), "%s.crc", path);
	FILE *cf = fopen(crcp, "r");
	if (cf) {
		unsigned cap = 0;
		char line[64];
		while (fgets(line, sizeof(line), cf)) {
			if (nref == cap) {
				cap = cap ? cap * 2 : 256;
				ref = realloc(ref, cap * sizeof(*ref));
			}
			ref[nref++] = (uint32_t)strtoul(line, NULL, 16);
		}
		fclose(cf);
		printf("%s: %u reference CRCs\n", crcp, nref);
	}
	FILE *f = fopen(path, "rb");
	if (!f) {
		perror(path);
		return 1;
	}
	fseek(f, 0, SEEK_END);
	size_t len = (size_t)ftell(f);
	fseek(f, 0, SEEK_SET);
	uint8_t *s = malloc(len);
	if (!s || fread(s, 1, len, f) != len) {
		fprintf(stderr, "%s: read failed\n", path);
		return 1;
	}
	fclose(f);
	pic = malloc(pic_cap);
	io_service_t svc = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("SweetVenus"));
	if (!svc) {
		fprintf(stderr, "no SweetVenus service (kernel older than relish35?)\n");
		return 1;
	}
	kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
	IOObjectRelease(svc);
	if (kr) {
		fprintf(stderr, "IOServiceOpen: %#x (busy: another client or a sysctl step owns it)\n", kr);
		return 1;
	}
	struct info inf;
	size_t isz = sizeof(inf);
	if (IOConnectCallMethod(conn, 3, NULL, 0, NULL, 0, NULL, NULL, &inf, &isz) == 0) {
		printf("SweetVenus ABI %u, codec %s, sessions so far %u\n", inf.abi_version, inf.hw_up ? "up" : "off",
		    inf.sessions_total);
	}
	struct msg m;
	double t0 = now_ms();
	if ((kr = sv_send(MSG_OPEN, 0, NULL, 0))) {
		fprintf(stderr, "OPEN failed: %#x\n", kr);
		return 1;
	}
	if (recv1(5000, &m) || m.type != MSG_OPEN || m.status) {
		fprintf(stderr, "no OPEN reply (status %d)\n", m.status);
		return 1;
	}
	double t1 = now_ms();
	printf("codec powered up in %.0f ms\n", t1 - t0);
	size_t pos = 0, a, b;
	unsigned aus = 0;
	while (next_au(s, len, pos, &a, &b)) {
		if ((kr = sv_send(MSG_FRAME, aus, s + a, (uint32_t)(b - a)))) {
			fprintf(stderr, "FRAME %u (%zu bytes) failed: %#x\n", aus, b - a, kr);
			return 1;
		}
		aus++;
		pos = b;
		while (recv1(0, &m) == 0) {
			handle(&m);
		}
	}
	if ((kr = sv_send(MSG_EOS, 0, NULL, 0))) {
		fprintf(stderr, "EOS failed: %#x\n", kr);
		return 1;
	}
	while (!done_eos) {
		if (recv1(3000, &m)) {
			fprintf(stderr, "no EOS_DONE after 3 s (%u pictures)\n", got);
			break;
		}
		handle(&m);
	}
	double t2 = now_ms();
	printf("%s: decoded %u pictures from %u access units in %.0f ms (%.1f fps), copy-out %.0f us per picture\n",
	    hevc ? "HEVC" : "H.264", got, aus, t2 - t1, got * 1000.0 / (t2 - t1), got ? (double)copy_us_total / got : 0.0);
	if (ref) {
		printf("CRC check: %u of %u pictures match ffmpeg%s\n", crc_ok, got, crc_ok == got && got == nref ? " (all)" : "");
	}
	sv_send(MSG_CLOSE, 0, NULL, 0);
	if (recv1(2000, &m) == 0) {
		handle(&m);
	}
	IOServiceClose(conn);
	return got ? 0 : 1;
}

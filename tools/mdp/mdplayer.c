/*
 * mdplayer: a video picture on its own display pipe (VIG3), from userland over /dev/pmem (boot-arg sweetpmem=1, root).
 * Step one of scanning video out as a hardware layer instead of SweetFramebuffer.cpp's per-pixel CPU compose
 * (sweet_fb_draw_nv12). Re-runnable without a reboot; everything it changes it puts back, also on Ctrl-C.
 *
 * The panel (hotdogg, scanprobe): CTL0, LM0 + LM1 (720 columns each), VIG0 -> LM0 and VIG1 -> LM1 at stage field 5,
 * border colour below. VIG3 is staged on both mixers (SM8150 "source split": one pipe, one rectangle across both), so
 * VIG2 stays with the writeback scaler (sweet_mdpwb.c). It reads NV12, converts (BT.709 video range) and scales.
 * One pipe for the whole 1440 width needs ~404 Mpixel/s at 90 Hz: over the 345 MHz MDP clock, under 460.
 *
 *   mdplayer probe   read only: the path, the blend stages, VIG3, the MDP clock
 *   mdplayer test    1: over the UI at the current clock; 2: over the UI at 460 MHz; 3: under the UI at 460 MHz, seen
 *                    through a hole cut in the UI's two buffers. Each ~6 s, with the refresh and underrun counts
 *
 * The test picture (1280x720 NV12) goes to 0x9c800000: in the splash region (below 4 GiB, so the display reads it with
 * or without the kernel's SMMU bank), past the 6 MB the first page-flip buffer uses while the pipes scale it.
 * Register layout: Linux drivers/gpu/drm/msm/disp/dpu1 and downstream sde; VIG values as sweet_mdpwb.c. MIT.
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

struct pmem_rpmh { char res[16]; uint32_t n, offset[4], value[4]; };
#define PMEM_RPMH   _IOW('P', 5, struct pmem_rpmh)

#define MDSS        0x0ae00000ull
#define TOP         (MDSS + 0x1000)
#define INTR_STATUS (TOP + 0x014)
#define INTR_CLEAR  (TOP + 0x018)
#define INTR_UR1    (1u << 26)              /* INTF1 underrun */
#define CLK_VIG3    (TOP + 0x2c4)           /* bit 0: forced on */
#define CTL0        (MDSS + 0x2000)
#define VIG0        (MDSS + 0x5000)
#define VIG1        (MDSS + 0x7000)
#define VIG3        (MDSS + 0xb000)
#define LM0         (MDSS + 0x45000)
#define LM1         (MDSS + 0x46000)
#define INTF1_LINE  (MDSS + 0x6b800 + 0x2b0)
#define VBIF        0x0aeb0000ull
#define DISPCC      0x0af00000ull
#define MDP_RCG     (DISPCC + 0x20c8)
#define UI_BUF0     0x9c000000ull
#define UI_BUF1     0x9d200000ull
#define PIC_PA      0x9c800000ull
#define VW          1280u
#define VH          720u
#define PANEL_W     1440u
#define PANEL_H     3120u
#define FLUSH_ALL   ((1u << 17) | (1u << 18) | (1u << 7) | (1u << 6) | 3u)   /* CTL, VIG3, LM1, LM0, VIG1, VIG0 */
#define UI_STAGE    5u                      /* the UI's field value in CTL_LAYER (stage 3) */
static const uint32_t blend_off[] = { 0x20, 0x38, 0x50, 0x68, 0x80, 0x98 };    /* stage 0.. */
#define BLEND(field) blend_off[(field) - 2]

static int fd = -1;
static volatile sig_atomic_t stop;
static void on_sig(int s) { (void)s; stop = 1; }

static uint32_t rd(uint64_t pa)
{
	uint32_t v = 0xdeadbeef;
	if (pread(fd, &v, 4, (off_t)pa) != 4)
		fprintf(stderr, "read %#llx: %s\n", (unsigned long long)pa, strerror(errno));
	return v;
}
static void wr(uint64_t pa, uint32_t v)
{
	if (pwrite(fd, &v, 4, (off_t)pa) != 4)
		fprintf(stderr, "write %#llx: %s\n", (unsigned long long)pa, strerror(errno));
}
static uint64_t now_us(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (uint64_t)t.tv_sec * 1000000u + (uint64_t)t.tv_nsec / 1000u;
}

/* refreshes a second (wraps of the panel's line counter) and whether INTF1 underran, over ms */
static double watch(unsigned ms, unsigned *underruns)
{
	uint32_t last = rd(INTF1_LINE) & 0xffff;
	unsigned wraps = 0, ur = 0;
	uint64_t t0 = now_us(), first = 0, end = 0;
	wr(INTR_CLEAR, INTR_UR1);
	while (now_us() - t0 < (uint64_t)ms * 1000u && !stop) {
		uint32_t l = rd(INTF1_LINE) & 0xffff;
		if (l + 200 < last) {
			end = now_us();
			if (!wraps++)
				first = end;
			if (rd(INTR_STATUS) & INTR_UR1) {
				ur++;
				wr(INTR_CLEAR, INTR_UR1);
			}
		}
		last = l;
	}
	if (underruns)
		*underruns = ur;
	return wraps > 1 ? (wraps - 1) * 1e6 / (double)(end - first) : 0;
}

/* CTL0 FLUSH is shared with the kernel's page flips (it writes 3): ours goes in when nothing is pending */
static int flush(void)
{
	for (int t = 0; t < 5; t++) {
		uint64_t t0 = now_us();
		while (rd(CTL0 + 0x18) != 0 && now_us() - t0 < 100000)
			usleep(200);
		wr(CTL0 + 0x18, FLUSH_ALL);
		if ((rd(CTL0 + 0x18) & (1u << 18)) == 0 && t == 0)
			usleep(1000);
		t0 = now_us();
		while ((rd(CTL0 + 0x18) & FLUSH_ALL) != 0 && now_us() - t0 < 100000)
			usleep(200);
		if ((rd(CTL0 + 0x18) & FLUSH_ALL) == 0)
			return 0;
	}
	printf("  FLUSH not taken: %08x\n", rd(CTL0 + 0x18));
	return 1;
}

static unsigned mdp_mhz(void)
{
	uint32_t cfg = rd(MDP_RCG + 4), src = (cfg >> 8) & 7, hid = cfg & 0x1f;
	double p0 = (rd(DISPCC + 4) & 0xffff) * 19.2 + (rd(DISPCC + 8) & 0xffff) / 65536.0 * 19.2;
	double p1 = (rd(DISPCC + 0x1004) & 0xffff) * 19.2 + (rd(DISPCC + 0x1008) & 0xffff) / 65536.0 * 19.2;
	double in = src == 0 ? 19.2 : src == 1 ? p0 : src == 4 ? p1 : 0;
	return (unsigned)(in / (hid ? (hid + 1) / 2.0 : 1) + 0.5);
}

/* mmcx.lvl's level index for a corner (command DB in memory, as sweet_rpmh.c sweet_cmd_db_aux); -1: not found */
static int mmcx_level(unsigned corner)
{
	uint32_t db = rd(0x0c3f000c), hdr[36];
	if ((db & 3) || db < 0x80000000u || rd(db + 4) != 0x0c0330dbu)
		return -1;
	for (unsigned i = 0; i < 36; i++)
		hdr[i] = rd(db + 4 * i);
	const uint8_t *b = (const uint8_t *)hdr;
#define H16(o) ((unsigned)(b[o] | (b[(o) + 1] << 8)))
	for (unsigned s = 0; s < 8; s++) {
		unsigned h = 8 + 16 * s, n = H16(h + 6);
		if (!H16(h))
			break;
		uint32_t ents = db + 144 + H16(h + 2), aux = db + 144 + H16(h + 4);
		for (unsigned j = 0; j < n && j < 512; j++) {
			uint32_t e = ents + 24 * j;
			if (rd(e) != 0x78636d6du || rd(e + 4) != 0x6c766c2eu)   /* "mmcx" ".lvl" */
				continue;
			uint32_t w = rd(e + 20), len = (w & 0xffff) / 2, at = aux + (w >> 16);
			printf("  mmcx.lvl levels:");
			int want = -1;
			for (unsigned k = 0; k < len && k < 16; k++) {
				uint32_t a = at + 2 * k, v = (rd(a & ~3u) >> (8 * (a & 3))) & 0xffff;
				printf(" %u", v);
				if (want < 0 && v >= corner)
					want = (int)k;
			}
			printf(" -> index %d for %u\n", want, corner);
			return want;
		}
	}
	return -1;
}

static int mdp_clock_cfg(uint32_t cfg)
{
	wr(MDP_RCG + 4, cfg);
	wr(MDP_RCG, rd(MDP_RCG) | 1u);
	uint64_t t0 = now_us();
	while ((rd(MDP_RCG) & 1u) && now_us() - t0 < 20000)
		usleep(50);
	return (rd(MDP_RCG) & 1u) != 0;
}

/* 460 MHz: PLL0 1380 / 3, with the MMCX rail at NOM (256) first */
static int clock_460(void)
{
	uint32_t cfg = rd(MDP_RCG + 4), pll = rd(DISPCC + 4) & 0xffff;
	if (((cfg >> 8) & 7) != 1 || pll != 0x47) {
		printf("  the MDP clock is not on PLL0 at 1380 MHz (cfg %08x, L %#x): left alone\n", cfg, pll);
		return 1;
	}
	int hl = mmcx_level(256);
	if (hl < 0) {
		printf("  mmcx.lvl not found in the command DB: clock left alone\n");
		return 1;
	}
	struct pmem_rpmh v = { "mmcx.lvl", 1, { 0 }, { (uint32_t)hl } };
	int e = -1;
	for (int t = 0; t < 20 && (e = ioctl(fd, PMEM_RPMH, &v)) != 0 && errno == EBUSY; t++)
		usleep(1000);
	if (e) {
		printf("  MMCX vote refused (%s): clock left alone\n", strerror(errno));
		return 1;
	}
	usleep(2000);
	if (mdp_clock_cfg((cfg & ~0x1fu) | 5u))
		printf("  the clock change did not latch\n");
	printf("  MDP clock %u MHz\n", mdp_mhz());
	return mdp_mhz() < 440;
}

static void probe(void)
{
	printf("CTL0 LAYER %08x %08x EXT %08x %08x FLUSH %08x TOP %08x INTF_ACTIVE %08x\n", rd(CTL0), rd(CTL0 + 4), rd(CTL0 + 0x40),
	    rd(CTL0 + 0x44), rd(CTL0 + 0x18), rd(CTL0 + 0x14), rd(CTL0 + 0xf4));
	for (int m = 0; m < 2; m++) {
		uint64_t lm = m ? LM1 : LM0;
		printf("LM%d OP %08x OUT %08x BORDER %08x %08x stages:", m, rd(lm), rd(lm + 4), rd(lm + 8), rd(lm + 0x10));
		for (unsigned i = 0; i < 5; i++)
			printf(" [%u] %08x %08x", i, rd(lm + blend_off[i]), rd(lm + blend_off[i] + 4));
		printf("\n");
	}
	static const uint64_t p[3] = { VIG0, VIG1, VIG3 };
	static const char *const pn[3] = { "VIG0", "VIG1", "VIG3" };
	static const unsigned r[] = { 0x00, 0x04, 0x08, 0x0c, 0x10, 0x14, 0x24, 0x30, 0x34, 0x38, 0x4c, 0x54, 0x60, 0x64, 0x6c,
	    0x74, 0x78, 0x170, 0xa00, 0xa04 };
	for (int i = 0; i < 3; i++) {
		if (p[i] == VIG3 && !(rd(CLK_VIG3) & 1u)) {
			printf("VIG3: clock not forced on: not read\n");       /* an unclocked block can hang the bus */
			continue;
		}
		printf("%s", pn[i]);
		for (unsigned k = 0; k < sizeof(r) / sizeof(r[0]); k++)
			printf(" %03x:%08x", r[k], rd(p[i] + r[k]));
		printf("\n");
	}
	printf("clk VIG3 %08x; VBIF read limits %08x %08x %08x %08x; INTR %08x; MDP %u MHz (cfg %08x)\n", rd(CLK_VIG3),
	    rd(VBIF + 0xb0), rd(VBIF + 0xb4), rd(VBIF + 0xb8), rd(VBIF + 0xbc), rd(INTR_STATUS), mdp_mhz(), rd(MDP_RCG + 4));
}

/* 1280x720 NV12, BT.709 video range: eight colour bars, a ramp below, a white box that moves with frame */
static uint8_t pic[VW * VH * 3 / 2];
static void picture(unsigned frame)
{
	static const uint8_t bar[8][3] = { { 235, 128, 128 }, { 219, 16, 138 }, { 188, 154, 16 }, { 173, 42, 26 },
	    { 78, 214, 230 }, { 63, 102, 240 }, { 32, 240, 118 }, { 16, 128, 128 } };       /* W Y C G M R B K */
	uint8_t *y = pic, *c = pic + VW * VH;
	for (unsigned j = 0; j < VH; j++)
		for (unsigned i = 0; i < VW; i++) {
			int box = j > 300 && j < 420 && (i + VW - (frame * 40) % VW) % VW < 120;
			y[j * VW + i] = box ? 235 : j < 540 ? bar[i * 8 / VW][0] : (uint8_t)(16 + i * 219 / VW);
			if (!(j & 1) && !(i & 1)) {
				c[j / 2 * VW + i] = box || j >= 540 ? 128 : bar[i * 8 / VW][1];
				c[j / 2 * VW + i + 1] = box || j >= 540 ? 128 : bar[i * 8 / VW][2];
			}
		}
	if (pwrite(fd, pic, sizeof(pic), (off_t)PIC_PA) != (ssize_t)sizeof(pic))
		printf("  picture not written: %s\n", strerror(errno));
}

#define DY 1000u
#define DH 810u
static void vig3_setup(void)
{
	static const uint32_t m[5] = { 0x00000254u, 0x02540395u, 0x1eef1f92u, 0x04390254u, 0 };        /* 709 video */
	static const unsigned same[] = { 0x4c, 0x60, 0x64, 0x6c, 0x74, 0x78 };        /* fetch, danger/safe/creq as VIG0 */
	const uint32_t ssz = (VH << 16) | VW, uvsz = ((VH / 2) << 16) | (VW / 2), dsz = (DH << 16) | PANEL_W;
	const uint64_t v = VIG3, csc = v + 0x1a00, q = v + 0xa00;
	wr(CLK_VIG3, rd(CLK_VIG3) | 1u);
	for (unsigned i = 0; i < sizeof(same) / sizeof(same[0]); i++)
		wr(v + same[i], rd(VIG0 + same[i]));
	wr(v + 0x04, ssz);
	wr(v + 0x00, ssz);
	wr(v + 0x08, 0);
	wr(v + 0x0c, dsz);
	wr(v + 0x10, DY << 16);
	wr(v + 0x14, (uint32_t)PIC_PA);
	wr(v + 0x18, (uint32_t)PIC_PA + VW * VH);
	wr(v + 0x1c, 0);
	wr(v + 0x20, 0);
	wr(v + 0x24, VW | (VW << 16));
	wr(v + 0x28, 0);
	wr(v + 0x30, 0x0192923fu);              /* NV12 */
	wr(v + 0x34, 0x00000201u);
	wr(v + 0x38, 0);
	wr(v + 0x3c, 0);
	wr(v + 0x40, 0);
	wr(v + 0x170, 0);
	for (unsigned k = 0; k < 3; k++) {
		wr(v + 0x100 + 0x10 * k, 0);
		wr(v + 0x104 + 0x10 * k, 0);
		wr(v + 0x108 + 0x10 * k, k == 1 ? uvsz : ssz);
	}
	for (unsigned i = 0; i < 5; i++)
		wr(csc + 4 + 4 * i, m[i]);
	wr(csc + 0x18, (0x40u << 16) | 0x3acu);
	wr(csc + 0x1c, (0x40u << 16) | 0x3c0u);
	wr(csc + 0x20, (0x40u << 16) | 0x3c0u);
	wr(csc + 0x24, 0x3ff);
	wr(csc + 0x28, 0x3ff);
	wr(csc + 0x2c, 0x3ff);
	wr(csc + 0x30, 0xffc0u);
	wr(csc + 0x34, 0xfe00u);
	wr(csc + 0x38, 0xfe00u);
	wr(csc + 0x3c, 0);
	wr(csc + 0x40, 0);
	wr(csc + 0x44, 0);
	wr(csc, 3);
	const uint32_t sx = (uint32_t)(((uint64_t)VW << 21) / PANEL_W), sy = (uint32_t)(((uint64_t)VH << 21) / DH);
	for (unsigned o = 0x90; o <= 0x9c; o += 4)
		wr(q + o, 0);
	wr(q + 0x10, sx);
	wr(q + 0x14, sy);
	wr(q + 0x18, sx / 2);
	wr(q + 0x1c, sy / 2);
	wr(q + 0x20, 0x03040304u);
	wr(q + 0x40, ssz);
	wr(q + 0x44, uvsz);
	wr(q + 0x48, dsz);
	wr(q + 0x04, 1u | (3u << 16) | (1u << 31) | (1u << 12) | (3u << 24));
}

static uint32_t sv_layer[2], sv_blend[2][5][2], sv_clk, sv_vig3;
static int staged;

/* VIG3 on both mixers at a stage field (0: off); under the UI the UI blends by its own alpha (premultiplied) */
static int stage(uint32_t field)
{
	for (int m = 0; m < 2; m++) {
		uint64_t lm = m ? LM1 : LM0;
		const uint32_t ui = BLEND(UI_STAGE);
		if (field) {
			wr(lm + BLEND(field) + 4, 0x00ff0000u);
			wr(lm + BLEND(field), 0x100u);          /* opaque: fg const ff, bg const 0 */
		}
		if (field && field < UI_STAGE) {
			wr(lm + ui + 4, 0x00ff00ffu);
			wr(lm + ui, 0x600u);                    /* fg const ff, bg * (1 - fg alpha) */
		} else {
			wr(lm + ui + 4, sv_blend[m][UI_STAGE - 2][1]);
			wr(lm + ui, sv_blend[m][UI_STAGE - 2][0]);
		}
		wr(CTL0 + 4 * m, (sv_layer[m] & ~(7u << 26)) | (field << 26));
	}
	staged = field != 0;
	return flush();
}

static void restore(void)
{
	if (staged)
		stage(0);
	for (int m = 0; m < 2; m++)
		for (unsigned i = 0; i < 5; i++) {
			wr((m ? LM1 : LM0) + blend_off[i], sv_blend[m][i][0]);
			wr((m ? LM1 : LM0) + blend_off[i] + 4, sv_blend[m][i][1]);
		}
	flush();
	wr(CLK_VIG3, sv_vig3);
	if (rd(MDP_RCG + 4) != sv_clk)
		(void)mdp_clock_cfg(sv_clk);            /* the rail vote stays at NOM: higher than needed, harmless */
}

static int show(const char *what, uint32_t field)
{
	unsigned ur = 0;
	int bad = 0;
	picture(0);
	printf("%s: look now\n", what);
	if (stage(field))
		return 1;
	double hz = 0;
	uint64_t t0 = now_us();
	for (unsigned f = 1; now_us() - t0 < 6000000 && !stop; f++) {
		unsigned u;
		hz = watch(300, &u);
		ur += u;
		picture(f);
	}
	printf("  panel %.1f Hz, refreshes with an underrun %u, FLUSH %08x, MDP %u MHz\n", hz, ur, rd(CTL0 + 0x18), mdp_mhz());
	bad |= stage(0);
	usleep(700000);
	return bad;
}

static int test(void)
{
	uint32_t pitch = rd(VIG0 + 0x24) & 0xffff, size = rd(VIG0), lw = (size & 0xffff) * 2, lh = size >> 16;
	uint32_t a = rd(VIG0 + 0x14);
	if ((sv_layer[0] = rd(CTL0)) != 0x01000005u || (sv_layer[1] = rd(CTL0 + 4)) != 0x01000028u ||
	    (rd(VIG0 + 0x30) & 0x3ffff) != 0x237ffu || !(rd(VIG0 + 0xa04) & 1) || (a != UI_BUF0 && a != UI_BUF1) ||
	    (uint64_t)pitch * lh > PIC_PA - UI_BUF0) {
		printf("the display is not set up as expected (LAYER %08x %08x, VIG0 %08x at %08x, pitch %u, %ux%u): stopping\n",
		    sv_layer[0], sv_layer[1], rd(VIG0 + 0x30), a, pitch, lw, lh);
		return 1;
	}
	double hz = watch(500, NULL);
	printf("before: panel %.1f Hz, UI %ux%u pitch %u\n", hz, lw, lh, pitch);
	if (hz < 20) {
		printf("the panel is not refreshing (screen off?): stopping\n");
		return 1;
	}
	for (int m = 0; m < 2; m++)
		for (unsigned i = 0; i < 5; i++) {
			sv_blend[m][i][0] = rd((m ? LM1 : LM0) + blend_off[i]);
			sv_blend[m][i][1] = rd((m ? LM1 : LM0) + blend_off[i] + 4);
		}
	sv_clk = rd(MDP_RCG + 4);
	sv_vig3 = rd(CLK_VIG3);
	vig3_setup();
	printf("VIG3 set up: SRC %08x at %08x OUT %08x FMT %08x QSEED %08x op %08x QOS %08x\n", rd(VIG3), rd(VIG3 + 0x14),
	    rd(VIG3 + 0x0c), rd(VIG3 + 0x30), rd(VIG3 + 0xa00), rd(VIG3 + 0xa04), rd(VIG3 + 0x6c));
	int bad = show("1: colour bars OVER the screen, clock as it is", UI_STAGE + 1);
	if (!stop) {
		if (clock_460() == 0) {
			bad |= show("2: colour bars OVER the screen, 460 MHz", UI_STAGE + 1);
		} else {
			bad = 1;
		}
	}
	if (!stop) {
		/* the hole: logical rows/columns inside the video's rectangle, both page-flip buffers */
		const uint32_t hx = lw / 8, hw = lw * 3 / 4, hy = (DY + 100) * lh / PANEL_H, hh = (DH - 200) * lh / PANEL_H;
		const size_t row = (size_t)hw * 4;
		uint8_t *save = malloc(row * hh * 2), *zero = calloc(1, row);
		int ok = save && zero;
		for (uint32_t b = 0; b < 2 && ok; b++)
			for (uint32_t y = 0; y < hh && ok; y++)
				ok = pread(fd, save + (b * hh + y) * row, row,
				    (off_t)((b ? UI_BUF1 : UI_BUF0) + (uint64_t)(hy + y) * pitch + hx * 4)) == (ssize_t)row;
		if (!ok) {
			printf("3: the UI's buffers could not be read: skipped\n");
			bad = 1;
		} else {
			unsigned werr = 0;
			if (stage(UI_STAGE - 1) == 0) {
				for (uint32_t b = 0; b < 2; b++)
					for (uint32_t y = 0; y < hh; y++)
						werr += pwrite(fd, zero, row, (off_t)((b ? UI_BUF1 : UI_BUF0) +
						    (uint64_t)(hy + y) * pitch + hx * 4)) != (ssize_t)row;
				bad |= show("3: colour bars UNDER the screen, seen through a hole (do not touch the screen)", UI_STAGE - 1);
			}
			for (uint32_t b = 0; b < 2; b++)
				for (uint32_t y = 0; y < hh; y++)
					werr += pwrite(fd, save + (b * hh + y) * row, row, (off_t)((b ? UI_BUF1 : UI_BUF0) +
					    (uint64_t)(hy + y) * pitch + hx * 4)) != (ssize_t)row;
			if (werr)
				printf("  %u rows not written\n", werr);
		}
		free(save);
		free(zero);
	}
	restore();
	hz = watch(500, NULL);
	printf("after: panel %.1f Hz, LAYER %08x %08x, MDP %u MHz%s\n", hz, rd(CTL0), rd(CTL0 + 4), mdp_mhz(),
	    bad ? "; something was not as expected (above)" : "; all put back");
	return bad;
}

int main(int argc, char **argv)
{
	const char *cmd = argc > 1 ? argv[1] : "";
	fd = open("/dev/pmem", O_RDWR);
	if (fd < 0) {
		fprintf(stderr, "/dev/pmem: %s (boot-arg sweetpmem=1, run as root)\n", strerror(errno));
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	signal(SIGINT, on_sig);
	signal(SIGTERM, on_sig);
	signal(SIGHUP, on_sig);
	signal(SIGPIPE, SIG_IGN);
	if ((rd(MDSS) >> 28) != 5 || (rd(TOP) >> 28) != 5) {
		printf("not the DPU 5.x layout: stopping\n");
		return 1;
	}
	if (!strcmp(cmd, "probe")) {
		probe();
		return 0;
	}
	if (!strcmp(cmd, "test")) {
		probe();
		return test();
	}
	fprintf(stderr, "usage: mdplayer probe|test\n");
	return 2;
}

/*
 * mdpwb: hardware scaling / colour conversion through the display controller's writeback (WB2), from userland over
 * /dev/pmem (boot-arg sweetpmem=1, root). Step one of replacing the CPU M2Scaler stand-in (SweetM2Scaler.cpp).
 * Re-runnable without a reboot: everything it changes it puts back ("off"), and "on" undoes itself on a fault.
 *
 * Why an SMMU bank: the MDP's address registers are 32 bits and its stream (SID 0x800, mask 0x420: hotdogg.dts
 * mdss_mdp iommus) runs through ABL's translation-off bank, so it can only reach physical memory below 4 GiB, while
 * XNU's pages (app surfaces) are in the high bank. "on" gives the stream a translating bank of its own:
 *   IOVA 0x80000000..0xffffffff = PA (1 GiB blocks: the cont-splash scanout buffers at 0x9c000000 and everything else
 *   the display reads stay where they are, so the switch is invisible), IOVA 0x40000000..0x7fffffff = windows (2 MiB
 *   blocks) onto any physical memory, IOVA 0..0x3fffffff unmapped. The SMR(s) ABL left for the stream are pointed at
 *   the new bank (one S2CR write each); the old S2CR values are kept in /var/tmp/mdpwb.state for "off".
 *
 * The writeback path (Linux drivers/gpu/drm/msm/disp/dpu1, downstream sde; offsets from hotdogg.dts, MDSS 0x0ae00000):
 *   VIG2 (0x9000: CSC 10-bit at +0x1a00, QSEED3 at +0xa00) -> LM2 (0x47000) -> PP2 -> WB2 (0x66000, xin 6)
 *   under CTL2 (0x2400, active CTL: WB_ACTIVE bit 2, flush VIG2 | LM2 | CTL | WB, then START), done = MDP INTR bit 4.
 *   The display's own path (CTL0, VIG0/VIG1, LM0/LM1) and the DisplayPort path (CTL1, DMA0) are not touched.
 *
 *   mdpwb probe       read only: SMMU routing of the MDP stream, CTL2, clock controls, VBIF
 *   mdpwb on          the MDP stream onto its own translating bank (identity + windows); checks the panel still
 *                     refreshes and the bank took no fault, else puts it back
 *   mdpwb test        writeback tests (needs on): XRGB copy, NV12 -> XRGB (BT.709 video), NV12 scaled, timings
 *   mdpwb off         the stream back on ABL's bank, bank cleared, tables freed
 *   mdpwb             = on + test (stays on; run "mdpwb off" to undo)
 * Register values for the writeback path follow ios-redfin xnu SweetM2Scaler.cpp / sweet_vmmu.c (MIT, SM7250).
 * Pictures: /var/tmp/mdpwb-*.ppm. MIT.
 */
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

struct pmem_alloc { uint64_t size, align, pa; };
#define PMEM_ALLOC _IOWR('P', 1, struct pmem_alloc)
#define PMEM_FREE  _IOW('P', 2, uint64_t)

#define MDSS        0x0ae00000ull
#define TOP         (MDSS + 0x1000)         /* MDP top: clock controls, interrupts */
#define INTR_EN     (TOP + 0x010)
#define INTR_STATUS (TOP + 0x014)
#define INTR_CLEAR  (TOP + 0x018)
#define INTR_WB2    (1u << 4)
#define CLK_VIG2    (TOP + 0x2bc)           /* bit 0 */
#define CLK_WB2     (TOP + 0x3b8)           /* bit 24 */
#define CTL2        (MDSS + 0x2400)
#define VIG2        (MDSS + 0x9000)
#define CSC         (VIG2 + 0x1a00)
#define QSEED       (VIG2 + 0xa00)
#define LM2         (MDSS + 0x47000)
#define WB2         (MDSS + 0x66000)
#define VBIF        0x0aeb0000ull
#define INTF1_LINE  (MDSS + 0x6b800 + 0x2b0)

#define SMMU        0x15000000ull
#define MDP_SID     0x800u
#define MDP_MASK    0x420u
#define R_SCTLR     0x00001127u             /* as sweet_venus.c */
#define R_TCR       (25u | (1u << 8) | (1u << 10) | (3u << 12) | (1u << 23))
#define R_TCR2      (1u | (1u << 4) | (7u << 15))
#define R_MAIR0     0xf404ff44u
#define R_CBAR      ((1u << 16) | (3u << 8) | (0xfu << 12))
#define R_BLOCK     (1ull | (1ull << 6) | (2ull << 8) | (1ull << 10) | (1ull << 11))   /* NC, rw, SH, AF, nG */
#define WIN_BASE    0x40000000ull
#define STATE       "/var/tmp/mdpwb.state"
#define MAXSLOT     8
#define FSR_FAULT   0xc00001feu             /* MULTI SS UUT ASF TLBLKF TLBMCF EF PF AFF TF; bit 10 reads set with no fault
                                             * (ABL's translation-off CB2 too: hypervisor emulation), as ios-redfin masks */

static int fd = -1;
static uint32_t nsmr, ncb, psize, npage;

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
static void wr64(uint64_t pa, uint64_t v) { wr(pa, (uint32_t)v); wr(pa + 4, (uint32_t)(v >> 32)); }
static int mem_wr(uint64_t pa, const void *b, size_t n) { return pwrite(fd, b, n, (off_t)pa) == (ssize_t)n ? 0 : -1; }
static int mem_rd(uint64_t pa, void *b, size_t n) { return pread(fd, b, n, (off_t)pa) == (ssize_t)n ? 0 : -1; }
static uint64_t now_us(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (uint64_t)t.tv_sec * 1000000u + (uint64_t)t.tv_nsec / 1000u;
}
static void sleep_ms(unsigned ms) { usleep(ms * 1000); }
static uint64_t pm_alloc(uint64_t size, uint64_t align)
{
	struct pmem_alloc a = { size, align, 0 };
	if (ioctl(fd, PMEM_ALLOC, &a) != 0)
		return 0;
	return a.pa;
}
static void pm_free(uint64_t pa) { if (pa) ioctl(fd, PMEM_FREE, &pa); }

/* ------------------------------------------------------------------ SMMU */

static uint64_t cbp(uint32_t cb) { return SMMU + (uint64_t)npage * psize + (uint64_t)cb * psize; }
static uint64_t gr1(void) { return SMMU + psize; }
static int smr_mdp(uint32_t smr)
{
	uint32_t id = smr & 0x7fff, m = (smr >> 16) & 0x7fff;
	return (smr >> 31) && ((id ^ MDP_SID) & ~(m | MDP_MASK) & 0x7fff) == 0;
}
static void smmu_ids(void)
{
	uint32_t id0 = rd(SMMU + 0x20), id1 = rd(SMMU + 0x24);
	nsmr = id0 & 0xff;
	ncb = id1 & 0xff;
	psize = (id1 >> 31) ? 0x10000 : 0x1000;
	npage = 1u << (((id1 >> 28) & 7) + 1);
}
static void gsync(void)
{
	wr(SMMU + 0x70, 0);
	for (int i = 0; i < 1000 && (rd(SMMU + 0x74) & 1); i++)
		sleep_ms(1);
}
static void tlbi(uint32_t cb)
{
	wr(cbp(cb) + 0x610, cb);                /* TLBIASID (ASID = bank) */
	wr(cbp(cb) + 0x7f0, 0);                 /* TLBSYNC */
	for (int i = 0; i < 1000 && (rd(cbp(cb) + 0x7f4) & 1); i++)
		sleep_ms(1);
}
static void smmu_dump(const char *why)
{
	printf("SMMU (%s): sCR0 %08x, %u SMRs, %u banks, sGFSR %08x sGFSYNR0 %08x sGFSYNR1 %08x\n", why, rd(SMMU), nsmr, ncb,
	    rd(SMMU + 0x48), rd(SMMU + 0x50), rd(SMMU + 0x54));
	for (uint32_t i = 0; i < nsmr && i < 128; i++) {
		uint32_t smr = rd(SMMU + 0x800 + 4 * i);
		if (!(smr >> 31))
			continue;
		uint32_t id = smr & 0x7fff;
		if (!smr_mdp(smr) && (id & ~0x620u) != 0x800 && (id & ~0x620u) != 0x801)
			continue;
		uint32_t s2cr = rd(SMMU + 0xc00 + 4 * i), cb = s2cr & 0xff;
		printf("  SMR%-3u %08x S2CR %08x -> CB%u: SCTLR %08x CBAR %08x TTBR0 %08x%08x FSR %08x FAR %08x%08x FSYNR0 %08x\n",
		    i, smr, s2cr, cb, rd(cbp(cb)), rd(gr1() + 4 * cb), rd(cbp(cb) + 0x24), rd(cbp(cb) + 0x20), rd(cbp(cb) + 0x58),
		    rd(cbp(cb) + 0x64), rd(cbp(cb) + 0x60), rd(cbp(cb) + 0x68));
	}
}

struct state {
	int on;
	uint32_t cb, n, slot[MAXSLOT], s2cr[MAXSLOT], created[MAXSLOT];
	uint64_t tables;                        /* L1 at +0, window L2 at +0x1000, identity L2s at +0x2000, +0x3000 */
	uint32_t inplace, old_sctlr, old_tcr, old_tcr2, old_mair;   /* inplace: ABL's bank itself was switched on */
	uint64_t old_ttbr;
};
static int state_load(struct state *s)
{
	memset(s, 0, sizeof(*s));
	FILE *f = fopen(STATE, "r");
	if (!f)
		return -1;
	int ok = fscanf(f, "cb %u tables %llx n %u inplace %u %x %x %x %x %llx", &s->cb, (unsigned long long *)&s->tables,
	    &s->n, &s->inplace, &s->old_sctlr, &s->old_tcr, &s->old_tcr2, &s->old_mair,
	    (unsigned long long *)&s->old_ttbr) == 9 && s->n <= MAXSLOT;
	for (uint32_t i = 0; ok && i < s->n; i++)
		ok = fscanf(f, " slot %u s2cr %x created %u", &s->slot[i], &s->s2cr[i], &s->created[i]) == 3;
	fclose(f);
	s->on = ok;
	return ok ? 0 : -1;
}
static void state_save(const struct state *s)
{
	FILE *f = fopen(STATE, "w");
	if (!f) {
		perror(STATE);
		return;
	}
	fprintf(f, "cb %u tables %llx n %u inplace %u %08x %08x %08x %08x %llx", s->cb, (unsigned long long)s->tables, s->n,
	    s->inplace, s->old_sctlr, s->old_tcr, s->old_tcr2, s->old_mair, (unsigned long long)s->old_ttbr);
	for (uint32_t i = 0; i < s->n; i++)
		fprintf(f, " slot %u s2cr %08x created %u", s->slot[i], s->s2cr[i], s->created[i]);
	fprintf(f, "\n");
	fclose(f);
}

static int panel_moving(void)
{
	uint32_t lo = 0xffff, hi = 0;
	uint64_t t0 = now_us();
	while (now_us() - t0 < 60000) {
		uint32_t l = rd(INTF1_LINE) & 0xffff;
		lo = l < lo ? l : lo;
		hi = l > hi ? l : hi;
	}
	printf("  panel line counter over 60 ms: %u..%u (%s)\n", lo, hi, hi > lo + 100 ? "refreshing" : "NOT moving");
	return hi > lo + 100;
}

static int smmu_off(int quiet);

static void bank_on(uint32_t cb, uint64_t tables)
{
	uint64_t b = cbp(cb);
	wr(b + 0x58, 0xffffffff);               /* FSR */
	wr64(b + 0x20, tables | ((uint64_t)cb << 48));
	wr64(b + 0x28, 0);
	wr(b + 0x30, R_TCR);
	wr(b + 0x10, R_TCR2);
	wr(b + 0x38, R_MAIR0);
	wr(b + 0x3c, 0);
	wr(b + 0x618, 0);                       /* TLBIALL */
	tlbi(cb);
	wr(b, R_SCTLR);                         /* M = 1 last */
}

static int smmu_on(void)
{
	struct state s;
	if (state_load(&s) == 0) {
		printf("on: already on (CB%u, tables %#llx)\n", s.cb, (unsigned long long)s.tables);
		return 0;
	}
	smmu_dump("before");
	memset(&s, 0, sizeof(s));
	uint64_t used[4] = { 0 };
	int freeslot[MAXSLOT], nfree = 0;
	for (uint32_t i = 0; i < nsmr && i < 128; i++) {
		uint32_t smr = rd(SMMU + 0x800 + 4 * i), s2cr = rd(SMMU + 0xc00 + 4 * i);
		if (!(smr >> 31)) {
			if (nfree < MAXSLOT)
				freeslot[nfree++] = (int)i;
			continue;
		}
		if (((s2cr >> 16) & 3) == 0)
			used[(s2cr & 0xff) / 64] |= 1ull << ((s2cr & 0xff) % 64);
		if (smr_mdp(smr) && s.n < MAXSLOT) {
			s.slot[s.n] = i;
			s.s2cr[s.n++] = s2cr;
		}
	}
	int cb = -1;
	for (uint32_t c = 0; c < ncb && c < 256; c++)
		if (!(used[c / 64] & (1ull << (c % 64))) && !(rd(cbp(c)) & 1) && rd(gr1() + 4 * c) == 0) {
			cb = (int)c;
			break;
		}
	if (cb < 0) {
		printf("on: no free context bank\n");
		return 1;
	}
	if (s.n == 0) {
		if (nfree == 0) {
			printf("on: no SMR for the MDP stream and no free SMR\n");
			return 1;
		}
		printf("on: no SMR routes SID %#x yet (unmatched streams: sCR0.USFCFG %u): adding one\n", MDP_SID,
		    (rd(SMMU) >> 10) & 1);
		s.slot[0] = (uint32_t)freeslot[0];
		s.s2cr[0] = rd(SMMU + 0xc00 + 4 * freeslot[0]);
		s.created[0] = 1;
		s.n = 1;
	}
	s.cb = (uint32_t)cb;
	s.tables = pm_alloc(0x4000, 0x4000);
	if (!s.tables) {
		printf("on: table allocation failed\n");
		return 1;
	}
	static uint64_t l1[512], zero[512], id2[512], id3[512];
	memset(l1, 0, sizeof(l1));
	l1[1] = (s.tables + 0x1000) | 3;        /* windows: L2 table */
	l1[2] = (s.tables + 0x2000) | 3;        /* identity, 2 MiB blocks */
	l1[3] = (s.tables + 0x3000) | 3;
	for (uint64_t i = 0; i < 512; i++) {
		id2[i] = (0x80000000ull + (i << 21)) | R_BLOCK;
		id3[i] = (0xc0000000ull + (i << 21)) | R_BLOCK;
	}
	if (mem_wr(s.tables, l1, sizeof(l1)) || mem_wr(s.tables + 0x1000, zero, sizeof(zero)) ||
	    mem_wr(s.tables + 0x2000, id2, sizeof(id2)) || mem_wr(s.tables + 0x3000, id3, sizeof(id3))) {
		printf("on: table write failed\n");
		pm_free(s.tables);
		return 1;
	}
	uint64_t b = cbp(s.cb);
	wr(b, 0);
	wr(gr1() + 0x800 + 4 * s.cb, 1);        /* CBA2R: AArch64 */
	wr(gr1() + 4 * s.cb, R_CBAR);
	bank_on(s.cb, s.tables);
	printf("on: CB%u: SCTLR %08x CBAR %08x TCR %08x TTBR0 %08x%08x (tables %#llx)\n", s.cb, rd(b), rd(gr1() + 4 * s.cb),
	    rd(b + 0x30), rd(b + 0x24), rd(b + 0x20), (unsigned long long)s.tables);
	const int was_moving = panel_moving();  /* screen off: nothing to check against */
	state_save(&s);                         /* before the switch: "off" can always undo it */
	for (uint32_t i = 0; i < s.n; i++) {
		if (s.created[i]) {
			wr(SMMU + 0xc00 + 4 * s.slot[i], s.cb);
			wr(SMMU + 0x800 + 4 * s.slot[i], (1u << 31) | (MDP_MASK << 16) | MDP_SID);
		} else {
			wr(SMMU + 0xc00 + 4 * s.slot[i], (s.s2cr[i] & ~0x300ffu) | s.cb);  /* type translate, our bank */
		}
	}
	gsync();
	for (uint32_t i = 0; i < s.n; i++)
		printf("on: SMR%u %08x S2CR %08x (was %08x)\n", s.slot[i], rd(SMMU + 0x800 + 4 * s.slot[i]),
		    rd(SMMU + 0xc00 + 4 * s.slot[i]), s.s2cr[i]);
	sleep_ms(150);
	uint32_t fsr = rd(b + 0x58) & FSR_FAULT;
	int moving = panel_moving();
	printf("on: CB%u FSR %08x FAR %08x%08x FSYNR0 %08x, sGFSR %08x\n", s.cb, fsr, rd(b + 0x64), rd(b + 0x60), rd(b + 0x68),
	    rd(SMMU + 0x48));
	int routed = 1;
	for (uint32_t i = 0; i < s.n; i++)
		routed &= (rd(SMMU + 0xc00 + 4 * s.slot[i]) & 0xff) == s.cb;
	if (!routed && !fsr && !s.created[0]) {
		/* the S2CR write did not take (hypervisor): switch ABL's own bank on instead, if only the MDP uses it */
		uint32_t old = s.s2cr[0] & 0xff, shared = 0;
		for (uint32_t i = 0; i < nsmr && i < 128; i++) {
			uint32_t smr = rd(SMMU + 0x800 + 4 * i), s2 = rd(SMMU + 0xc00 + 4 * i);
			if ((smr >> 31) && ((s2 >> 16) & 3) == 0 && (s2 & 0xff) == old && !smr_mdp(smr)) {
				printf("on: ABL's CB%u also serves SMR%u %08x: not switching it in place\n", old, i, smr);
				shared = 1;
			}
		}
		printf("on: S2CR did not take; %s\n", shared ? "giving up" : "switching ABL's bank on in place");
		wr(b, 0);
		wr(gr1() + 4 * s.cb, 0);
		for (uint32_t i = 0; i < s.n; i++)
			wr(SMMU + 0xc00 + 4 * s.slot[i], s.s2cr[i]);
		gsync();
		if (shared) {
			pm_free(s.tables);
			unlink(STATE);
			return 1;
		}
		s.cb = old;
		s.inplace = 1;
		b = cbp(old);
		s.old_sctlr = rd(b);
		s.old_tcr = rd(b + 0x30);
		s.old_tcr2 = rd(b + 0x10);
		s.old_mair = rd(b + 0x38);
		s.old_ttbr = rd(b + 0x20) | ((uint64_t)rd(b + 0x24) << 32);
		printf("on: CB%u was SCTLR %08x CBAR %08x CBA2R %08x\n", old, s.old_sctlr, rd(gr1() + 4 * old),
		    rd(gr1() + 0x800 + 4 * old));
		state_save(&s);
		bank_on(old, s.tables);
		sleep_ms(150);
		fsr = rd(b + 0x58) & FSR_FAULT;
		moving = panel_moving();
		routed = (rd(b) & 1) != 0;
		printf("on: CB%u SCTLR %08x FSR %08x FAR %08x%08x\n", old, rd(b), fsr, rd(b + 0x64), rd(b + 0x60));
	}
	if (!was_moving)
		moving = 1;
	if (fsr || !moving || !routed) {
		printf("on: %s: putting it back\n", fsr ? "the bank faulted" : !moving ? "panel stopped" : "S2CR did not take");
		smmu_off(0);
		return 1;
	}
	printf("on: the display runs through CB%u (identity 2-4 GiB, windows at %#llx)\n", s.cb,
	    (unsigned long long)WIN_BASE);
	return 0;
}

static int smmu_off(int quiet)
{
	struct state s;
	if (state_load(&s) != 0) {
		if (!quiet)
			printf("off: not on (no %s)\n", STATE);
		return 0;
	}
	uint64_t b = cbp(s.cb);
	if (s.inplace) {
		wr(b, s.old_sctlr);             /* translation off first, then ABL's values back */
		wr64(b + 0x20, s.old_ttbr);
		wr(b + 0x30, s.old_tcr);
		wr(b + 0x10, s.old_tcr2);
		wr(b + 0x38, s.old_mair);
		wr(b + 0x58, 0xffffffff);
		tlbi(s.cb);
		printf("off: CB%u back to SCTLR %08x\n", s.cb, rd(b));
	} else {
		for (uint32_t i = 0; i < s.n; i++) {
			if (s.created[i]) {
				wr(SMMU + 0x800 + 4 * s.slot[i], 0);
				wr(SMMU + 0xc00 + 4 * s.slot[i], s.s2cr[i]);
			} else {
				wr(SMMU + 0xc00 + 4 * s.slot[i], s.s2cr[i]);
			}
		}
		gsync();
		sleep_ms(50);
		wr(b, 0);
		wr(gr1() + 4 * s.cb, 0);
		wr(b + 0x58, 0xffffffff);
		tlbi(s.cb);
	}
	for (uint32_t i = 0; i < s.n; i++)
		printf("off: SMR%u %08x S2CR %08x (restored %08x)\n", s.slot[i], rd(SMMU + 0x800 + 4 * s.slot[i]),
		    rd(SMMU + 0xc00 + 4 * s.slot[i]), s.s2cr[i]);
	pm_free(s.tables);
	unlink(STATE);
	panel_moving();
	return 0;
}

/* windows: [WIN_BASE, +1 GiB) in 2 MiB blocks; reset per test */
static struct state g_s;
static uint32_t g_win;
static uint32_t win_map(uint64_t pa, uint64_t size)
{
	uint64_t off = pa & 0x1fffff, first = pa - off, n = (off + size + 0x1fffff) >> 21;
	if (g_win + n > 512)
		return 0;
	uint32_t iova = (uint32_t)(WIN_BASE + ((uint64_t)g_win << 21) + off);
	for (uint64_t i = 0; i < n; i++)
		wr64(g_s.tables + 0x1000 + 8 * (g_win + i), (first + (i << 21)) | R_BLOCK);
	g_win += (uint32_t)n;
	tlbi(g_s.cb);
	return iova;
}
static void win_reset(void)
{
	for (uint32_t i = 0; i < g_win; i++)
		wr64(g_s.tables + 0x1000 + 8 * i, 0);
	g_win = 0;
	tlbi(g_s.cb);
}

/* ------------------------------------------------------------------ writeback */

enum { F_XRGB, F_NV12 };
struct job {
	int fmt;
	uint32_t sw, sh, dw, dh;
	uint32_t src0, src1, sp0, sp1;          /* IOVAs, pitches */
	uint32_t dst, dp;
};

/* BT.709 video range, S15.16 like Linux dpu_csc_cfg; rows R, G, B; columns Y, Cb, Cr (Linux's 601L layout) */
static const int32_t m709[9] = {
	0x00012a00, 0x00000000, 0x0001cb00,
	0x00012a00, (int32_t)0xffffc980, (int32_t)0xffff7780,
	0x00012a00, 0x00021d00, 0x00000000,
};
static void csc_setup(void)
{
	uint64_t m = CSC + 4;                   /* CSC_10BIT_OFFSET */
	for (int i = 0; i < 4; i++)
		wr(m + 4 * i, (((uint32_t)m709[2 * i] >> 7) & 0x1fff) | ((((uint32_t)m709[2 * i + 1] >> 7) & 0x1fff) << 16));
	wr(m + 0x10, ((uint32_t)m709[8] >> 7) & 0x1fff);
	wr(m + 0x14, (0x40u << 16) | 0x3ac);    /* pre clamp: Y, Cb, Cr (10 bit) */
	wr(m + 0x18, (0x40u << 16) | 0x3c0);
	wr(m + 0x1c, (0x40u << 16) | 0x3c0);
	wr(m + 0x20, 0x3ff);                    /* post clamp */
	wr(m + 0x24, 0x3ff);
	wr(m + 0x28, 0x3ff);
	wr(m + 0x2c, 0xffc0);                   /* pre bias -16, -128, -128 (x4) */
	wr(m + 0x30, 0xfe00);
	wr(m + 0x34, 0xfe00);
	wr(m + 0x38, 0);
	wr(m + 0x3c, 0);
	wr(m + 0x40, 0);
}

static uint32_t clk_vig_saved, clk_wb_saved;
static void clocks(int on)
{
	if (on) {
		clk_vig_saved = rd(CLK_VIG2);
		clk_wb_saved = rd(CLK_WB2);
		wr(CLK_VIG2, clk_vig_saved | 1u);
		wr(CLK_WB2, clk_wb_saved | (1u << 24));
	} else {
		wr(CLK_VIG2, clk_vig_saved);
		wr(CLK_WB2, clk_wb_saved);
	}
}

static void vbif_wb_limit(void)
{
	/* write OT limit for xin 6 (Linux dpu_vbif_set_ot_limit: halt, set, release); 0 at reset */
	uint64_t reg = VBIF + 0xc8 + 4 * (6 / 4);
	uint32_t v = rd(reg), sh = (6 % 4) * 8;
	if (((v >> sh) & 0xff) != 0)
		return;
	wr(VBIF + 0x200, rd(VBIF + 0x200) | (1u << 6));
	for (int i = 0; i < 100 && !(rd(VBIF + 0x204) & (1u << 6)); i++)
		usleep(100);
	wr(reg, (v & ~(0xffu << sh)) | (32u << sh));
	wr(VBIF + 0x200, rd(VBIF + 0x200) & ~(1u << 6));
	printf("  VBIF: xin 6 write OT limit 0 -> 32\n");
}

/* one frame; returns us from START to WB2 done, or -1 on timeout */
static long run(const struct job *j, int verbose)
{
	const int yuv = j->fmt == F_NV12;
	const uint32_t ssz = (j->sh << 16) | j->sw, dsz = (j->dh << 16) | j->dw;
	/* VIG2 */
	wr(VIG2 + 0x04, ssz);                   /* SRC_IMG */
	wr(VIG2 + 0x00, ssz);                   /* SRC_SIZE */
	wr(VIG2 + 0x08, 0);                     /* SRC_XY */
	wr(VIG2 + 0x0c, dsz);                   /* OUT_SIZE */
	wr(VIG2 + 0x10, 0);                     /* OUT_XY */
	wr(VIG2 + 0x14, j->src0);
	wr(VIG2 + 0x18, j->src1);
	wr(VIG2 + 0x1c, 0);
	wr(VIG2 + 0x20, 0);
	wr(VIG2 + 0x24, j->sp0 | (j->sp1 << 16));
	wr(VIG2 + 0x28, 0);
	if (yuv) {
		wr(VIG2 + 0x30, 0x0192923f);    /* NV12: 4:2:0, pseudo-planar, 8 bit, YUV */
		wr(VIG2 + 0x34, 0x00000201);    /* Cb, Cr */
	} else {
		wr(VIG2 + 0x30, 0x000236ff);    /* XRGB8888 */
		wr(VIG2 + 0x34, 0x03020001);    /* B G R A in memory */
	}
	wr(VIG2 + 0x38, 0);                     /* OP_MODE */
	wr(VIG2 + 0x3c, 0);
	wr(VIG2 + 0x40, 0);                     /* EXCL_REC_CTL */
	wr(VIG2 + 0x170, 0);                    /* MULTIRECT_OPMODE */
	/* pixel extension: what the pipe fetches per component */
	const uint32_t csz = yuv ? (((j->sh / 2) << 16) | (j->sw / 2)) : ssz;
	wr(VIG2 + 0x100, 0); wr(VIG2 + 0x104, 0); wr(VIG2 + 0x108, ssz);
	wr(VIG2 + 0x110, 0); wr(VIG2 + 0x114, 0); wr(VIG2 + 0x118, csz);
	wr(VIG2 + 0x120, 0); wr(VIG2 + 0x124, 0); wr(VIG2 + 0x128, ssz);
	/* CSC */
	if (yuv)
		csc_setup();
	wr(CSC, yuv ? 3u : 0u);                 /* VIG_CSC_10_EN | VIG_CSC_10_SRC_DATAFMT (YUV) */
	/* QSEED3: on for any scaling and for YUV (chroma upsampling) */
	if (yuv || j->sw != j->dw || j->sh != j->dh) {
		const uint32_t sx = (uint32_t)(((uint64_t)j->sw << 21) / j->dw), sy = (uint32_t)(((uint64_t)j->sh << 21) / j->dh);
		wr(QSEED + 0x90, 0); wr(QSEED + 0x94, 0); wr(QSEED + 0x98, 0); wr(QSEED + 0x9c, 0);
		wr(QSEED + 0x10, sx);
		wr(QSEED + 0x14, sy);
		wr(QSEED + 0x18, yuv ? sx / 2 : sx);
		wr(QSEED + 0x1c, yuv ? sy / 2 : sy);
		wr(QSEED + 0x20, 0x03040304u);  /* PRELOAD x 4, y 3 */
		wr(QSEED + 0x40, ssz);
		wr(QSEED + 0x44, csz);
		wr(QSEED + 0x48, dsz);
		/* enable, Y/RGB bilinear, blend; YUV: bit 12 + UV bilinear; RGB: not DX, alpha bilinear (ios-redfin) */
		wr(QSEED + 0x04, 1u | (3u << 16) | (1u << 31) | (yuv ? (1u << 12) | (3u << 24) : (1u << 14) | (1u << 10) | (1u << 29)));
	} else {
		wr(QSEED + 0x04, 0);
	}
	/* LM2: one opaque stage */
	wr(LM2 + 0x00, 0);
	wr(LM2 + 0x04, dsz);
	wr(LM2 + 0x08, 0);
	wr(LM2 + 0x10, 0);
	wr(LM2 + 0x20, 0x400);                  /* stage 0 BLEND_OP: opaque (ios-redfin M2_BLEND_OPAQUE) */
	wr(LM2 + 0x24, 0x00ff0000u);            /* fg alpha ff, bg 0 */
	/* WB2: XRGB8888 out, alpha forced ff */
	wr(WB2 + 0x178, 1);                     /* WB_CLK_CTRL */
	wr(WB2 + 0x078, 0xff);
	wr(WB2 + 0x000, 0x000277ffu);
	wr(WB2 + 0x004, 0);
	wr(WB2 + 0x008, 0x03020001u);
	wr(WB2 + 0x00c, j->dst);
	wr(WB2 + 0x010, 0);
	wr(WB2 + 0x014, 0);
	wr(WB2 + 0x018, 0);
	wr(WB2 + 0x01c, j->dp);
	wr(WB2 + 0x020, 0);
	wr(WB2 + 0x048, 0);
	wr(WB2 + 0x084, 0xffff);                /* danger */
	wr(WB2 + 0x088, 0xffff);                /* safe */
	wr(WB2 + 0x090, 0);
	wr(WB2 + 0x144, 0);
	wr(WB2 + 0x154, 0);
	wr(WB2 + 0x2b0, 0);
	wr(WB2 + 0x2b4, 0);                     /* CDP off */
	wr(WB2 + 0x2c0, dsz);                   /* OUT_IMAGE_SIZE */
	wr(WB2 + 0x2c4, 0);
	wr(WB2 + 0x074, dsz);                   /* OUT_SIZE */
	wr(WB2 + 0x150, (rd(WB2 + 0x150) & ~0xfu) | 2u);   /* WB_MUX: PINGPONG_2 */
	/* CTL2 */
	wr(CTL2 + 0x000, 0);
	wr(CTL2 + 0x004, 0);
	wr(CTL2 + 0x008, 0x01000000u | (2u << 6));          /* LAYER(LM2): border out, VIG2 at stage 0 */
	wr(CTL2 + 0x048, 0);
	wr(CTL2 + 0x078, 0);
	wr(CTL2 + 0x0a8, 0);
	wr(CTL2 + 0x014, 1u << 17);             /* TOP: command mode (ios-redfin) */
	wr(CTL2 + 0x0e4, 0);                    /* MERGE_3D_ACTIVE */
	wr(CTL2 + 0x0f4, 0);                    /* INTF_ACTIVE */
	wr(CTL2 + 0x0ec, 1u << 2);              /* WB_ACTIVE: WB2 */
	wr(INTR_CLEAR, INTR_WB2);
	wr(CTL2 + 0x108, 1u << 2);              /* WB_FLUSH */
	wr(CTL2 + 0x018, (1u << 2) | (1u << 8) | (1u << 16) | (1u << 17));   /* VIG2 LM2 WB CTL */
	uint64_t t0 = now_us();
	wr(CTL2 + 0x01c, 1);                    /* START */
	long us = -1;
	while (now_us() - t0 < 300000)
		if ((rd(INTR_STATUS) & INTR_WB2) && rd(CTL2 + 0x018) == 0) {
			us = (long)(now_us() - t0);
			break;
		}
	wr(INTR_CLEAR, INTR_WB2);
	if (verbose || us < 0)
		printf("  %s: INTR %08x CTL2 FLUSH %08x START %08x WB_ACTIVE %08x; WB2 FMT %08x ADDR %08x SW_STATUS %08x; "
		    "SMMU CB FSR %08x FAR %08x%08x\n", us < 0 ? "TIMEOUT" : "done", rd(INTR_STATUS), rd(CTL2 + 0x18),
		    rd(CTL2 + 0x1c), rd(CTL2 + 0xec), rd(WB2), rd(WB2 + 0xc), rd(WB2 + 0x2b0), rd(cbp(g_s.cb) + 0x58),
		    rd(cbp(g_s.cb) + 0x64), rd(cbp(g_s.cb) + 0x60));
	if (us < 0) {
		wr(CTL2 + 0x030, 1);            /* SW_RESET: a hung frame must not wedge the next */
		for (int i = 0; i < 200 && (rd(CTL2 + 0x030) & 1); i++)
			usleep(10);
	}
	return us;
}

static void path_off(void)
{
	wr(CTL2 + 0x008, 0);
	wr(CTL2 + 0x0ec, 0);
	wr(CTL2 + 0x108, 1u << 2);
	wr(CTL2 + 0x018, (1u << 2) | (1u << 8) | (1u << 16) | (1u << 17));
	wr(WB2 + 0x150, rd(WB2 + 0x150) | 0xfu);
}

/* ------------------------------------------------------------------ tests */

static double clampd(double v) { return v < 0 ? 0 : v > 255 ? 255 : v; }
static void ref709(double y, double cb, double cr, double *r, double *g, double *b)
{
	y = (y < 16 ? 16 : y > 235 ? 235 : y) - 16;
	cb = (cb < 16 ? 16 : cb > 240 ? 240 : cb) - 128;
	cr = (cr < 16 ? 16 : cr > 240 ? 240 : cr) - 128;
	*r = clampd(1.1640625 * y + 1.79296875 * cr);
	*g = clampd(1.1640625 * y - 0.212890625 * cb - 0.533203125 * cr);
	*b = clampd(1.1640625 * y + 2.11328125 * cb);
}
static uint8_t pat_y(uint32_t x, uint32_t y, uint32_t w, uint32_t h)
{
	return (uint8_t)(16 + 219 * (0.5 + 0.5 * sin(x * 6.2831853 / (w / 3.0)) * cos(y * 6.2831853 / (h / 2.0))));
}
static uint8_t pat_c(uint32_t c, uint32_t n, int which)
{
	return (uint8_t)(which ? 40 + 176 * c / (n ? n : 1) : 216 - 176 * c / (n ? n : 1));
}
static void ppm(const char *path, const uint8_t *px, uint32_t w, uint32_t h, uint32_t pitch)
{
	FILE *f = fopen(path, "wb");
	if (!f)
		return;
	fprintf(f, "P6\n%u %u\n255\n", w, h);
	uint8_t *row = malloc(w * 3);
	for (uint32_t y = 0; y < h; y++) {
		for (uint32_t x = 0; x < w; x++) {
			const uint8_t *p = px + (size_t)y * pitch + 4 * x;
			row[3 * x] = p[2];
			row[3 * x + 1] = p[1];
			row[3 * x + 2] = p[0];
		}
		fwrite(row, 1, w * 3, f);
	}
	free(row);
	fclose(f);
	printf("  wrote %s\n", path);
}

struct buf { uint64_t pa, size; uint32_t iova; };
static int buf_get(struct buf *b, uint64_t size)
{
	b->size = (size + 0x1fffff) & ~0x1fffffull;
	b->pa = pm_alloc(b->size, 0x200000);
	if (!b->pa) {
		printf("  allocation of %llu bytes failed\n", (unsigned long long)b->size);
		return -1;
	}
	b->iova = win_map(b->pa, b->size);
	return b->iova ? 0 : -1;
}
static void buf_put(struct buf *b) { pm_free(b->pa); b->pa = 0; }

/* NV12 sw x sh -> XRGB dw x dh; compares against a float reference; returns 0 if within tolerance */
static int test_nv12(uint32_t sw, uint32_t sh, uint32_t dw, uint32_t dh, int reps, const char *pic)
{
	printf("NV12 %ux%u -> XRGB %ux%u\n", sw, sh, dw, dh);
	uint32_t sp = (sw + 63) & ~63u, dp = (dw * 4 + 63) & ~63u;
	size_t ysz = (size_t)sp * sh, csz = (size_t)sp * (sh / 2), dsz = (size_t)dp * dh;
	struct buf s = { 0 }, d = { 0 };
	int rc = 1;
	if (buf_get(&s, ysz + csz) || buf_get(&d, dsz))
		goto out;
	uint8_t *src = malloc(ysz + csz), *dst = malloc(dsz);
	for (uint32_t y = 0; y < sh; y++)
		for (uint32_t x = 0; x < sw; x++)
			src[(size_t)y * sp + x] = pat_y(x, y, sw, sh);
	for (uint32_t y = 0; y < sh / 2; y++)
		for (uint32_t x = 0; x < sw / 2; x++) {
			src[ysz + (size_t)y * sp + 2 * x] = pat_c(x, sw / 2, 0);        /* Cb falls left to right */
			src[ysz + (size_t)y * sp + 2 * x + 1] = pat_c(y, sh / 2, 1);    /* Cr rises top to bottom */
		}
	memset(dst, 0x5a, dsz);
	mem_wr(s.pa, src, ysz + csz);
	mem_wr(d.pa, dst, dsz);
	struct job j = { F_NV12, sw, sh, dw, dh, s.iova, s.iova + (uint32_t)ysz, sp, sp, d.iova, dp };
	long best = -1, total = 0;
	int ok = 0;
	for (int r = 0; r < reps; r++) {
		long us = run(&j, r == 0);
		if (us < 0)
			break;
		ok++;
		total += us;
		best = best < 0 || us < best ? us : best;
	}
	if (!ok)
		goto free;
	printf("  %d runs: best %ld us, average %ld us (%.0f frames/s)\n", ok, best, total / ok, 1e6 * ok / total);
	mem_rd(d.pa, dst, dsz);
	/* compare: 6 channel orders, report the best */
	static const int perm[6][3] = { { 0, 1, 2 }, { 2, 1, 0 }, { 0, 2, 1 }, { 1, 0, 2 }, { 1, 2, 0 }, { 2, 0, 1 } };
	double err[6] = { 0 }, maxe[6] = { 0 };
	uint32_t untouched = 0, alpha_bad = 0, n = 0;
	for (uint32_t y = 2; y + 2 < dh; y += 3)
		for (uint32_t x = 2; x + 2 < dw; x += 3) {
			const uint8_t *p = dst + (size_t)y * dp + 4 * x;
			if (p[0] == 0x5a && p[1] == 0x5a && p[2] == 0x5a && p[3] == 0x5a)
				untouched++;
			if (p[3] != 0xff)
				alpha_bad++;
			double fx = (x + 0.5) * sw / dw - 0.5, fy = (y + 0.5) * sh / dh - 0.5;
			int x0 = (int)floor(fx), y0 = (int)floor(fy);
			double ax = fx - x0, ay = fy - y0, yy = 0;
			for (int k = 0; k < 4; k++) {
				int xx = x0 + (k & 1), yv = y0 + (k >> 1);
				xx = xx < 0 ? 0 : xx >= (int)sw ? (int)sw - 1 : xx;
				yv = yv < 0 ? 0 : yv >= (int)sh ? (int)sh - 1 : yv;
				yy += src[(size_t)yv * sp + xx] * ((k & 1) ? ax : 1 - ax) * ((k >> 1) ? ay : 1 - ay);
			}
			uint32_t cx = (uint32_t)((x + 0.5) * sw / dw / 2), cy = (uint32_t)((y + 0.5) * sh / dh / 2);
			cx = cx >= sw / 2 ? sw / 2 - 1 : cx;
			cy = cy >= sh / 2 ? sh / 2 - 1 : cy;
			double rgb[3];
			ref709(yy, src[ysz + (size_t)cy * sp + 2 * cx], src[ysz + (size_t)cy * sp + 2 * cx + 1], &rgb[0], &rgb[1], &rgb[2]);
			const double got[3] = { p[2], p[1], p[0] };     /* memory B G R A */
			for (int q = 0; q < 6; q++)
				for (int c = 0; c < 3; c++) {
					double e = fabs(got[c] - rgb[perm[q][c]]);
					err[q] += e;
					maxe[q] = e > maxe[q] ? e : maxe[q];
				}
			n++;
		}
	int bq = 0;
	for (int q = 1; q < 6; q++)
		bq = err[q] < err[bq] ? q : bq;
	static const char *const pn[6] = { "RGB (as expected)", "R/B swapped", "G/B swapped", "R/G swapped", "rotated GBR",
		"rotated BRG" };
	printf("  %u samples: untouched %u, alpha not ff %u; mean |err| %.2f max %.0f as RGB; best match %s (mean %.2f max %.0f)\n",
	    n, untouched, alpha_bad, err[0] / (3.0 * n), maxe[0], pn[bq], err[bq] / (3.0 * n), maxe[bq]);
	rc = !(untouched == 0 && bq == 0 && err[0] / (3.0 * n) < 4.0);
	printf("  -> %s\n", rc ? "MISMATCH" : "PASS");
	if (pic)
		ppm(pic, dst, dw, dh, dp);
free:
	free(src);
	free(dst);
out:
	buf_put(&s);
	buf_put(&d);
	win_reset();
	return rc;
}

static int test_xrgb(uint32_t w, uint32_t h)
{
	printf("XRGB %ux%u copy\n", w, h);
	uint32_t p = (w * 4 + 63) & ~63u;
	size_t sz = (size_t)p * h;
	struct buf s = { 0 }, d = { 0 };
	int rc = 1;
	if (buf_get(&s, sz) || buf_get(&d, sz))
		goto out;
	uint8_t *src = malloc(sz), *dst = malloc(sz);
	for (uint32_t y = 0; y < h; y++)
		for (uint32_t x = 0; x < w; x++) {
			uint8_t *q = src + (size_t)y * p + 4 * x;
			q[0] = (uint8_t)x;
			q[1] = (uint8_t)y;
			q[2] = (uint8_t)((x + y) * 3);
			q[3] = 0x80;
		}
	memset(dst, 0x5a, sz);
	mem_wr(s.pa, src, sz);
	mem_wr(d.pa, dst, sz);
	struct job j = { F_XRGB, w, h, w, h, s.iova, 0, p, 0, d.iova, p };
	long us = run(&j, 1);
	if (us >= 0) {
		mem_rd(d.pa, dst, sz);
		uint32_t bad = 0, first = 0xffffffff;
		for (uint32_t y = 0; y < h; y++)
			for (uint32_t x = 0; x < w; x++) {
				const uint8_t *a = src + (size_t)y * p + 4 * x, *b = dst + (size_t)y * p + 4 * x;
				if (a[0] != b[0] || a[1] != b[1] || a[2] != b[2] || b[3] != 0xff) {
					if (!bad++)
						first = y * w + x;
				}
			}
		printf("  %ld us; %u of %u pixels differ", us, bad, w * h);
		if (bad) {
			const uint8_t *a = src + (size_t)(first / w) * p + 4 * (first % w),
			    *b = dst + (size_t)(first / w) * p + 4 * (first % w);
			printf(" (first at %u,%u: want %02x%02x%02x got %02x%02x%02x%02x)", first % w, first / w, a[2], a[1], a[0],
			    b[3], b[2], b[1], b[0]);
		}
		printf("\n  -> %s\n", bad ? "MISMATCH" : "PASS");
		rc = bad != 0;
		if (bad)
			ppm("/var/tmp/mdpwb-copy.ppm", dst, w, h, p);
	}
	free(src);
	free(dst);
out:
	buf_put(&s);
	buf_put(&d);
	win_reset();
	return rc;
}

static void probe_path(const char *why)
{
	printf("path (%s): CTL2 LAYER2 %08x TOP %08x WB_ACTIVE %08x INTF_ACTIVE %08x FLUSH %08x; clk VIG2 %08x WB2 %08x; "
	    "INTR EN %08x STATUS %08x; VBIF CLKON %08x HALT %08x WR_LIM1 %08x\n", why, rd(CTL2 + 8), rd(CTL2 + 0x14),
	    rd(CTL2 + 0xec), rd(CTL2 + 0xf4), rd(CTL2 + 0x18), rd(CLK_VIG2), rd(CLK_WB2), rd(INTR_EN), rd(INTR_STATUS),
	    rd(VBIF + 4), rd(VBIF + 0x200), rd(VBIF + 0xcc));
}

static int tests(void)
{
	if (state_load(&g_s) != 0) {
		printf("test: run \"mdpwb on\" first\n");
		return 1;
	}
	if (rd(CTL2 + 0xf4) || rd(CTL2 + 8)) {
		printf("test: CTL2 is in use (INTF_ACTIVE %08x LAYER2 %08x): stopping\n", rd(CTL2 + 0xf4), rd(CTL2 + 8));
		return 1;
	}
	probe_path("before");
	clocks(1);
	printf("  VIG2 SRC_FORMAT %08x OP %08x QSEED ver %08x; WB2 FMT %08x MUX %08x; LM2 OUT %08x\n", rd(VIG2 + 0x30),
	    rd(VIG2 + 0x38), rd(QSEED), rd(WB2), rd(WB2 + 0x150), rd(LM2 + 4));
	vbif_wb_limit();
	int fails = 0;
	fails += test_xrgb(512, 256);
	fails += test_nv12(512, 256, 512, 256, 1, "/var/tmp/mdpwb-nv12.ppm");
	fails += test_nv12(1920, 1080, 1920, 1080, 10, NULL);
	fails += test_nv12(2560, 1440, 2560, 1440, 10, NULL);
	fails += test_nv12(2560, 1440, 1920, 1080, 10, "/var/tmp/mdpwb-1440to1080.ppm");
	fails += test_nv12(1920, 1080, 640, 360, 10, "/var/tmp/mdpwb-thumb.ppm");
	path_off();
	clocks(0);
	probe_path("after");
	printf("CB%u FSR %08x; panel: ", g_s.cb, rd(cbp(g_s.cb) + 0x58));
	fflush(stdout);
	panel_moving();
	printf("%d test(s) failed\n", fails);
	return fails != 0;
}

int main(int argc, char **argv)
{
	const char *cmd = argc > 1 ? argv[1] : "all";
	fd = open("/dev/pmem", O_RDWR);
	if (fd < 0) {
		fprintf(stderr, "/dev/pmem: %s (boot-arg sweetpmem=1, run as root)\n", strerror(errno));
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	uint32_t mdss = rd(MDSS), top = rd(TOP);
	if ((mdss >> 28) != 5 || (top >> 28) != 5) {
		printf("MDSS %08x / MDP top %08x: not the DPU 5.x layout: stopping\n", mdss, top);
		return 1;
	}
	smmu_ids();
	if (!strcmp(cmd, "probe")) {
		smmu_dump("probe");
		probe_path("probe");
		struct state s;
		printf("state: %s\n", state_load(&s) == 0 ? "on" : "off");
		panel_moving();
		return 0;
	}
	if (!strcmp(cmd, "on"))
		return smmu_on();
	if (!strcmp(cmd, "off"))
		return smmu_off(0);
	if (!strcmp(cmd, "test"))
		return tests();
	if (!strcmp(cmd, "all"))
		return smmu_on() ? 1 : tests();
	fprintf(stderr, "usage: mdpwb [probe|on|test|off]\n");
	return 2;
}

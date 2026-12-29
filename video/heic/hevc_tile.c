/* One HEVC picture tile in, its pixels out (hevc_tile.h). Project Relish, MIT. */
#include "hevc_tile.h"
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavutil/frame.h>
#include <libavutil/log.h>
#include <libavutil/mem.h>

#ifndef SWEET_AVCODEC
#define SWEET_AVCODEC "/usr/lib/sweet-ffmpeg/libavcodec.dylib"
#define SWEET_AVUTIL "/usr/lib/sweet-ffmpeg/libavutil.dylib"
#endif

#define FUNCS(C, U) \
	C(avcodec_version) C(avcodec_find_decoder) C(avcodec_alloc_context3) C(avcodec_free_context) C(avcodec_open2) \
	C(avcodec_send_packet) C(avcodec_receive_frame) C(avcodec_flush_buffers) C(av_packet_alloc) C(av_packet_free) \
	C(av_packet_unref) C(av_new_packet) U(av_frame_alloc) U(av_frame_free) U(av_frame_unref) U(av_mallocz) U(av_log_set_level)
#define DECL(f) __typeof__(&f) f;
static struct { FUNCS(DECL, DECL) } ff;
static char ff_why[160] = "";
static pthread_once_t ff_once = PTHREAD_ONCE_INIT;

static void ff_load(void)
{
	void *u = dlopen(SWEET_AVUTIL, RTLD_NOW | RTLD_LOCAL), *c = u ? dlopen(SWEET_AVCODEC, RTLD_NOW | RTLD_LOCAL) : NULL;
	if (!c) {
		snprintf(ff_why, sizeof(ff_why), "no FFmpeg: %s", dlerror());
		return;
	}
#define GETC(f) if (!(ff.f = (__typeof__(&f))dlsym(c, #f))) snprintf(ff_why, sizeof(ff_why), "FFmpeg has no " #f);
#define GETU(f) if (!(ff.f = (__typeof__(&f))dlsym(u, #f))) snprintf(ff_why, sizeof(ff_why), "FFmpeg has no " #f);
	FUNCS(GETC, GETU)
	/* the structures below are those of the headers this was built with */
	if (!ff_why[0])
		ff.av_log_set_level(AV_LOG_QUIET);	/* not into every app's output: tile_codec_* say what went wrong */
	if (!ff_why[0] && ff.avcodec_version() >> 16 != LIBAVCODEC_VERSION_MAJOR)
		snprintf(ff_why, sizeof(ff_why), "FFmpeg is libavcodec %u, built for %d", ff.avcodec_version() >> 16, LIBAVCODEC_VERSION_MAJOR);
}

struct tile_codec {
	AVCodecContext *av;
	AVPacket *pkt;
	AVFrame *frame;
	struct tile_layout l;
};

static int layout_of(int pf, int range, struct tile_layout *l)
{
	*l = (struct tile_layout){ .depth = 8, .full = range == AVCOL_RANGE_JPEG };
	switch (pf) {
	case AV_PIX_FMT_YUVJ420P: l->full = 1; /* fall through */
	case AV_PIX_FMT_YUV420P: l->sx = l->sy = 1; return 1;
	case AV_PIX_FMT_YUVJ422P: l->full = 1; /* fall through */
	case AV_PIX_FMT_YUV422P: l->sx = 1; return 1;
	case AV_PIX_FMT_YUVJ444P: l->full = 1; /* fall through */
	case AV_PIX_FMT_YUV444P: return 1;
	case AV_PIX_FMT_GRAY8: l->gray = l->sx = l->sy = 1; return 1;
	case AV_PIX_FMT_YUV420P10LE: l->depth = 10, l->sx = l->sy = 1; return 1;
	case AV_PIX_FMT_YUV422P10LE: l->depth = 10, l->sx = 1; return 1;
	case AV_PIX_FMT_YUV444P10LE: l->depth = 10; return 1;
	case AV_PIX_FMT_GRAY10LE: l->depth = 10, l->gray = l->sx = l->sy = 1; return 1;
	}
	return 0;
}

struct tile_codec *tile_codec_open(const uint8_t *conf, size_t len, char *why, size_t whysize)
{
	pthread_once(&ff_once, ff_load);
	if (ff_why[0]) {
		snprintf(why, whysize, "%s", ff_why);
		return NULL;
	}
	const AVCodec *dec = ff.avcodec_find_decoder(AV_CODEC_ID_HEVC);
	struct tile_codec *t = calloc(1, sizeof(*t));
	if (!dec || !t || !conf || len < 23 || !(t->av = ff.avcodec_alloc_context3(dec)) || !(t->pkt = ff.av_packet_alloc()) ||
	    !(t->frame = ff.av_frame_alloc()) || !(t->av->extradata = ff.av_mallocz(len + AV_INPUT_BUFFER_PADDING_SIZE))) {
		snprintf(why, whysize, "no HEVC decoder, no hvcC (%zu bytes) or no memory", len);
		tile_codec_close(t);
		return NULL;
	}
	memcpy(t->av->extradata, conf, len);
	t->av->extradata_size = (int)len;
	t->av->max_pixels = 16384LL * 16384;	/* a damaged size must not ask for all the memory */
	t->av->err_recognition = AV_EF_EXPLODE | AV_EF_BITSTREAM | AV_EF_BUFFER;	/* a damaged tile is an error, not a made-up picture */
	t->av->thread_count = 1;	/* tiles are small, and many pictures are decoded at once already */
	int r = ff.avcodec_open2(t->av, dec, NULL);
	/* FFmpeg reads the hvcC here, so size and format are known before the first tile */
	if (r < 0 || !layout_of(t->av->pix_fmt, t->av->color_range, &t->l)) {
		snprintf(why, whysize, "FFmpeg refused the hvcC (%d) or its picture format (%d)", r, (int)t->av->pix_fmt);
		tile_codec_close(t);
		return NULL;
	}
	t->l.w = t->av->width, t->l.h = t->av->height;
	return t;
}

const struct tile_layout *tile_codec_layout(const struct tile_codec *t) { return &t->l; }

uint8_t *tile_codec_input(struct tile_codec *t, size_t len)
{
	ff.av_packet_unref(t->pkt);
	return len && len < (64u << 20) && !ff.av_new_packet(t->pkt, (int)len) ? t->pkt->data : NULL;
}

static void put(const AVFrame *f, const struct tile_layout *l, const struct tile_canvas *c, struct tile_rect r)
{
	if (r.cx < 0 || r.cy < 0 || r.ox < 0 || r.oy < 0 || r.cx >= f->width || r.cy >= f->height || r.ox >= c->w || r.oy >= c->h)
		return;
	if (r.cw < 0 || r.cw > f->width - r.cx)
		r.cw = f->width - r.cx;
	if (r.ch < 0 || r.ch > f->height - r.cy)
		r.ch = f->height - r.cy;
	/* tiles at the right and bottom edges reach past the picture */
	if (r.cw > c->w - r.ox)
		r.cw = c->w - r.ox;
	if (r.ch > c->h - r.oy)
		r.ch = c->h - r.oy;
	if (r.cw <= 0 || r.ch <= 0)
		return;
	const int wide = l->depth > 8, up = 16 - l->depth;
	for (int y = 0; y < r.ch; y++) {
		const uint8_t *s = f->data[0] + (ptrdiff_t)(r.cy + y) * f->linesize[0] + ((size_t)r.cx << wide);
		uint8_t *d = c->base[0] + (size_t)(r.oy + y) * c->row[0] + ((size_t)r.ox << wide);
		if (!wide) {
			memcpy(d, s, (size_t)r.cw);
		} else {
			for (int x = 0; x < r.cw; x++)
				((uint16_t *)d)[x] = (uint16_t)(((const uint16_t *)s)[x] << up);
		}
	}
	if (!c->base[1])
		return;
	const int cw = (r.cw + (1 << l->sx) - 1) >> l->sx, ch = (r.ch + (1 << l->sy) - 1) >> l->sy;
	const size_t cx = (size_t)(r.cx >> l->sx) << wide;
	for (int y = 0; y < ch; y++) {
		uint8_t *d = c->base[1] + (size_t)((r.oy >> l->sy) + y) * c->row[1] + ((size_t)(r.ox >> l->sx) << (wide + 1));
		if (l->gray) {
			if (!wide) {
				memset(d, 128, (size_t)cw * 2);
			} else {
				for (int x = 0; x < cw * 2; x++)
					((uint16_t *)d)[x] = 0x8000;
			}
			continue;
		}
		const uint8_t *u = f->data[1] + (ptrdiff_t)((r.cy >> l->sy) + y) * f->linesize[1] + cx;
		const uint8_t *v = f->data[2] + (ptrdiff_t)((r.cy >> l->sy) + y) * f->linesize[2] + cx;
		if (!wide) {
			for (int x = 0; x < cw; x++)
				d[2 * x] = u[x], d[2 * x + 1] = v[x];
		} else {
			for (int x = 0; x < cw; x++) {
				((uint16_t *)d)[2 * x] = (uint16_t)(((const uint16_t *)u)[x] << up);
				((uint16_t *)d)[2 * x + 1] = (uint16_t)(((const uint16_t *)v)[x] << up);
			}
		}
	}
}

int tile_codec_decode(struct tile_codec *t, const struct tile_canvas *c, const struct tile_rect *r, char *why, size_t whysize)
{
	struct tile_layout now;
	int st = ff.avcodec_send_packet(t->av, t->pkt);
	ff.av_packet_unref(t->pkt);
	/* a tile is a whole picture: "that was all" makes FFmpeg hand it out at once */
	if (st >= 0)
		st = ff.avcodec_send_packet(t->av, NULL);
	if (st >= 0)
		st = ff.avcodec_receive_frame(t->av, t->frame);
	if (st < 0) {
		snprintf(why, whysize, "FFmpeg could not decode the tile (%d)", st);
	} else if (t->frame->decode_error_flags || (t->frame->flags & AV_FRAME_FLAG_CORRUPT)) {
		snprintf(why, whysize, "the tile is damaged");
		st = -1;
	} else if (!layout_of(t->frame->format, t->frame->color_range, &now) || now.depth != t->l.depth || now.sx != t->l.sx ||
	    now.sy != t->l.sy || now.gray != t->l.gray) {
		snprintf(why, whysize, "the tile's format (%d) is not the one announced", t->frame->format);
		st = -1;
	} else {
		put(t->frame, &t->l, c, *r);
		st = 0;
	}
	ff.av_frame_unref(t->frame);
	ff.avcodec_flush_buffers(t->av);
	return st < 0 ? -1 : 0;
}

void tile_codec_close(struct tile_codec *t)
{
	if (!t)
		return;
	if (t->av)
		ff.avcodec_free_context(&t->av);
	if (t->pkt)
		ff.av_packet_free(&t->pkt);
	if (t->frame)
		ff.av_frame_free(&t->frame);
	free(t);
}

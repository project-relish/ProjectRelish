/* One HEVC picture tile in, its pixels out: libavcodec, loaded when the first tile comes. Project Relish, MIT
 * (FFmpeg itself is LGPL 2.1+, separate shared libraries). */
#pragma once
#include <stddef.h>
#include <stdint.h>

struct tile_codec;

struct tile_layout {
	int depth;		/* 8, 10 or 12 bits a sample */
	int full;		/* full range */
	int gray;		/* no chroma in the picture */
	int sx, sy;		/* chroma is 1 << sx (sy) times smaller; 1, 1 for gray: 4:2:0 with empty chroma */
	int w, h;		/* a tile */
};
struct tile_canvas {		/* luma, then chroma pairs; samples over 8 bits sit at the top of 16. base[1] NULL: luma only */
	uint8_t *base[2];
	size_t row[2];
	int w, h;
};
struct tile_rect { int cx, cy, cw, ch, ox, oy; };	/* cut out of the tile (cw, ch < 0: all of it), and where it goes */

/* NULL with a reason in why. conf: the hvcC box */
struct tile_codec *tile_codec_open(const uint8_t *conf, size_t len, char *why, size_t whysize);
const struct tile_layout *tile_codec_layout(const struct tile_codec *);
/* a buffer of len bytes to fill with the tile's NAL units, for the next tile_codec_decode */
uint8_t *tile_codec_input(struct tile_codec *, size_t len);
int tile_codec_decode(struct tile_codec *, const struct tile_canvas *, const struct tile_rect *, char *why, size_t whysize);
void tile_codec_close(struct tile_codec *);

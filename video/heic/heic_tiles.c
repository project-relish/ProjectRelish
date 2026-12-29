/*
 * heic_tiles: HEIC pictures. They are HEVC pictures, mostly many tiles, and iOS decodes those with a "tile session" that only a decoder with tile functions
 * gets; Apple's need its own hardware, the Venus one has none, so every HEIC was black. This is a second 'hvc1' decoder for VideoToolbox that does tiles
 * and nothing else, in software (hevc_tile.c, FFmpeg). vtvenus.c's ExampleIPBDecoderRegister loads this library if it is installed
 * (scripts/ios/heic-install.sh) and calls heic_tiles_register. FFmpeg is only loaded when the first tile comes.
 * VideoToolbox's side is the same in macOS 27, so tests/run.sh runs all of it on a Mac. Project Relish, MIT.
 */
#include <CoreFoundation/CoreFoundation.h>
#include <CoreMedia/CoreMedia.h>
#include <CoreVideo/CoreVideo.h>
#include <VideoToolbox/VideoToolbox.h>
#include <os/log.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include "hevc_tile.h"

typedef struct OpaqueCMBaseObject *ObjRef;
typedef struct OpaqueTileSession *TileSession;
typedef struct OpaqueTile *Tile;
struct pair { int32_t a, b; };		/* x, y or width, height: one register */

/* VideoToolbox's decoder plug-in ABI: docs/vt-plugins.md */
struct base_class {
	uint64_t version, storage_size;
	Boolean (*equal)(ObjRef, ObjRef);
	OSStatus (*invalidate)(ObjRef);
	void (*finalize)(ObjRef);
	CFStringRef (*description)(ObjRef);
	OSStatus (*copy_property)(ObjRef, CFStringRef, CFAllocatorRef, void *);
	OSStatus (*set_property)(ObjRef, CFStringRef, CFTypeRef);
	void *notification_barrier;
	const void *protocols, *reserved;
};
struct decoder_class {
	uint64_t version;
	OSStatus (*start_session)(ObjRef, void *, CMVideoFormatDescriptionRef);
	OSStatus (*decode_frame)(ObjRef, void *, CMSampleBufferRef, VTDecodeFrameFlags, VTDecodeInfoFlags *);
	OSStatus (*copy_supported)(ObjRef, CFDictionaryRef *);
	void *set_properties, *copy_serializable;
	Boolean (*can_accept)(ObjRef, CMFormatDescriptionRef);
	OSStatus (*finish_frames)(ObjRef);
	OSStatus (*start_tiles)(ObjRef, TileSession, CMVideoFormatDescriptionRef);
	OSStatus (*decode_tile)(ObjRef, Tile, CMSampleBufferRef, struct pair crop_at, struct pair crop, CVPixelBufferRef canvas, struct pair at, VTDecodeFrameFlags,
	    VTDecodeInfoFlags *);
	OSStatus (*finish_tiles)(ObjRef);
};
struct vtable { const void *reserved; const struct base_class *base; const struct decoder_class *derived; };

extern OSStatus CMDerivedObjectCreate(CFAllocatorRef, const struct vtable *, const void *, ObjRef *);
extern void *CMBaseObjectGetDerivedStorage(ObjRef);
extern const void *VTVideoDecoderGetClassID(void);
extern OSStatus VTRegisterVideoDecoderWithInfo(FourCharCode, CFDictionaryRef, void *);
extern OSStatus VTTileDecoderSessionSetTileDecodeRequirements(TileSession, CFDictionaryRef buffers, CFDictionaryRef tiles);
extern OSStatus VTTileDecoderSessionEmitDecodedTile(TileSession, Tile, OSStatus, VTDecodeInfoFlags, CVPixelBufferRef);

enum { E_PROPERTY = -12900, E_PARAM = -12902, E_INVALID = -12903, E_NO_DECODER = -12906, E_BAD_DATA = -12909, E_FORMAT = -12910, E_MALFUNCTION = -12911 };

struct dec {
	pthread_mutex_t mu;
	TileSession session;
	struct tile_codec *codec;
	int errors;
};
struct storage { struct dec *d; };
int heic_tiles_done;			/* for the tests */

static struct dec *of(ObjRef o)
{
	struct storage *s = o ? CMBaseObjectGetDerivedStorage(o) : NULL;
	return s ? s->d : NULL;
}

static void complain(struct dec *d, const char *why)
{
	if (!d || d->errors++ < 4)
		os_log(OS_LOG_DEFAULT, "heic_tiles: %{public}s", why);
}

static OSStatus invalidate(ObjRef o)
{
	struct dec *d = of(o);
	if (!d)
		return 0;
	pthread_mutex_lock(&d->mu);
	tile_codec_close(d->codec);
	d->codec = NULL;
	d->session = NULL;
	pthread_mutex_unlock(&d->mu);
	return 0;
}

static void finalize(ObjRef o)
{
	struct storage *s = o ? CMBaseObjectGetDerivedStorage(o) : NULL;
	if (!s || !s->d)
		return;
	invalidate(o);
	pthread_mutex_destroy(&s->d->mu);
	free(s->d);
	s->d = NULL;
}

static CFStringRef description(ObjRef o)
{
	return CFStringCreateWithFormat(NULL, NULL, CFSTR("<heic_tiles %p>"), (void *)o);
}

static OSStatus copy_property(ObjRef o, CFStringRef key, CFAllocatorRef a, void *out)
{
	(void)o, (void)a;
	if (!out || !key || !CFEqual(key, CFSTR("UsingHardwareAcceleratedVideoDecoder")))
		return E_PROPERTY;
	*(CFTypeRef *)out = CFRetain(kCFBooleanFalse);
	return 0;
}

static OSStatus set_property(ObjRef o, CFStringRef key, CFTypeRef v) { (void)o, (void)key, (void)v; return E_PROPERTY; }

static OSStatus copy_supported(ObjRef o, CFDictionaryRef *out)
{
	(void)o;
	if (!out)
		return E_PARAM;
	*out = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	return *out ? 0 : E_MALFUNCTION;
}

/* video is for the others: VideoToolbox asks the next decoder */
static OSStatus start_session(ObjRef o, void *s, CMVideoFormatDescriptionRef f) { (void)o, (void)s, (void)f; return E_NO_DECODER; }
static OSStatus decode_frame(ObjRef o, void *t, CMSampleBufferRef b, VTDecodeFrameFlags f, VTDecodeInfoFlags *i) { (void)o, (void)t, (void)b, (void)f, (void)i; return E_INVALID; }
static Boolean can_accept(ObjRef o, CMFormatDescriptionRef f) { (void)o, (void)f; return false; }
static OSStatus finish(ObjRef o) { (void)o; return 0; }

/* the picture buffers a layout goes into: as it is, and in the other range (the numbers are the same, whoever reads them knows) */
static int formats(const struct tile_layout *l, uint32_t f[2])
{
	static const uint32_t t[2][3][2] = {
		{ { '420v', '420f' }, { '422v', '422f' }, { '444v', '444f' } },
		{ { 'x420', 'xf20' }, { 'x422', 'xf22' }, { 'x444', 'xf44' } },
	};
	if (l->depth != 8 && l->depth != 10)
		return 0;
	const int s = l->sy ? 0 : l->sx ? 1 : 2;
	f[0] = t[l->depth == 10][s][!!l->full];
	f[1] = t[l->depth == 10][s][!l->full];
	return 1;
}

static CFDictionaryRef numbers(const void *const *keys, const int *v, int n, CFTypeRef key, CFTypeRef value)
{
	CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	for (int i = 0; d && i < n; i++) {
		CFNumberRef x = CFNumberCreate(NULL, kCFNumberIntType, &v[i]);
		if (x) {
			CFDictionarySetValue(d, keys[i], x);
			CFRelease(x);
		}
	}
	if (d && key && value)
		CFDictionarySetValue(d, key, value);
	return d;
}

static OSStatus start_tiles(ObjRef o, TileSession session, CMVideoFormatDescriptionRef fmt)
{
	struct dec *d = of(o);
	char why[200] = "";
	uint32_t pf[2];
	if (!d || !session || !fmt)
		return E_PARAM;
	CFDictionaryRef atoms = CMFormatDescriptionGetExtension(fmt, kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms);
	CFTypeRef conf = atoms && CFGetTypeID(atoms) == CFDictionaryGetTypeID() ? CFDictionaryGetValue(atoms, CFSTR("hvcC")) : NULL;
	if (conf && CFGetTypeID(conf) == CFArrayGetTypeID())
		conf = CFArrayGetCount(conf) ? CFArrayGetValueAtIndex(conf, 0) : NULL;
	if (!conf || CFGetTypeID(conf) != CFDataGetTypeID() || CFDataGetLength(conf) > 1 << 20) {
		complain(d, "no hvcC");
		return E_FORMAT;
	}
	struct tile_codec *c = tile_codec_open(CFDataGetBytePtr(conf), (size_t)CFDataGetLength(conf), why, sizeof(why));
	if (!c) {
		complain(d, why);
		return E_NO_DECODER;
	}
	const struct tile_layout *l = tile_codec_layout(c);
	const CMVideoDimensions dim = CMVideoFormatDescriptionGetDimensions(fmt);
	if (!formats(l, pf) || l->w <= 0 || l->h <= 0 || dim.width <= 0 || dim.height <= 0) {
		complain(d, "a picture format that is not known here");
		tile_codec_close(c);
		return E_FORMAT;
	}
	CFNumberRef n[2] = { CFNumberCreate(NULL, kCFNumberSInt32Type, &pf[0]), CFNumberCreate(NULL, kCFNumberSInt32Type, &pf[1]) };
	CFArrayRef kinds = n[0] && n[1] ? CFArrayCreate(NULL, (const void **)n, 2, &kCFTypeArrayCallBacks) : NULL;
	CFDictionaryRef surface = numbers(NULL, NULL, 0, NULL, NULL);
	const void *bk[] = { kCVPixelBufferBytesPerRowAlignmentKey };
	CFMutableDictionaryRef buffers = (CFMutableDictionaryRef)numbers(bk, (int[]){ 64 }, 1, kCVPixelBufferPixelFormatTypeKey, kinds);
	if (buffers && surface)
		CFDictionarySetValue(buffers, kCVPixelBufferIOSurfacePropertiesKey, surface);
	const void *tk[] = { CFSTR("MinimumTileWidth"), CFSTR("MinimumTileHeight"), CFSTR("MaximumTileWidth"), CFSTR("MaximumTileHeight"),
		CFSTR("TileWidthPixelAlignment"), CFSTR("TileHeightPixelAlignment"), CFSTR("TileByteAlignment") };
	CFDictionaryRef tiles = numbers(tk, (int[]){ 1, 1, 16384, 16384, 2, 2, 1 }, 7, NULL, NULL);
	OSStatus st = kinds && surface && buffers && tiles ? VTTileDecoderSessionSetTileDecodeRequirements(session, buffers, tiles) : E_MALFUNCTION;
	const void *all[] = { n[0], n[1], kinds, surface, buffers, tiles };
	for (int i = 0; i < 6; i++)
		if (all[i])
			CFRelease(all[i]);
	if (st) {
		complain(d, "VideoToolbox did not take the requirements");
		tile_codec_close(c);
		return st;
	}
	pthread_mutex_lock(&d->mu);
	tile_codec_close(d->codec);
	d->codec = c;
	d->session = session;
	pthread_mutex_unlock(&d->mu);
	return 0;
}

/* d->mu held */
static OSStatus one_tile(struct dec *d, CMSampleBufferRef sb, struct pair crop_at, struct pair crop, CVPixelBufferRef canvas, struct pair at)
{
	char why[200] = "";
	uint32_t pf[2];
	CMBlockBufferRef b = sb ? CMSampleBufferGetDataBuffer(sb) : NULL;
	const size_t n = b ? CMBlockBufferGetDataLength(b) : 0;
	if (!d->codec || !canvas || !n)
		return E_PARAM;
	const struct tile_layout *l = tile_codec_layout(d->codec);
	const uint32_t have = CVPixelBufferGetPixelFormatType(canvas);
	if (!formats(l, pf) || (have != pf[0] && have != pf[1]) || CVPixelBufferGetPlaneCount(canvas) != 2) {
		complain(d, "the canvas has another format");
		return E_FORMAT;
	}
	uint8_t *in = tile_codec_input(d->codec, n);
	if (!in || CMBlockBufferCopyDataBytes(b, 0, n, in) != 0)
		return E_BAD_DATA;
	if (CVPixelBufferLockBaseAddress(canvas, 0) != 0)
		return E_MALFUNCTION;
	const struct tile_canvas c = {
		{ CVPixelBufferGetBaseAddressOfPlane(canvas, 0), CVPixelBufferGetBaseAddressOfPlane(canvas, 1) },
		{ CVPixelBufferGetBytesPerRowOfPlane(canvas, 0), CVPixelBufferGetBytesPerRowOfPlane(canvas, 1) },
		(int)CVPixelBufferGetWidth(canvas), (int)CVPixelBufferGetHeight(canvas)
	};
	const struct tile_rect r = { crop_at.a, crop_at.b, crop.a, crop.b, at.a, at.b };
	const int st = c.base[0] && c.base[1] ? tile_codec_decode(d->codec, &c, &r, why, sizeof(why)) : -1;
	CVPixelBufferUnlockBaseAddress(canvas, 0);
	if (st)
		complain(d, why[0] ? why : "the canvas has no memory");
	else
		__atomic_add_fetch(&heic_tiles_done, 1, __ATOMIC_RELAXED);
	return st ? E_BAD_DATA : 0;
}

static OSStatus decode_tile(ObjRef o, Tile tile, CMSampleBufferRef sb, struct pair crop_at, struct pair crop, CVPixelBufferRef canvas, struct pair at,
    VTDecodeFrameFlags flags, VTDecodeInfoFlags *info)
{
	struct dec *d = of(o);
	(void)flags;
	if (info)
		*info = 0;
	if (!d)
		return E_INVALID;
	pthread_mutex_lock(&d->mu);
	TileSession s = d->session;
	const OSStatus st = one_tile(d, sb, crop_at, crop, canvas, at);
	pthread_mutex_unlock(&d->mu);
	if (!s)
		return E_INVALID;
	/* always told this way: an error that is only returned is swallowed, and whoever waits for the tile waits for ever */
	(void)VTTileDecoderSessionEmitDecodedTile(s, tile, st, 0, st ? NULL : canvas);
	return 0;
}

static const struct base_class base = { 1, sizeof(struct storage), NULL, invalidate, finalize, description, copy_property, set_property, NULL, NULL, NULL };
static const struct decoder_class class = { 3, start_session, decode_frame, copy_supported, NULL, NULL, can_accept, finish, start_tiles, decode_tile, finish };
static const struct vtable vtable = { NULL, &base, &class };

static OSStatus create(FourCharCode codec, CFAllocatorRef a, ObjRef *out)
{
	ObjRef o = NULL;
	if (!out)
		return E_PARAM;
	*out = NULL;
	if (codec != kCMVideoCodecType_HEVC)
		return E_NO_DECODER;
	struct dec *d = calloc(1, sizeof(*d));
	if (!d || CMDerivedObjectCreate(a, &vtable, VTVideoDecoderGetClassID(), &o) || !o) {
		free(d);
		return E_MALFUNCTION;
	}
	pthread_mutex_init(&d->mu, NULL);
	((struct storage *)CMBaseObjectGetDerivedStorage(o))->d = d;
	*out = o;
	return 0;
}

__attribute__((visibility("default"))) void heic_tiles_register(void)
{
#ifndef HEIC_RATING
#define HEIC_RATING 900		/* below the Venus decoder's 1000, above Apple's: AVD offers tiles too, but has no hardware here */
#endif
	const int rating = HEIC_RATING, profile[4] = { 1, 2, 3, 4 };	/* Main, Main 10, Main Still Picture, range extensions (the grey alpha layer) */
	CFNumberRef p[4], r = CFNumberCreate(NULL, kCFNumberIntType, &rating);
	for (int i = 0; i < 4; i++)
		p[i] = CFNumberCreate(NULL, kCFNumberIntType, &profile[i]);
	CFArrayRef profiles = CFArrayCreate(NULL, (const void **)p, 4, &kCFTypeArrayCallBacks);
	const void *k[] = { CFSTR("CMClassImplementationID"), CFSTR("VTIsHardwareAccelerated"), CFSTR("VTRating"), CFSTR("VTSupportedProfileArray"), CFSTR("VTSupportsTiledDecompression") };
	const void *v[] = { CFSTR("org.relish.heic"), kCFBooleanFalse, r, profiles, kCFBooleanTrue };
	CFDictionaryRef info = CFDictionaryCreate(NULL, k, v, 5, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	const OSStatus st = VTRegisterVideoDecoderWithInfo(kCMVideoCodecType_HEVC, info, (void *)create);
	if (st)
		os_log(OS_LOG_DEFAULT, "heic_tiles: not registered (%d)", (int)st);
	for (int i = 0; i < 4; i++)
		CFRelease(p[i]);
	CFRelease(r);
	CFRelease(profiles);
	CFRelease(info);
}

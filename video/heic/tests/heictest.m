// heictest apple|ours FILE OUT.raw : a picture through ImageIO and the real VideoToolbox of this Mac, with Apple's decoder or with heic_tiles registered. The pixels, 16 bits a
// channel, go to OUT. Prints "SIZE tiles=N". heictest ours+fail: a decoder before ours that refuses (as Apple's hardware one does on the phone). heictest video|video+ours FILE.mov OUT:
// every frame of a clip through VTDecompressionSession, a hash of each.
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>
#import <AVFoundation/AVFoundation.h>
#import <VideoToolbox/VideoToolbox.h>
extern void heic_tiles_register(void); extern int heic_tiles_done; extern OSStatus VTRegisterVideoDecoderWithInfo(FourCharCode, CFDictionaryRef, void *);
static int refused; static OSStatus refuse(FourCharCode c, CFAllocatorRef a, void **o) { refused++; if (o) *o = NULL; return -12906; }
static FILE *hf; static int frames, errors;
static void got(void *a, void *b, OSStatus st, VTDecodeInfoFlags f, CVImageBufferRef p, CMTime t, CMTime d) { if (st || !p) { errors++; return; } frames++; CVPixelBufferLockBaseAddress(p, 1); uint64_t h = 1469598103934665603ull; for (int k = 0; k < 2; k++) { uint8_t *s = CVPixelBufferGetBaseAddressOfPlane(p, k); size_t r = CVPixelBufferGetBytesPerRowOfPlane(p, k), w = CVPixelBufferGetWidth(p) * (CVPixelBufferGetPixelFormatType(p) >> 24 == 'x' ? 2 : 1); for (size_t y = 0; y < CVPixelBufferGetHeightOfPlane(p, k); y++) for (size_t x = 0; x < w; x++) h = (h ^ s[y * r + x]) * 1099511628211ull; } CVPixelBufferUnlockBaseAddress(p, 1); fprintf(hf, "%.3f %llx\n", CMTimeGetSeconds(t), h); }
int main(int c, char **v) { @autoreleasepool {
	if (strstr(v[1], "+fail")) { int one = 7000; CFDictionaryRef i = (__bridge_retained CFDictionaryRef)@{ @"CMClassImplementationID": @"test.refuses", @"VTIsHardwareAccelerated": @YES, @"VTRating": @(one), @"VTSupportsTiledDecompression": @YES, @"VTSupportedProfileArray": @[ @1, @2, @3, @4 ] }; VTRegisterVideoDecoderWithInfo('hvc1', i, (void *)refuse); }
	if (strstr(v[1], "ours")) heic_tiles_register();
	NSURL *u = [NSURL fileURLWithPath:@(v[2])];
	if (!strncmp(v[1], "video", 5)) { hf = fopen(v[3], "w"); AVURLAsset *a = [AVURLAsset assetWithURL:u]; AVAssetReader *r = [AVAssetReader assetReaderWithAsset:a error:nil]; AVAssetTrack *t = [a tracksWithMediaType:AVMediaTypeVideo][0]; AVAssetReaderTrackOutput *o = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:t outputSettings:nil]; [r addOutput:o]; [r startReading]; VTDecompressionSessionRef s = NULL; VTDecompressionOutputCallbackRecord cb = { got, NULL }; CMSampleBufferRef b; OSStatus st = 0;
		while ((b = [o copyNextSampleBuffer])) { if (CMSampleBufferGetNumSamples(b)) { if (!s) st = VTDecompressionSessionCreate(NULL, CMSampleBufferGetFormatDescription(b), NULL, NULL, &cb, &s); if (st) { printf("create %d\n", (int)st); return 1; } VTDecompressionSessionDecodeFrame(s, b, 0, NULL, NULL); } CFRelease(b); }
		VTDecompressionSessionWaitForAsynchronousFrames(s); fclose(hf); printf("%d frames %d errors tiles=%d\n", frames, errors, heic_tiles_done); return errors || !frames; }
	if (!strcmp(v[1], "ours-fuzz")) { /* FILE COUNT SEED: damaged copies, eight at a time; every one has to end */
		NSData *g = [NSData dataWithContentsOfURL:u]; int n = atoi(v[3]); unsigned seed = atoi(v[4]); __block int pics = 0, none = 0; size_t hv = 0, md = 0; const uint8_t *q = g.bytes; for (size_t k = 0; k + 4 < g.length; k++) { if (!memcmp(q + k, "hvcC", 4) && !hv) hv = k; if (!memcmp(q + k, "mdat", 4) && !md) md = k; }
		dispatch_apply(8, dispatch_get_global_queue(0, 0), ^(size_t th) { unsigned r = seed * 1000 + (unsigned)th; for (int k = 0; k < n / 8; k++) @autoreleasepool { NSMutableData *d = [g mutableCopy]; uint8_t *b = d.mutableBytes; int kind = rand_r(&r) % 5, times = 1 + rand_r(&r) % 12; 
			for (int m = 0; m < times; m++) { size_t at = kind == 0 ? hv + 4 + rand_r(&r) % 110 : kind == 1 ? rand_r(&r) % md : md + 8 + rand_r(&r) % (d.length - md - 8); if (at < d.length) b[at] = rand_r(&r) % 3 ? rand_r(&r) : (uint8_t[]){ 0, 1, 127, 255 }[rand_r(&r) % 4]; } if (kind == 4) d.length = md + rand_r(&r) % (d.length - md);
			CGImageSourceRef s = CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL); CGImageRef i = s ? CGImageSourceCreateImageAtIndex(s, 0, NULL) : NULL; if (i && CGImageGetWidth(i) * CGImageGetHeight(i) < 40000000) { uint8_t px[4 * 64]; CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGContextRef x = CGBitmapContextCreate(px, 8, 8, 8, 32, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast); CGContextDrawImage(x, CGRectMake(0, 0, 8, 8), i); CGContextRelease(x); CGColorSpaceRelease(cs); __sync_fetch_and_add(&pics, 1); } else __sync_fetch_and_add(&none, 1); if (i) CGImageRelease(i); if (s) CFRelease(s); } });
		printf("%d damaged: %d still a picture, %d none, %d tiles decoded: ended\n", n, pics, none, heic_tiles_done); return 0; }
	CGImageSourceRef s = CGImageSourceCreateWithURL((__bridge CFURLRef)u, NULL); CGImageRef i = s ? CGImageSourceCreateImageAtIndex(s, 0, (__bridge CFDictionaryRef)@{ (id)kCGImageSourceShouldCacheImmediately: @YES }) : NULL;
	if (!i) { printf("no picture tiles=%d refused=%d\n", heic_tiles_done, refused); return 3; }
	size_t w = CGImageGetWidth(i), h = CGImageGetHeight(i); NSMutableData *d = [NSMutableData dataWithLength:w * h * 8]; CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
	CGContextRef x = CGBitmapContextCreate(d.mutableBytes, w, h, 16, w * 8, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder16Little); CGContextDrawImage(x, CGRectMake(0, 0, w, h), i); CGContextFlush(x); [d writeToFile:@(v[3]) atomically:NO];
	printf("%zux%zu bpc=%zu alpha=%d status=%d tiles=%d refused=%d\n", w, h, CGImageGetBitsPerComponent(i), CGImageGetAlphaInfo(i), CGImageSourceGetStatusAtIndex(s, 0), heic_tiles_done, refused); return 0; } }

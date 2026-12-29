/*
 * The numbers and layouts in scripts/linux/sdk (Relish's own framework headers) against Apple's: every line here must hold with both. No output = right.
 *   Mac:    for s in iphoneos macosx; do xcrun --sdk $s clang -arch arm64 -fobjc-arc -fsyntax-only -isysroot "$(xcrun --sdk $s --show-sdk-path)" scripts/linux/tests/user-sdk-check.m; done
 *   Linux:  the same after `bash scripts/linux/userland.sh run`
 */
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#include <CoreFoundation/CFPlugInCOM.h>
#include <CoreAudioTypes/CoreAudioTypes.h>
#include <IOKit/IOKitLib.h>
#include <notify.h>
#include <os/log.h>
#define IS(a, b) _Static_assert((long long)(a) == (long long)(b), #a)
#define SIZE(t, n) _Static_assert(sizeof(t) == (n), #t)
#define AT(t, m, n) _Static_assert(offsetof(t, m) == (n), #t "." #m)
IS(kCFStringEncodingMacRoman, 0); IS(kCFStringEncodingISOLatin1, 0x201); IS(kCFStringEncodingASCII, 0x600); IS(kCFStringEncodingUTF8, 0x08000100);
IS(kCFNumberSInt8Type, 1); IS(kCFNumberSInt16Type, 2); IS(kCFNumberSInt32Type, 3); IS(kCFNumberSInt64Type, 4); IS(kCFNumberFloat32Type, 5);
IS(kCFNumberFloat64Type, 6); IS(kCFNumberCharType, 7); IS(kCFNumberShortType, 8); IS(kCFNumberIntType, 9); IS(kCFNumberLongType, 10);
IS(kCFNumberLongLongType, 11); IS(kCFNumberFloatType, 12); IS(kCFNumberDoubleType, 13); IS(kCFNumberCFIndexType, 14);
IS(kCFPropertyListXMLFormat_v1_0, 100); IS(kCFPropertyListBinaryFormat_v1_0, 200); IS(kCFPropertyListImmutable, 0); IS(kCFPropertyListMutableContainers, 1);
IS(kCFPropertyListMutableContainersAndLeaves, 2); IS(kCFCompareLessThan, -1); IS(kCFCompareGreaterThan, 1);
IS(NSASCIIStringEncoding, 1); IS(NSUTF8StringEncoding, 4); IS(NSCaseInsensitiveSearch, 1); IS(NSLiteralSearch, 2); IS(NSBackwardsSearch, 4);
IS(NSAnchoredSearch, 8); IS(NSNumericSearch, 64); IS(NSOrderedAscending, -1); IS(NSOrderedSame, 0); IS(NSOrderedDescending, 1);
IS(NSDataReadingMappedIfSafe, 1); IS(NSDataReadingUncached, 2); IS(NSDataReadingMappedAlways, 8); IS(NSDataWritingAtomic, 1);
IS(NSDataSearchBackwards, 1); IS(NSDataSearchAnchored, 2); IS(NSPropertyListImmutable, 0); IS(NSPropertyListMutableContainers, 1);
IS(NSPropertyListMutableContainersAndLeaves, 2); IS(NSPropertyListXMLFormat_v1_0, 100); IS(NSPropertyListBinaryFormat_v1_0, 200);
IS((HRESULT)S_OK, 0); IS((HRESULT)E_NOINTERFACE, (HRESULT)0x80000004); IS((HRESULT)E_POINTER, (HRESULT)0x80000005); IS((HRESULT)E_UNEXPECTED, (HRESULT)0x8000FFFF);
IS(kAudioFormatLinearPCM, 'lpcm'); IS(kAudioFormatFlagIsFloat, 1); IS(kAudioFormatFlagIsBigEndian, 2); IS(kAudioFormatFlagIsSignedInteger, 4); IS(kAudioFormatFlagIsPacked, 8);
IS(NOTIFY_STATUS_OK, 0); IS(NOTIFY_REUSE, 1);
IS(OS_LOG_TYPE_DEFAULT, 0); IS(OS_LOG_TYPE_INFO, 1); IS(OS_LOG_TYPE_DEBUG, 2); IS(OS_LOG_TYPE_ERROR, 16); IS(OS_LOG_TYPE_FAULT, 17);
SIZE(CFIndex, 8); SIZE(CFTypeID, 8); SIZE(CFRange, 16); SIZE(CFUUIDBytes, 16); SIZE(REFIID, 16); SIZE(ULONG, 4); SIZE(HRESULT, 4);
SIZE(CFArrayCallBacks, 40); SIZE(CFDictionaryKeyCallBacks, 48); SIZE(CFDictionaryValueCallBacks, 40); SIZE(CFSetCallBacks, 48);
SIZE(NSRange, 16); SIZE(NSTimeInterval, 8); SIZE(NSOperatingSystemVersion, 24); SIZE(NSFastEnumerationState, 64); SIZE(CLLocationCoordinate2D, 16);
SIZE(AudioStreamBasicDescription, 40); SIZE(AudioValueRange, 16); SIZE(AudioTimeStamp, 64); SIZE(SMPTETime, 24);
AT(AudioTimeStamp, mHostTime, 8); AT(AudioTimeStamp, mWordClockTime, 24); AT(AudioTimeStamp, mSMPTETime, 32); AT(AudioTimeStamp, mFlags, 56);
AT(AudioStreamBasicDescription, mBytesPerPacket, 16); AT(AudioStreamBasicDescription, mChannelsPerFrame, 28); AT(AudioStreamBasicDescription, mBitsPerChannel, 32);
SIZE(io_object_t, 4); SIZE(io_name_t, 128); SIZE(io_string_t, 512); SIZE(IOOptionBits, 4); SIZE(IOReturn, 4);

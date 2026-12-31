/*
 * CoreFoundation, the part Relish's programs use, for building them without Apple's SDK (scripts/linux/user-sdk.py). Written for relish from the
 * documented interface (MIT). tests/user-sdk-check.m compares the numbers here with Apple's SDK on a Mac.
 */
#ifndef _RELISH_COREFOUNDATION_H
#define _RELISH_COREFOUNDATION_H
#include <sys/types.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <limits.h>
#include <errno.h>
#include <time.h>
#include <MacTypes.h>
#include <TargetConditionals.h>

#ifdef __cplusplus
#define CF_EXPORT extern "C"
#else
#define CF_EXPORT extern
#endif
#define CF_BRIDGED(T) __attribute__((objc_bridge(T)))
#define CF_BRIDGED_MUTABLE(T) __attribute__((objc_bridge_mutable(T)))
#if __has_feature(attribute_cf_returns_retained)
#define CF_RETURNS_RETAINED __attribute__((cf_returns_retained))
#else
#define CF_RETURNS_RETAINED
#endif

typedef signed long CFIndex;
typedef unsigned long CFTypeID, CFOptionFlags, CFHashCode;
typedef double CFTimeInterval, CFAbsoluteTime;
typedef CFIndex CFComparisonResult;
enum { kCFCompareLessThan = -1L, kCFCompareEqualTo = 0, kCFCompareGreaterThan = 1 };
typedef struct { CFIndex location, length; } CFRange;
static inline CFRange CFRangeMake(CFIndex location, CFIndex length) { CFRange r = { location, length }; return r; }

typedef const CF_BRIDGED(id) void *CFTypeRef;
typedef const struct CF_BRIDGED(NSString) __CFString *CFStringRef;
typedef struct CF_BRIDGED_MUTABLE(NSMutableString) __CFString *CFMutableStringRef;
typedef const struct CF_BRIDGED(id) __CFAllocator *CFAllocatorRef;
typedef const struct CF_BRIDGED(NSArray) __CFArray *CFArrayRef;
typedef struct CF_BRIDGED_MUTABLE(NSMutableArray) __CFArray *CFMutableArrayRef;
typedef const struct CF_BRIDGED(NSDictionary) __CFDictionary *CFDictionaryRef;
typedef struct CF_BRIDGED_MUTABLE(NSMutableDictionary) __CFDictionary *CFMutableDictionaryRef;
typedef const struct CF_BRIDGED(NSSet) __CFSet *CFSetRef;
typedef struct CF_BRIDGED_MUTABLE(NSMutableSet) __CFSet *CFMutableSetRef;
typedef const struct CF_BRIDGED(NSData) __CFData *CFDataRef;
typedef struct CF_BRIDGED_MUTABLE(NSMutableData) __CFData *CFMutableDataRef;
typedef const struct CF_BRIDGED(NSNumber) __CFNumber *CFNumberRef;
typedef const struct CF_BRIDGED(NSNumber) __CFBoolean *CFBooleanRef;
typedef const struct CF_BRIDGED(NSURL) __CFURL *CFURLRef;
typedef struct CF_BRIDGED(NSError) __CFError *CFErrorRef;
typedef const struct CF_BRIDGED(id) __CFUUID *CFUUIDRef;
typedef struct CF_BRIDGED_MUTABLE(NSInputStream) __CFReadStream *CFReadStreamRef;
typedef struct CF_BRIDGED_MUTABLE(NSOutputStream) __CFWriteStream *CFWriteStreamRef;
typedef struct CF_BRIDGED_MUTABLE(id) __CFRunLoop *CFRunLoopRef;
typedef CFTypeRef CFPropertyListRef;
typedef CFStringRef CFRunLoopMode;

CF_EXPORT const CFAllocatorRef kCFAllocatorDefault, kCFAllocatorSystemDefault;
CF_EXPORT CFTypeRef CFRetain(CFTypeRef cf);
CF_EXPORT void CFRelease(CFTypeRef cf);
CF_EXPORT Boolean CFEqual(CFTypeRef a, CFTypeRef b);
CF_EXPORT CFTypeID CFGetTypeID(CFTypeRef cf);
CF_EXPORT CFStringRef CFCopyDescription(CFTypeRef cf);
CF_EXPORT CFStringRef CFCopyTypeIDDescription(CFTypeID type);

/* strings */
typedef uint32_t CFStringEncoding;
enum { kCFStringEncodingMacRoman = 0, kCFStringEncodingISOLatin1 = 0x0201, kCFStringEncodingASCII = 0x0600, kCFStringEncodingUTF8 = 0x08000100 };
typedef CFOptionFlags CFStringCompareFlags;
#define CFSTR(s) ((CFStringRef)__builtin___CFStringMakeConstantString("" s ""))
CF_EXPORT CFTypeID CFStringGetTypeID(void);
CF_EXPORT CFStringRef CFStringCreateWithCString(CFAllocatorRef a, const char *s, CFStringEncoding e);
CF_EXPORT CFStringRef CFStringCreateWithFormat(CFAllocatorRef a, CFDictionaryRef options, CFStringRef format, ...) __attribute__((format(CFString, 3, 4)));
CF_EXPORT CFIndex CFStringGetLength(CFStringRef s);
CF_EXPORT Boolean CFStringGetCString(CFStringRef s, char *buffer, CFIndex size, CFStringEncoding e);
CF_EXPORT const char *CFStringGetCStringPtr(CFStringRef s, CFStringEncoding e);
CF_EXPORT CFIndex CFStringGetBytes(CFStringRef s, CFRange range, CFStringEncoding e, UInt8 loss, Boolean external, UInt8 *buffer, CFIndex max, CFIndex *used);
CF_EXPORT CFComparisonResult CFStringCompare(CFStringRef a, CFStringRef b, CFStringCompareFlags how);

/* arrays, dictionaries, sets */
typedef struct {
	CFIndex version;
	const void *(*retain)(CFAllocatorRef a, const void *v);
	void (*release)(CFAllocatorRef a, const void *v);
	CFStringRef (*copyDescription)(const void *v);
	Boolean (*equal)(const void *a, const void *b);
} CFArrayCallBacks;
typedef CFArrayCallBacks CFDictionaryValueCallBacks;
typedef struct {
	CFIndex version;
	const void *(*retain)(CFAllocatorRef a, const void *v);
	void (*release)(CFAllocatorRef a, const void *v);
	CFStringRef (*copyDescription)(const void *v);
	Boolean (*equal)(const void *a, const void *b);
	CFHashCode (*hash)(const void *v);
} CFDictionaryKeyCallBacks;
typedef CFDictionaryKeyCallBacks CFSetCallBacks;
typedef CFComparisonResult (*CFComparatorFunction)(const void *a, const void *b, void *context);
typedef void (*CFDictionaryApplierFunction)(const void *key, const void *value, void *context);
CF_EXPORT const CFArrayCallBacks kCFTypeArrayCallBacks;
CF_EXPORT const CFDictionaryKeyCallBacks kCFTypeDictionaryKeyCallBacks;
CF_EXPORT const CFDictionaryValueCallBacks kCFTypeDictionaryValueCallBacks;
CF_EXPORT const CFSetCallBacks kCFTypeSetCallBacks;
CF_EXPORT CFTypeID CFArrayGetTypeID(void);
CF_EXPORT CFArrayRef CFArrayCreate(CFAllocatorRef a, const void **values, CFIndex n, const CFArrayCallBacks *cb);
CF_EXPORT CFMutableArrayRef CFArrayCreateMutable(CFAllocatorRef a, CFIndex capacity, const CFArrayCallBacks *cb);
CF_EXPORT CFIndex CFArrayGetCount(CFArrayRef a);
CF_EXPORT const void *CFArrayGetValueAtIndex(CFArrayRef a, CFIndex i);
CF_EXPORT void CFArrayAppendValue(CFMutableArrayRef a, const void *v);
CF_EXPORT void CFArraySortValues(CFMutableArrayRef a, CFRange range, CFComparatorFunction f, void *context);
CF_EXPORT CFTypeID CFDictionaryGetTypeID(void);
CF_EXPORT CFDictionaryRef CFDictionaryCreate(CFAllocatorRef a, const void **keys, const void **values, CFIndex n, const CFDictionaryKeyCallBacks *k,
    const CFDictionaryValueCallBacks *v);
CF_EXPORT CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef a, CFIndex capacity, const CFDictionaryKeyCallBacks *k,
    const CFDictionaryValueCallBacks *v);
CF_EXPORT CFMutableDictionaryRef CFDictionaryCreateMutableCopy(CFAllocatorRef a, CFIndex capacity, CFDictionaryRef d);
CF_EXPORT CFIndex CFDictionaryGetCount(CFDictionaryRef d);
CF_EXPORT Boolean CFDictionaryContainsKey(CFDictionaryRef d, const void *key);
CF_EXPORT const void *CFDictionaryGetValue(CFDictionaryRef d, const void *key);
CF_EXPORT Boolean CFDictionaryGetValueIfPresent(CFDictionaryRef d, const void *key, const void **value);
CF_EXPORT void CFDictionaryGetKeysAndValues(CFDictionaryRef d, const void **keys, const void **values);
CF_EXPORT void CFDictionaryApplyFunction(CFDictionaryRef d, CFDictionaryApplierFunction f, void *context);
CF_EXPORT void CFDictionarySetValue(CFMutableDictionaryRef d, const void *key, const void *value);
CF_EXPORT void CFDictionaryRemoveValue(CFMutableDictionaryRef d, const void *key);
CF_EXPORT CFMutableSetRef CFSetCreateMutable(CFAllocatorRef a, CFIndex capacity, const CFSetCallBacks *cb);
CF_EXPORT void CFSetAddValue(CFMutableSetRef s, const void *v);
CF_EXPORT Boolean CFSetContainsValue(CFSetRef s, const void *v);

/* data, numbers */
CF_EXPORT CFTypeID CFDataGetTypeID(void);
CF_EXPORT CFDataRef CFDataCreate(CFAllocatorRef a, const UInt8 *bytes, CFIndex n);
CF_EXPORT CFMutableDataRef CFDataCreateMutableCopy(CFAllocatorRef a, CFIndex capacity, CFDataRef d);
CF_EXPORT CFIndex CFDataGetLength(CFDataRef d);
CF_EXPORT const UInt8 *CFDataGetBytePtr(CFDataRef d);
CF_EXPORT UInt8 *CFDataGetMutableBytePtr(CFMutableDataRef d);
typedef CFIndex CFNumberType;
enum {
	kCFNumberSInt8Type = 1, kCFNumberSInt16Type = 2, kCFNumberSInt32Type = 3, kCFNumberSInt64Type = 4, kCFNumberFloat32Type = 5,
	kCFNumberFloat64Type = 6, kCFNumberCharType = 7, kCFNumberShortType = 8, kCFNumberIntType = 9, kCFNumberLongType = 10,
	kCFNumberLongLongType = 11, kCFNumberFloatType = 12, kCFNumberDoubleType = 13, kCFNumberCFIndexType = 14,
};
CF_EXPORT const CFBooleanRef kCFBooleanTrue, kCFBooleanFalse;
CF_EXPORT CFTypeID CFBooleanGetTypeID(void);
CF_EXPORT Boolean CFBooleanGetValue(CFBooleanRef b);
CF_EXPORT CFTypeID CFNumberGetTypeID(void);
CF_EXPORT CFNumberRef CFNumberCreate(CFAllocatorRef a, CFNumberType type, const void *value);
CF_EXPORT Boolean CFNumberGetValue(CFNumberRef n, CFNumberType type, void *value);
CF_EXPORT Boolean CFNumberIsFloatType(CFNumberRef n);

/* files, property lists, preferences */
CF_EXPORT CFURLRef CFURLCreateFromFileSystemRepresentation(CFAllocatorRef a, const UInt8 *path, CFIndex n, Boolean directory);
CF_EXPORT CFReadStreamRef CFReadStreamCreateWithFile(CFAllocatorRef a, CFURLRef u);
CF_EXPORT Boolean CFReadStreamOpen(CFReadStreamRef s);
CF_EXPORT void CFReadStreamClose(CFReadStreamRef s);
CF_EXPORT CFWriteStreamRef CFWriteStreamCreateWithFile(CFAllocatorRef a, CFURLRef u);
CF_EXPORT Boolean CFWriteStreamOpen(CFWriteStreamRef s);
CF_EXPORT void CFWriteStreamClose(CFWriteStreamRef s);
typedef CFIndex CFPropertyListFormat;
enum { kCFPropertyListOpenStepFormat = 1, kCFPropertyListXMLFormat_v1_0 = 100, kCFPropertyListBinaryFormat_v1_0 = 200 };
enum { kCFPropertyListImmutable = 0, kCFPropertyListMutableContainers = 1, kCFPropertyListMutableContainersAndLeaves = 2 };
CF_EXPORT CFPropertyListRef CFPropertyListCreateWithData(CFAllocatorRef a, CFDataRef d, CFOptionFlags options, CFPropertyListFormat *format, CFErrorRef *e);
CF_EXPORT CFPropertyListRef CFPropertyListCreateWithStream(CFAllocatorRef a, CFReadStreamRef s, CFIndex n, CFOptionFlags options,
    CFPropertyListFormat *format, CFErrorRef *e);
CF_EXPORT CFIndex CFPropertyListWrite(CFPropertyListRef p, CFWriteStreamRef s, CFPropertyListFormat format, CFOptionFlags options, CFErrorRef *e);
CF_EXPORT CFDataRef CFPropertyListCreateData(CFAllocatorRef a, CFPropertyListRef p, CFPropertyListFormat format, CFOptionFlags options, CFErrorRef *e);
CF_EXPORT const CFStringRef kCFPreferencesAnyHost, kCFPreferencesCurrentHost, kCFPreferencesAnyUser, kCFPreferencesCurrentUser;
CF_EXPORT void CFPreferencesSetValue(CFStringRef key, CFPropertyListRef value, CFStringRef app, CFStringRef user, CFStringRef host);
CF_EXPORT Boolean CFPreferencesSynchronize(CFStringRef app, CFStringRef user, CFStringRef host);

/* run loops */
CF_EXPORT const CFRunLoopMode kCFRunLoopDefaultMode;
CF_EXPORT CFRunLoopRef CFRunLoopGetCurrent(void);
CF_EXPORT void CFRunLoopRun(void);
CF_EXPORT int32_t CFRunLoopRunInMode(CFRunLoopMode mode, CFTimeInterval seconds, Boolean once);
CF_EXPORT CFRunLoopMode CFRunLoopCopyCurrentMode(CFRunLoopRef r);

/* UUIDs */
typedef struct {
	UInt8 byte0, byte1, byte2, byte3, byte4, byte5, byte6, byte7, byte8, byte9, byte10, byte11, byte12, byte13, byte14, byte15;
} CFUUIDBytes;
CF_EXPORT CFUUIDRef CFUUIDCreateFromUUIDBytes(CFAllocatorRef a, CFUUIDBytes b);
CF_EXPORT CFUUIDRef CFUUIDGetConstantUUIDWithBytes(CFAllocatorRef a, UInt8 b0, UInt8 b1, UInt8 b2, UInt8 b3, UInt8 b4, UInt8 b5, UInt8 b6, UInt8 b7,
    UInt8 b8, UInt8 b9, UInt8 b10, UInt8 b11, UInt8 b12, UInt8 b13, UInt8 b14, UInt8 b15);
#endif

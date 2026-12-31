/*
 * Foundation, the part Relish's programs use, for building them without Apple's SDK (scripts/linux/user-sdk.py). Written for relish from the
 * documented interface (MIT). tests/user-sdk-check.m compares the numbers and types here with Apple's SDK on a Mac.
 * A method that is missing here is a compile error, never a wrong call: add it.
 */
#ifndef _RELISH_FOUNDATION_H
#define _RELISH_FOUNDATION_H
#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <objc/NSObject.h>
#ifndef MIN
#define MIN(a, b) ({ __typeof__(a) _a = (a); __typeof__(b) _b = (b); _a < _b ? _a : _b; })
#define MAX(a, b) ({ __typeof__(a) _a = (a); __typeof__(b) _b = (b); _a < _b ? _b : _a; })
#endif
#define NS_FORMAT(a, b) __attribute__((format(NSString, a, b)))

typedef double NSTimeInterval;
typedef unsigned short unichar;
typedef struct _NSRange { NSUInteger location, length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger location, NSUInteger length) { NSRange r = { location, length }; return r; }
static inline NSUInteger NSMaxRange(NSRange r) { return r.location + r.length; }
static const NSInteger NSNotFound = NSIntegerMax;
typedef NSInteger NSComparisonResult;
enum { NSOrderedAscending = -1L, NSOrderedSame, NSOrderedDescending };
typedef struct { NSInteger majorVersion, minorVersion, patchVersion; } NSOperatingSystemVersion;
@class NSString, NSArray<__covariant T>, NSDictionary<__covariant K, __covariant V>, NSData, NSDate, NSError, NSURL, NSSet<__covariant T>, NSCharacterSet;
extern Class NSClassFromString(NSString *name);
extern void NSLog(NSString *format, ...) NS_FORMAT(1, 2);
static inline id CFBridgingRelease(CFTypeRef __attribute__((cf_consumed)) x) { return (__bridge_transfer id)x; }

@protocol NSCopying
- (id)copyWithZone:(struct _NSZone *)zone;
@end
@protocol NSMutableCopying
- (id)mutableCopyWithZone:(struct _NSZone *)zone;
@end
typedef struct { unsigned long state; id __unsafe_unretained *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;
@protocol NSFastEnumeration
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained [])buffer count:(NSUInteger)n;
@end

typedef NSUInteger NSStringEncoding, NSStringCompareOptions;
enum { NSASCIIStringEncoding = 1, NSUTF8StringEncoding = 4 };
enum { NSCaseInsensitiveSearch = 1, NSLiteralSearch = 2, NSBackwardsSearch = 4, NSAnchoredSearch = 8, NSNumericSearch = 64 };
@interface NSString : NSObject <NSCopying, NSMutableCopying>
@property (readonly) NSUInteger length;
+ (instancetype)string;
+ (instancetype)stringWithUTF8String:(const char *)s;
+ (instancetype)stringWithFormat:(NSString *)format, ... NS_FORMAT(1, 2);
+ (instancetype)stringWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)e error:(NSError **)error;
- (instancetype)initWithFormat:(NSString *)format, ... NS_FORMAT(1, 2);
- (instancetype)initWithFormat:(NSString *)format arguments:(va_list)a NS_FORMAT(1, 0);
- (instancetype)initWithData:(NSData *)d encoding:(NSStringEncoding)e;
- (instancetype)initWithBytes:(const void *)b length:(NSUInteger)n encoding:(NSStringEncoding)e;
@property (readonly) const char *UTF8String __attribute__((objc_returns_inner_pointer));
@property (readonly) const char *fileSystemRepresentation __attribute__((objc_returns_inner_pointer));
@property (readonly, copy) NSString *lowercaseString, *lastPathComponent, *pathExtension, *stringByDeletingPathExtension, *stringByDeletingLastPathComponent;
@property (readonly) NSInteger integerValue;
@property (readonly) int intValue;
@property (readonly) BOOL boolValue;
@property (readonly) double doubleValue;
- (BOOL)isEqualToString:(NSString *)s;
- (BOOL)hasPrefix:(NSString *)s;
- (BOOL)hasSuffix:(NSString *)s;
- (BOOL)containsString:(NSString *)s;
- (NSComparisonResult)compare:(NSString *)s;
- (NSComparisonResult)compare:(NSString *)s options:(NSStringCompareOptions)o;
- (NSComparisonResult)localizedCaseInsensitiveCompare:(NSString *)s;
- (NSRange)rangeOfString:(NSString *)s;
- (NSRange)rangeOfString:(NSString *)s options:(NSStringCompareOptions)o;
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)s;
- (NSString *)substringToIndex:(NSUInteger)i;
- (NSString *)substringFromIndex:(NSUInteger)i;
- (NSString *)substringWithRange:(NSRange)r;
- (NSString *)stringByAppendingString:(NSString *)s;
- (NSString *)stringByAppendingFormat:(NSString *)format, ... NS_FORMAT(1, 2);
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
- (NSString *)stringByReplacingOccurrencesOfString:(NSString *)a withString:(NSString *)b;
- (NSString *)stringByTrimmingCharactersInSet:(NSCharacterSet *)s;
- (NSArray<NSString *> *)componentsSeparatedByString:(NSString *)s;
- (NSArray<NSString *> *)componentsSeparatedByCharactersInSet:(NSCharacterSet *)s;
- (NSData *)dataUsingEncoding:(NSStringEncoding)e;
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically encoding:(NSStringEncoding)e error:(NSError **)error;
@end
@interface NSMutableString : NSString
- (void)appendString:(NSString *)s;
- (void)appendFormat:(NSString *)format, ... NS_FORMAT(1, 2);
@end
@interface NSCharacterSet : NSObject
@property (readonly, class, copy) NSCharacterSet *newlineCharacterSet, *whitespaceCharacterSet, *whitespaceAndNewlineCharacterSet;
+ (NSCharacterSet *)characterSetWithCharactersInString:(NSString *)s;
@property (readonly, copy) NSCharacterSet *invertedSet;
@end

@interface NSValue : NSObject <NSCopying>
@end
@interface NSNumber : NSValue
+ (NSNumber *)numberWithChar:(char)v;
+ (NSNumber *)numberWithUnsignedChar:(unsigned char)v;
+ (NSNumber *)numberWithShort:(short)v;
+ (NSNumber *)numberWithUnsignedShort:(unsigned short)v;
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)v;
+ (NSNumber *)numberWithLong:(long)v;
+ (NSNumber *)numberWithUnsignedLong:(unsigned long)v;
+ (NSNumber *)numberWithLongLong:(long long)v;
+ (NSNumber *)numberWithUnsignedLongLong:(unsigned long long)v;
+ (NSNumber *)numberWithFloat:(float)v;
+ (NSNumber *)numberWithDouble:(double)v;
+ (NSNumber *)numberWithBool:(BOOL)v;
+ (NSNumber *)numberWithInteger:(NSInteger)v;
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v;
@property (readonly) int intValue;
@property (readonly) unsigned int unsignedIntValue;
@property (readonly) long long longLongValue;
@property (readonly) unsigned long long unsignedLongLongValue;
@property (readonly) float floatValue;
@property (readonly) double doubleValue;
@property (readonly) BOOL boolValue;
@property (readonly) NSInteger integerValue;
@property (readonly) NSUInteger unsignedIntegerValue;
@end

@interface NSArray<__covariant T> : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
@property (readonly) NSUInteger count;
@property (readonly) T firstObject, lastObject;
+ (instancetype)array;
+ (instancetype)arrayWithObjects:(const T [])o count:(NSUInteger)n;
- (T)objectAtIndex:(NSUInteger)i;
- (T)objectAtIndexedSubscript:(NSUInteger)i;
- (BOOL)containsObject:(T)o;
- (NSArray<T> *)arrayByAddingObject:(T)o;
- (NSArray<T> *)arrayByAddingObjectsFromArray:(NSArray<T> *)a;
- (NSArray<T> *)subarrayWithRange:(NSRange)r;
- (NSArray<T> *)sortedArrayUsingSelector:(SEL)s;
- (NSString *)componentsJoinedByString:(NSString *)s;
@end
@interface NSMutableArray<T> : NSArray<T>
- (void)addObject:(T)o;
- (void)addObjectsFromArray:(NSArray<T> *)a;
- (void)removeObject:(T)o;
- (void)removeLastObject;
- (void)removeAllObjects;
- (void)setObject:(T)o atIndexedSubscript:(NSUInteger)i;
@end
@interface NSDictionary<__covariant K, __covariant V> : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
@property (readonly) NSUInteger count;
@property (readonly, copy) NSArray<K> *allKeys;
@property (readonly, copy) NSArray<V> *allValues;
+ (instancetype)dictionary;
+ (instancetype)dictionaryWithObjects:(const V [])o forKeys:(const K <NSCopying> [])k count:(NSUInteger)n;
+ (NSDictionary *)dictionaryWithContentsOfFile:(NSString *)path;
- (V)objectForKey:(K)k;
- (V)objectForKeyedSubscript:(K)k;
@end
@interface NSMutableDictionary<K, V> : NSDictionary<K, V>
- (void)setObject:(V)o forKey:(K <NSCopying>)k;
- (void)setObject:(V)o forKeyedSubscript:(K <NSCopying>)k;
- (void)removeObjectForKey:(K)k;
- (void)addEntriesFromDictionary:(NSDictionary<K, V> *)d;
@end
@interface NSSet<__covariant T> : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
@property (readonly) NSUInteger count;
@property (readonly, copy) NSArray<T> *allObjects;
+ (instancetype)set;
+ (instancetype)setWithObject:(T)o;
- (BOOL)containsObject:(T)o;
@end
@interface NSMutableSet<T> : NSSet<T>
- (void)addObject:(T)o;
@end
@interface NSOrderedSet<__covariant T> : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
@property (readonly) NSUInteger count;
@property (readonly, strong) NSArray<T> *array;
+ (instancetype)orderedSet;
+ (instancetype)orderedSetWithObject:(T)o;
@end
@interface NSMutableOrderedSet<T> : NSOrderedSet<T>
- (void)addObject:(T)o;
- (void)addObjectsFromArray:(NSArray<T> *)a;
@end

typedef NSUInteger NSDataReadingOptions, NSDataWritingOptions, NSDataSearchOptions;
enum { NSDataReadingMappedIfSafe = 1, NSDataReadingUncached = 2, NSDataReadingMappedAlways = 8 };
enum { NSDataWritingAtomic = 1 };
enum { NSDataSearchBackwards = 1, NSDataSearchAnchored = 2 };
@interface NSData : NSObject <NSCopying, NSMutableCopying>
@property (readonly) NSUInteger length;
@property (readonly) const void *bytes __attribute__((objc_returns_inner_pointer));
+ (instancetype)data;
+ (instancetype)dataWithBytes:(const void *)b length:(NSUInteger)n;
+ (instancetype)dataWithContentsOfFile:(NSString *)path;
+ (instancetype)dataWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)o error:(NSError **)error;
- (NSRange)rangeOfData:(NSData *)d options:(NSDataSearchOptions)o range:(NSRange)r;
- (NSData *)subdataWithRange:(NSRange)r;
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically;
- (BOOL)writeToFile:(NSString *)path options:(NSDataWritingOptions)o error:(NSError **)error;
@end
@interface NSMutableData : NSData
@property (readonly) void *mutableBytes __attribute__((objc_returns_inner_pointer));
- (void)appendBytes:(const void *)b length:(NSUInteger)n;
- (void)appendData:(NSData *)d;
@end
@interface NSDate : NSObject <NSCopying>
+ (instancetype)date;
+ (instancetype)dateWithTimeIntervalSinceNow:(NSTimeInterval)s;
@property (class, readonly) NSTimeInterval timeIntervalSinceReferenceDate;
@property (readonly) NSTimeInterval timeIntervalSinceNow, timeIntervalSince1970;
@end
@interface NSError : NSObject <NSCopying>
+ (instancetype)errorWithDomain:(NSString *)domain code:(NSInteger)code userInfo:(NSDictionary *)info;
@property (readonly) NSInteger code;
@property (readonly, copy) NSString *domain, *localizedDescription;
@end
@interface NSURL : NSObject <NSCopying>
+ (NSURL *)fileURLWithPath:(NSString *)path;
+ (instancetype)URLWithString:(NSString *)s;
@property (readonly, copy) NSString *path, *absoluteString;
@end
@interface NSFileManager : NSObject
@property (class, readonly, strong) NSFileManager *defaultManager;
- (BOOL)fileExistsAtPath:(NSString *)path;
- (BOOL)removeItemAtPath:(NSString *)path error:(NSError **)error;
- (BOOL)createDirectoryAtPath:(NSString *)path withIntermediateDirectories:(BOOL)all attributes:(NSDictionary *)a error:(NSError **)error;
- (NSArray<NSString *> *)contentsOfDirectoryAtPath:(NSString *)path error:(NSError **)error;
@end
@interface NSProcessInfo : NSObject
@property (class, readonly, strong) NSProcessInfo *processInfo;
@property (readonly) NSOperatingSystemVersion operatingSystemVersion;
@property (readonly, getter=isLowPowerModeEnabled) BOOL lowPowerModeEnabled;
@end
@interface NSRunLoop : NSObject
@property (class, readonly, strong) NSRunLoop *currentRunLoop, *mainRunLoop;
- (void)run;
- (void)runUntilDate:(NSDate *)d;
@end
typedef NSUInteger NSPropertyListFormat, NSPropertyListReadOptions, NSPropertyListWriteOptions;
enum { NSPropertyListXMLFormat_v1_0 = 100, NSPropertyListBinaryFormat_v1_0 = 200 };
enum { NSPropertyListImmutable = 0, NSPropertyListMutableContainers = 1, NSPropertyListMutableContainersAndLeaves = 2 };
@interface NSPropertyListSerialization : NSObject
+ (NSData *)dataWithPropertyList:(id)p format:(NSPropertyListFormat)f options:(NSPropertyListWriteOptions)o error:(NSError **)error;
+ (id)propertyListWithData:(NSData *)d options:(NSPropertyListReadOptions)o format:(NSPropertyListFormat *)f error:(NSError **)error;
@end
#endif

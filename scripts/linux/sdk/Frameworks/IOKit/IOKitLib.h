/* IOKit for programs, the part Relish's use. Written for relish (MIT); iPhoneOS and macOS. */
#ifndef _RELISH_IOKITLIB_H
#define _RELISH_IOKITLIB_H
#include <mach/mach.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOReturn.h>
typedef mach_port_t io_object_t, io_service_t, io_registry_entry_t, io_iterator_t, io_connect_t;
typedef char io_name_t[128], io_string_t[512];
typedef uint32_t IOOptionBits;
#define IO_OBJECT_NULL ((io_object_t)0)
#define kIOServicePlane "IOService"
#define kIODeviceTreePlane "IODeviceTree"
#define kIOMasterPortDefault MACH_PORT_NULL
__BEGIN_DECLS
extern const mach_port_t kIOMainPortDefault;
kern_return_t IOObjectRelease(io_object_t o);
kern_return_t IOObjectGetClass(io_object_t o, io_name_t name);
CFMutableDictionaryRef IOServiceMatching(const char *name) CF_RETURNS_RETAINED;
CFMutableDictionaryRef IOServiceNameMatching(const char *name) CF_RETURNS_RETAINED;
io_service_t IOServiceGetMatchingService(mach_port_t main, CFDictionaryRef matching);
kern_return_t IOServiceGetMatchingServices(mach_port_t main, CFDictionaryRef matching, io_iterator_t *it);
io_object_t IOIteratorNext(io_iterator_t it);
kern_return_t IOServiceOpen(io_service_t s, task_port_t task, uint32_t type, io_connect_t *c);
kern_return_t IOServiceClose(io_connect_t c);
io_registry_entry_t IORegistryEntryFromPath(mach_port_t main, const io_string_t path);
CFTypeRef IORegistryEntryCreateCFProperty(io_registry_entry_t e, CFStringRef key, CFAllocatorRef a, IOOptionBits options);
kern_return_t IORegistryEntryCreateCFProperties(io_registry_entry_t e, CFMutableDictionaryRef *p, CFAllocatorRef a, IOOptionBits options);
kern_return_t IORegistryEntrySetCFProperties(io_registry_entry_t e, CFTypeRef p);
kern_return_t IOConnectCallStructMethod(mach_port_t c, uint32_t selector, const void *in, size_t inn, void *out, size_t *outn);
kern_return_t IOConnectCallScalarMethod(mach_port_t c, uint32_t selector, const uint64_t *in, uint32_t inn, uint64_t *out, uint32_t *outn);
__END_DECLS
#endif

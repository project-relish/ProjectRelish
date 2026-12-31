/* os_log(3), the part Relish's programs use. Written for relish (MIT); the compiler lays out the message, libSystem has the functions. */
#ifndef _RELISH_OS_LOG_H
#define _RELISH_OS_LOG_H
#include <stdbool.h>
#include <stdint.h>
#include <os/object.h>
#if OS_OBJECT_USE_OBJC
OS_OBJECT_DECL(os_log);
#else
typedef struct os_log_s *os_log_t;
#endif
typedef uint8_t os_log_type_t;
enum { OS_LOG_TYPE_DEFAULT = 0x00, OS_LOG_TYPE_INFO = 0x01, OS_LOG_TYPE_DEBUG = 0x02, OS_LOG_TYPE_ERROR = 0x10, OS_LOG_TYPE_FAULT = 0x11 };
__BEGIN_DECLS
extern struct os_log_s _os_log_default;
extern struct mach_header __dso_handle;
#if OS_OBJECT_USE_OBJC && __has_feature(objc_arc)
#define OS_LOG_DEFAULT ((__bridge os_log_t)&(_os_log_default))
#else
#define OS_LOG_DEFAULT ((os_log_t)&(_os_log_default))
#endif
os_log_t os_log_create(const char *subsystem, const char *category);
bool os_log_type_enabled(os_log_t log, os_log_type_t type);
void _os_log_impl(void *dso, os_log_t log, os_log_type_t type, const char *format, uint8_t *buf, uint32_t size);
__END_DECLS
#define os_log_with_type(log, type, format, ...) __extension__({ \
	os_log_t _l = (log); os_log_type_t _t = (type); \
	if (os_log_type_enabled(_l, _t)) { \
		static const char _f[] __attribute__((section("__TEXT,__oslogstring,cstring_literals"))) = format; \
		uint8_t _Alignas(16) _b[__builtin_os_log_format_buffer_size(format, ##__VA_ARGS__)]; \
		_os_log_impl((void *)&__dso_handle, _l, _t, _f, (uint8_t *)__builtin_os_log_format(_b, format, ##__VA_ARGS__), (uint32_t)sizeof(_b)); \
	} })
#define os_log(log, format, ...) os_log_with_type(log, OS_LOG_TYPE_DEFAULT, format, ##__VA_ARGS__)
#define os_log_info(log, format, ...) os_log_with_type(log, OS_LOG_TYPE_INFO, format, ##__VA_ARGS__)
#define os_log_debug(log, format, ...) os_log_with_type(log, OS_LOG_TYPE_DEBUG, format, ##__VA_ARGS__)
#define os_log_error(log, format, ...) os_log_with_type(log, OS_LOG_TYPE_ERROR, format, ##__VA_ARGS__)
#define os_log_fault(log, format, ...) os_log_with_type(log, OS_LOG_TYPE_FAULT, format, ##__VA_ARGS__)
#endif

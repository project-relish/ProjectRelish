/* notify(3), the part Relish's programs use. Written for relish (MIT); the functions are in libSystem. */
#ifndef _RELISH_NOTIFY_H
#define _RELISH_NOTIFY_H
#include <stdint.h>
#include <mach/mach.h>
#define NOTIFY_STATUS_OK 0
#define NOTIFY_STATUS_FAILED 1000000
#define NOTIFY_REUSE 0x00000001
#ifdef __BLOCKS__
#include <dispatch/dispatch.h>
#endif
__BEGIN_DECLS
uint32_t notify_post(const char *name);
uint32_t notify_register_check(const char *name, int *token);
uint32_t notify_register_signal(const char *name, int sig, int *token);
uint32_t notify_register_file_descriptor(const char *name, int *fd, int flags, int *token);
uint32_t notify_check(int token, int *check);
uint32_t notify_cancel(int token);
uint32_t notify_set_state(int token, uint64_t state);
uint32_t notify_get_state(int token, uint64_t *state);
#ifdef __BLOCKS__
typedef void (^notify_handler_t)(int token);
uint32_t notify_register_dispatch(const char *name, int *token, dispatch_queue_t queue, notify_handler_t handler);
#endif
__END_DECLS
#endif

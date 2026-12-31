/* IOKit's results, the part Relish's programs use. Written for relish (MIT). */
#ifndef _RELISH_IORETURN_H
#define _RELISH_IORETURN_H
#include <mach/error.h>
#include <mach/kern_return.h>
typedef kern_return_t IOReturn;
#define kIOReturnSuccess KERN_SUCCESS
#define iokit_common_err(e) ((IOReturn)(err_system(0x38) | err_sub(0) | (e)))
#define kIOReturnError iokit_common_err(0x2bc)
#define kIOReturnBadArgument iokit_common_err(0x2c2)
#define kIOReturnUnsupported iokit_common_err(0x2c7)
#endif

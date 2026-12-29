/* The COM part of CFPlugIn that an audio driver's interface starts with. Written for relish (MIT). */
#ifndef _RELISH_CFPLUGINCOM_H
#define _RELISH_CFPLUGINCOM_H
#include <CoreFoundation/CoreFoundation.h>
typedef SInt32 HRESULT;
typedef UInt32 ULONG;
typedef void *LPVOID;
typedef CFUUIDBytes REFIID;
#define S_OK ((HRESULT)0)
#define E_UNEXPECTED ((HRESULT)0x8000FFFF)
#define E_NOTIMPL ((HRESULT)0x80000001)
#define E_NOINTERFACE ((HRESULT)0x80000004)
#define E_POINTER ((HRESULT)0x80000005)
#define SUCCEEDED(r) ((HRESULT)(r) >= 0)
#define FAILED(r) ((HRESULT)(r) < 0)
#define STDMETHODCALLTYPE
#define IUNKNOWN_C_GUTS void *_reserved; \
	HRESULT (STDMETHODCALLTYPE *QueryInterface)(void *self, REFIID iid, LPVOID *out); \
	ULONG (STDMETHODCALLTYPE *AddRef)(void *self); \
	ULONG (STDMETHODCALLTYPE *Release)(void *self)
#define IUnknownUUID CFUUIDGetConstantUUIDWithBytes(NULL, 0, 0, 0, 0, 0, 0, 0, 0, 0xC0, 0, 0, 0, 0, 0, 0, 0x46)
#endif

/*
 * In front of every kernel source on Linux (scripts/linux/bin/clang).
 *
 * Apple's clang can describe a type's layout (which 8-byte pieces hold pointers, which plain data); XNU's kalloc uses it to
 * keep the two apart in different heaps. No other clang can, so here every type counts as holding both: nothing is put
 * in the data-only heap by its type, and types share zones by size only. That costs some of the kernel's hardening
 * against memory bugs, not function. HakiOS builds its kernels this way too (CREDITS.md).
 */
#if !defined(__ASSEMBLER__) && !__has_builtin(__builtin_xnu_type_signature)
#define RELISH_NO_TYPE_BUILTINS 1
#define __builtin_xnu_type_signature(type) "12"
#define __builtin_xnu_type_summary(type) ((1u << 1) | (1u << 2))        /* KT_GRANULE_POINTER, KT_GRANULE_DATA */
#ifdef __cplusplus
#define __builtin_xnu_types_compatible(a, b) __is_same(a, b)
#else
#define __builtin_xnu_types_compatible(a, b) __builtin_types_compatible_p(a, b)
#endif
#endif

/* arm64e (our kexts): Apple's __ptrauth takes options after the first three arguments, the others' does not */
#if !defined(__ASSEMBLER__) && !defined(__apple_build_version__) && __has_feature(ptrauth_qualifier)
#define __ptrauth(key, address, extra, ...) __ptrauth(key, address, extra)
#endif

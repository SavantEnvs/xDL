/*
 * Stand-in for bionic's <android/api-level.h> so xDL builds on Linux/glibc for fuzzing.
 * Force-included (-include) into every xDL translation unit by mayhem/build.sh; upstream
 * sources are unchanged. API level 29 (Android 10 / Q) selects the 8-argument
 * XzUnpacker_Code() in xdl_lzma.c, which matches the LZMA SDK the image installs at
 * /system/lib64/liblzma.so.
 */
#pragma once
#define __ANDROID_API__ 29
#define __ANDROID_API_J__ 16
#define __ANDROID_API_L__ 21
#define __ANDROID_API_L_MR1__ 22
#define __ANDROID_API_M__ 23
#define __ANDROID_API_N__ 24
#define __ANDROID_API_N_MR1__ 25
#define __ANDROID_API_O__ 26
#define __ANDROID_API_O_MR1__ 27
#define __ANDROID_API_P__ 28
#define __ANDROID_API_Q__ 29
#define __ANDROID_API_R__ 30
static inline int android_get_device_api_level(void) { return 29; }
/* bionic's <elf.h> has ELF_ST_TYPE; glibc only has the sized variants. */
#ifndef ELF_ST_TYPE
#define ELF_ST_TYPE(x) ELF64_ST_TYPE(x)
#endif

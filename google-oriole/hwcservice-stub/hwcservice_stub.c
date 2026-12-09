// SPDX-License-Identifier: Apache-2.0
//
// Replacement for /vendor/lib64/libExynosHWCService.so on the Pixel 6 (gs101) under Halium.
//
// Why: when hwcomposer starts, the original creates a binder service
// (ExynosHWCService, a control/debug interface for Pixel tools). Under
// Halium 16 its singleton pointer (Singleton<ExynosHWCService>::sInstance,
// the last 8 bytes of .bss) has already been overwritten with String16 data
// when exynos_open() queries it; hwcomposer then crashes with SIGSEGV in
// exynos_open+0xdc and lomiri-system-compositor never gets an IComposer
// service.
//
// hwcomposer.gs101.so only uses these from the library:
//   android::ExynosHWCService::getExynosHWCService()
//     -> followed by a virtual call through vtable+0x198 (setExynosHWCCtx)
//   android::ExynosHWCService::setBootFinishedCallback(void (*)(exynos_hwc2_device_t*))
// The service is not needed for drawing; this replacement returns a dummy
// object whose virtual methods do nothing and return 0.
//
// Built without libc (-nostdlib) so that it loads in every linker namespace.

typedef long (*vfn)(void);

static long hwcservice_noop(void) { return 0; }

#define VTABLE_SLOTS 128   /* 0x400 bytes, well above the used slot 0x198/8 = 51 */

static vfn fake_vtable[VTABLE_SLOTS];
static struct { vfn *vptr; unsigned char pad[0x70]; } fake_service;

__attribute__((visibility("default")))
void *_ZN7android16ExynosHWCService19getExynosHWCServiceEv(void)
{
    if (!fake_service.vptr) {
        for (int i = 0; i < VTABLE_SLOTS; i++)
            fake_vtable[i] = hwcservice_noop;
        fake_service.vptr = fake_vtable;
    }
    return &fake_service;
}

__attribute__((visibility("default")))
void _ZN7android16ExynosHWCService23setBootFinishedCallbackEPFvP20exynos_hwc2_device_tE(void *self, void *cb)
{
    (void)self;
    (void)cb;
}

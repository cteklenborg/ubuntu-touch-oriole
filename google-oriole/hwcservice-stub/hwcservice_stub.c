// SPDX-License-Identifier: Apache-2.0
//
// Ersatz für /vendor/lib64/libExynosHWCService.so auf dem Pixel 6 (gs101) unter Halium.
//
// Warum: Das Original erzeugt beim Start des hwcomposer einen Binder-Dienst
// (ExynosHWCService, Steuer-/Debug-Schnittstelle für Pixel-Werkzeuge). Unter
// Halium 16 ist dessen Singleton-Zeiger (Singleton<ExynosHWCService>::sInstance,
// die letzten 8 Byte von .bss) bereits mit String16-Daten überschrieben, wenn
// exynos_open() ihn abfragt; der hwcomposer stürzt dann mit SIGSEGV in
// exynos_open+0xdc ab und lomiri-system-compositor bekommt nie einen
// IComposer-Dienst.
//
// hwcomposer.gs101.so benutzt aus der Bibliothek nur:
//   android::ExynosHWCService::getExynosHWCService()
//     -> danach ein virtueller Aufruf über vtable+0x198 (setExynosHWCCtx)
//   android::ExynosHWCService::setBootFinishedCallback(void (*)(exynos_hwc2_device_t*))
// Für das Zeichnen wird der Dienst nicht gebraucht; dieser Ersatz liefert ein
// Dummy-Objekt, dessen virtuelle Methoden nichts tun und 0 zurückgeben.
//
// Gebaut ohne libc (-nostdlib), damit er in jedem Linker-Namespace lädt.

typedef long (*vfn)(void);

static long hwcservice_noop(void) { return 0; }

#define VTABLE_SLOTS 128   /* 0x400 Byte, deutlich mehr als der genutzte Slot 0x198/8 = 51 */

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

import 'dart:ffi';

/// Cihaz açıldığından beri geçen süre (saniye), libc clock_gettime(CLOCK_BOOTTIME) ile.
/// Android /proc/uptime okumayı engelleyebildiği için yerel kod gerektirmeyen yol.
final class _Zaman extends Struct {
  @Long()
  external int saniye;
  @Long()
  external int nano;
}

double? acilistanBeriSaniye() {
  final c = DynamicLibrary.process();
  final ayir = c.lookupFunction<Pointer<Void> Function(IntPtr), Pointer<Void> Function(int)>('malloc');
  final birak = c.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('free');
  final saat = c.lookupFunction<Int32 Function(Int32, Pointer<_Zaman>), int Function(int, Pointer<_Zaman>)>(
      'clock_gettime');
  final p = ayir(sizeOf<_Zaman>()).cast<_Zaman>();
  try {
    if (saat(7, p) != 0) return null; // 7 = CLOCK_BOOTTIME
    return p.ref.saniye + p.ref.nano / 1e9;
  } finally {
    birak(p.cast());
  }
}

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'local_model_catalog.dart';

/// Reads what this device can run. Injectable so tests and demos never touch
/// the operating system.
abstract class DeviceProbe {
  Future<DeviceCapability> read(String directory, {bool isTablet = false});
}

/// Physical memory and free disk space, read natively:
///  - macOS / iOS: `sysctlbyname("hw.memsize")` and `statvfs`
///  - Windows: `GlobalMemoryStatusEx` and `GetDiskFreeSpaceExW`
///  - Linux / Android: `/proc/meminfo` and `statvfs` (Android's
///    ActivityManager reports the same total, and needs a platform channel)
///
/// Anything that cannot be read comes back null, which never blocks a
/// download; the recommendation then falls back to the smallest model.
class NativeDeviceProbe implements DeviceProbe {
  const NativeDeviceProbe();

  @override
  Future<DeviceCapability> read(
    String directory, {
    bool isTablet = false,
  }) async {
    int? ram;
    int? free;
    try {
      if (Platform.isMacOS || Platform.isIOS) {
        ram = _appleRam();
        free = _statvfs(directory, apple: true);
      } else if (Platform.isWindows) {
        ram = _windowsRam();
        free = _windowsFree(directory);
      } else if (Platform.isLinux || Platform.isAndroid) {
        ram = await _procRam();
        free = _statvfs(directory, apple: false);
      }
    } catch (_) {
      // Unreadable is reported as unknown, never as an error.
    }
    return DeviceCapability(
      ramBytes: ram,
      freeDiskBytes: free,
      isTablet: isTablet,
    );
  }

  static int? _appleRam() {
    final lib = DynamicLibrary.process();
    final sysctl = lib
        .lookupFunction<
          Int32 Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<Size>,
            Pointer<Void>,
            Size,
          ),
          int Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<Size>,
            Pointer<Void>,
            int,
          )
        >('sysctlbyname');
    final name = 'hw.memsize'.toNativeUtf8();
    final value = calloc<Uint64>();
    final len = calloc<Size>()..value = 8;
    try {
      final rc = sysctl(name, value.cast(), len, nullptr, 0);
      return rc == 0 ? value.value : null;
    } finally {
      calloc.free(name);
      calloc.free(value);
      calloc.free(len);
    }
  }

  static Future<int?> _procRam() async {
    final text = await File('/proc/meminfo').readAsString();
    final m = RegExp(r'MemTotal:\s+(\d+)\s*kB').firstMatch(text);
    return m == null ? null : int.parse(m[1]!) * 1024;
  }

  /// Bytes available to an app on the volume holding [path]. The struct is
  /// read by offset: Darwin uses 32-bit block counts, 64-bit Linux and
  /// Android use `unsigned long`.
  static int? _statvfs(String path, {required bool apple}) {
    final abi = Abi.current();
    if (abi == Abi.androidArm ||
        abi == Abi.linuxArm ||
        abi == Abi.androidIA32) {
      return null;
    }
    final lib = DynamicLibrary.process();
    final statvfs = lib
        .lookupFunction<
          Int32 Function(Pointer<Utf8>, Pointer<Uint8>),
          int Function(Pointer<Utf8>, Pointer<Uint8>)
        >('statvfs');
    final p = path.toNativeUtf8();
    final buf = calloc<Uint8>(256);
    try {
      if (statvfs(p, buf) != 0) return null;
      final b = buf.asTypedList(256).buffer.asByteData();
      final frsize = b.getUint64(8, Endian.host);
      final avail = apple
          ? b.getUint32(24, Endian.host)
          : b.getUint64(32, Endian.host);
      return frsize * avail;
    } finally {
      calloc.free(p);
      calloc.free(buf);
    }
  }

  static int? _windowsRam() {
    final lib = DynamicLibrary.open('kernel32.dll');
    final fn = lib
        .lookupFunction<
          Int32 Function(Pointer<Uint8>),
          int Function(Pointer<Uint8>)
        >('GlobalMemoryStatusEx');
    final buf = calloc<Uint8>(64);
    try {
      final d = buf.asTypedList(64).buffer.asByteData();
      d.setUint32(0, 64, Endian.little); // dwLength
      if (fn(buf) == 0) return null;
      return d.getUint64(8, Endian.little); // ullTotalPhys
    } finally {
      calloc.free(buf);
    }
  }

  static int? _windowsFree(String path) {
    final lib = DynamicLibrary.open('kernel32.dll');
    final fn = lib
        .lookupFunction<
          Int32 Function(
            Pointer<Utf16>,
            Pointer<Uint64>,
            Pointer<Uint64>,
            Pointer<Uint64>,
          ),
          int Function(
            Pointer<Utf16>,
            Pointer<Uint64>,
            Pointer<Uint64>,
            Pointer<Uint64>,
          )
        >('GetDiskFreeSpaceExW');
    final p = path.toNativeUtf16();
    final freeToCaller = calloc<Uint64>();
    try {
      return fn(p, freeToCaller, nullptr, nullptr) == 0
          ? null
          : freeToCaller.value;
    } finally {
      calloc.free(p);
      calloc.free(freeToCaller);
    }
  }
}

/// A fixed answer for tests and demos.
class FakeDeviceProbe implements DeviceProbe {
  FakeDeviceProbe({this.ramBytes, this.freeDiskBytes});
  final int? ramBytes;
  final int? freeDiskBytes;

  @override
  Future<DeviceCapability> read(
    String directory, {
    bool isTablet = false,
  }) async => DeviceCapability(
    ramBytes: ramBytes,
    freeDiskBytes: freeDiskBytes,
    isTablet: isTablet,
  );
}

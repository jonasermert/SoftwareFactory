import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Publish completed bytes atomically, without opening an existing destination
/// for writing. Keep the original file until the whole batch has succeeded so
/// rollback can verify that the directory entry is still ours.
void publishNewFile(File source, File target) {
  void check(bool valid) {
    if (!valid)
      throw FileSystemException('Cannot publish a new file', target.path);
  }

  using((arena) {
    if (Platform.isWindows) {
      final link = ffi.DynamicLibrary.open('kernel32.dll')
          .lookupFunction<
            ffi.Int32 Function(
              ffi.Pointer<Utf16>,
              ffi.Pointer<Utf16>,
              ffi.IntPtr,
            ),
            int Function(ffi.Pointer<Utf16>, ffi.Pointer<Utf16>, int)
          >('CreateHardLinkW');
      check(
        link(
              target.path.toNativeUtf16(allocator: arena),
              source.path.toNativeUtf16(allocator: arena),
              0,
            ) !=
            0,
      );
    } else {
      final link = ffi.DynamicLibrary.process()
          .lookupFunction<
            ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>),
            int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>)
          >('link');
      check(
        link(
              source.path.toNativeUtf8(allocator: arena),
              target.path.toNativeUtf8(allocator: arena),
            ) ==
            0,
      );
    }
  });
}

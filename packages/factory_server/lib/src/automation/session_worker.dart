import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';

// Darwin ships no setsid executable. This entry point only ever launches the
// fixed Flutter test command. No shell parser and no user-supplied test flags.
void main(List<String> args) {
  if (Platform.isWindows ||
      args.length != 2 ||
      args.first != '--local-test-worker' ||
      !args.last.startsWith('/') ||
      args.last.split('/').last != 'flutter' ||
      !File('pubspec.yaml').existsSync()) {
    exitCode = 2;
    return;
  }
  final libc = ffi.DynamicLibrary.process();
  final setsid = libc.lookupFunction<ffi.Int32 Function(), int Function()>(
    'setsid',
  );
  final exec = libc
      .lookupFunction<
        ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Pointer<ffi.Pointer<Utf8>>),
        int Function(ffi.Pointer<Utf8>, ffi.Pointer<ffi.Pointer<Utf8>>)
      >('execv');
  if (setsid() < 0) exit(126);
  using((arena) {
    final argv = arena<ffi.Pointer<Utf8>>(4);
    argv[0] = args.last.toNativeUtf8(allocator: arena);
    argv[1] = 'test'.toNativeUtf8(allocator: arena);
    argv[2] = '--machine'.toNativeUtf8(allocator: arena);
    argv[3] = ffi.nullptr;
    exec(argv[0], argv);
  });
  exitCode = 126;
}

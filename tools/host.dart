import 'dart:ffi' as ffi;
import 'dart:io';

String get hostSystem => Platform.isMacOS
    ? 'Darwin'
    : Platform.isLinux
    ? 'Linux'
    : Platform.isWindows
    ? 'Windows'
    : Platform.operatingSystem;

String get hostArchitecture => switch (ffi.Abi.current()) {
  ffi.Abi.linuxX64 || ffi.Abi.macosX64 => 'x86_64',
  ffi.Abi.windowsX64 => 'AMD64',
  ffi.Abi.linuxArm64 => 'aarch64',
  ffi.Abi.macosArm64 => 'arm64',
  ffi.Abi.windowsArm64 => 'ARM64',
  _ => ffi.Abi.current().toString().split('_').last,
};

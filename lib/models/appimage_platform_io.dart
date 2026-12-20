import 'dart:ffi';
import 'dart:io';

String? getAppImagePath() {
  if (!Platform.isLinux) return null;
  final path = Platform.environment['APPIMAGE'];
  return (path == null || path.isEmpty) ? null : path;
}

String? getAppImageArchitecture() {
  if (!Platform.isLinux) return null;
  final abi = Abi.current();
  if (abi == Abi.linuxX64) return 'x86_64';
  if (abi == Abi.linuxArm64) return 'aarch64';
  return null;
}

import 'appimage_platform_stub.dart'
    if (dart.library.io) 'appimage_platform_io.dart'
    as platform;

/// Path of the AppImage currently being executed, or null if the app is not
/// running from an AppImage.
String? getAppImagePath() => platform.getAppImagePath();

/// Architecture label used in the release asset names (e.g. `x86_64`), or
/// null if it is not supported.
String? getAppImageArchitecture() => platform.getAppImageArchitecture();

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

enum AppAuthStatus {
  authenticated,
  canceledOrFailed,
  noCredentialsSet,
  unavailable,
  lockedOut,
}

class AppAuthResult {
  const AppAuthResult({required this.status, this.message});

  final AppAuthStatus status;
  final String? message;

  bool get isSuccess => status == AppAuthStatus.authenticated;
}

/// Wraps Android biometric / device screen lock checks and authentication.
class AppLockService {
  AppLockService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;
  static const MethodChannel _securityChannel = MethodChannel(
    'com.dompetq.dompetq/security',
  );

  bool _suppressNextBackgroundLock = false;

  /// Suppresses auto-locking once when opening a system chooser such as
  /// file_picker or share_plus.
  void suppressNextBackgroundLock() {
    _suppressNextBackgroundLock = true;
  }

  /// Consumes the one-shot background lock suppression flag.
  bool consumeSuppressNextBackgroundLock() {
    if (!_suppressNextBackgroundLock) return false;
    _suppressNextBackgroundLock = false;
    return true;
  }

  /// Returns true when the device has an active screen lock (PIN, pattern,
  /// password) or biometric enrolled.
  Future<bool> isDeviceSecure() async {
    if (Platform.isAndroid) {
      try {
        final secure = await _securityChannel.invokeMethod<bool>(
          'isDeviceSecure',
        );
        if (secure != null) return secure;
      } on PlatformException {
        // Fall back to local_auth check below.
      } on MissingPluginException {
        // Fall back in unit/widget tests or non-Android runners.
      }
    }

    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Opens the Android Security Settings screen so the user can configure a
  /// screen lock or fingerprint.
  Future<bool> openSecuritySettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final opened = await _securityChannel.invokeMethod<bool>(
        'openSecuritySettings',
      );
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Enables or disables the native Android app-switcher privacy shield
  /// (shows only the DompetQ logo and name in Recents).
  Future<void> setPrivacyScreenEnabled(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _securityChannel.invokeMethod<void>(
        'setPrivacyScreenEnabled',
        {'enabled': enabled},
      );
    } catch (_) {
      // Ignore on unsupported platforms or test runners.
    }
  }

  /// Prompts the user using biometric (fingerprint/face) OR device screen lock
  /// (PIN/pattern/password).
  Future<AppAuthResult> authenticate({
    required String reason,
  }) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );
      return AppAuthResult(
        status: ok
            ? AppAuthStatus.authenticated
            : AppAuthStatus.canceledOrFailed,
      );
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          const AppAuthResult(
            status: AppAuthStatus.noCredentialsSet,
            message: 'Layar kunci HP belum aktif.',
          ),
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout =>
          const AppAuthResult(status: AppAuthStatus.canceledOrFailed),
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          const AppAuthResult(
            status: AppAuthStatus.lockedOut,
            message: 'Terlalu banyak percobaan. Coba lagi sebentar.',
          ),
        _ => AppAuthResult(
            status: AppAuthStatus.unavailable,
            message: e.description ?? 'Autentikasi tidak tersedia saat ini.',
          ),
      };
    } catch (e) {
      return AppAuthResult(
        status: AppAuthStatus.unavailable,
        message: 'Gagal membuka autentikasi: $e',
      );
    }
  }
}

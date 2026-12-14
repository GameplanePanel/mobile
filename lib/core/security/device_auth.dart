import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

/// Whether the phone can check the owner at all.
enum DeviceLockStatus {
  /// A fingerprint, face or code is set on the phone.
  available,

  /// The phone has no screen lock, so there is nothing to ask for.
  noScreenLock,
}

/// How one unlock attempt ended.
enum AuthOutcome { success, failed, canceled, noScreenLock }

/// The texts of the phone's own unlock sheet.
class AuthPrompt {
  const AuthPrompt({
    required this.reason,
    required this.title,
    required this.cancel,
    this.hint,
  });

  final String reason;
  final String title;
  final String cancel;

  /// The line under the title on Android; the phone's English text when null.
  final String? hint;
}

/// The phone's own unlock (fingerprint, face or code).
abstract class DeviceAuth {
  Future<DeviceLockStatus> status();

  Future<AuthOutcome> authenticate(AuthPrompt prompt);
}

/// [DeviceAuth] on the `local_auth` plugin: Android BiometricPrompt (androidx
/// only, no Google Play Services) and iOS LocalAuthentication. The code or
/// pattern of the phone is always allowed as a fallback.
class LocalDeviceAuth implements DeviceAuth {
  LocalDeviceAuth({LocalAuthentication? auth})
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<DeviceLockStatus> status() async {
    try {
      return await _auth.isDeviceSupported()
          ? DeviceLockStatus.available
          : DeviceLockStatus.noScreenLock;
    } on Object {
      return DeviceLockStatus.noScreenLock;
    }
  }

  @override
  Future<AuthOutcome> authenticate(AuthPrompt prompt) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: prompt.reason,
        authMessages: <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: prompt.title,
            signInHint: prompt.hint,
            cancelButton: prompt.cancel,
          ),
          // iOS draws its own cancel button: local_auth_darwin 2.1.0
          // deprecated cancelButton because the plugin never used it.
          const IOSAuthMessages(),
        ],
      );
      return ok ? AuthOutcome.success : AuthOutcome.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware => AuthOutcome.noScreenLock,
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.uiUnavailable => AuthOutcome.canceled,
        _ => AuthOutcome.failed,
      };
    } on Object {
      return AuthOutcome.failed;
    }
  }
}

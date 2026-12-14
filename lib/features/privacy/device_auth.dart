import 'package:local_auth/local_auth.dart';

abstract interface class DeviceAuth {
  Future<bool> authenticate();
}

class AndroidDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> authenticate() async {
    if (!await _auth.isDeviceSupported()) return false;
    return _auth.authenticate(
      localizedReason: '请验证身份以查看私密记录',
      options: const AuthenticationOptions(
        biometricOnly: false, stickyAuth: false, useErrorDialogs: false,
      ),
    );
  }
}

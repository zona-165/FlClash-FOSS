import 'package:shared_preferences/shared_preferences.dart';

/// 星链云登录态存储：保存 v2board 的 auth_data。
///
/// 注：当前用 shared_preferences 简化实现；阶段三加固时改为系统安全存储
/// （Android Keystore / Windows DPAPI），并对真实订阅地址做保护。
class XlcloudSession {
  XlcloudSession(this._prefs);

  final SharedPreferences _prefs;

  static const _keyAuthData = 'xlcloud_auth_data';
  static const _keyEmail = 'xlcloud_email';

  static Future<XlcloudSession> create() async {
    return XlcloudSession(await SharedPreferences.getInstance());
  }

  String? get authData => _prefs.getString(_keyAuthData);

  String? get email => _prefs.getString(_keyEmail);

  bool get isLoggedIn => authData?.isNotEmpty ?? false;

  Future<void> save({required String authData, String? email}) async {
    await _prefs.setString(_keyAuthData, authData);
    if (email != null) {
      await _prefs.setString(_keyEmail, email);
    }
  }

  Future<void> clear() async {
    await _prefs.remove(_keyAuthData);
    await _prefs.remove(_keyEmail);
  }
}

import 'package:dio/dio.dart';

/// v2board 面板接口客户端。
///
/// baseUrls 来自 [OssConfig.hosts]，按顺序故障切换。
/// 登录/注册成功后保存 auth_data，后续请求通过 Authorization 头携带。
class PanelApiClient {
  PanelApiClient({required this.baseUrls, Dio? dio})
      : assert(baseUrls.length > 0, 'baseUrls must not be empty'),
        _dio = dio ?? Dio();

  final List<String> baseUrls;
  final Dio _dio;
  String? _authData;

  static const _prefix = '/api/v1';

  bool get isLoggedIn => _authData != null;

  void setAuthData(String? authData) {
    _authData = authData;
  }

  /// 依次尝试每个 host，返回首个成功响应；全部失败则抛出最后的错误。
  Future<Response<dynamic>> _request(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    Object? lastError;
    for (final base in baseUrls) {
      try {
        return await _dio.request<dynamic>(
          '$base$_prefix$path',
          data: data,
          queryParameters: query,
          options: Options(
            method: method,
            headers: {
              if (_authData != null) 'Authorization': _authData,
            },
            contentType: Headers.formUrlEncodedContentType,
          ),
        );
      } on DioException catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? Exception('all panel hosts failed');
  }

  /// 注册规则开关（是否需要邀请码、邮箱验证码等）。
  Future<Map<String, dynamic>> commConfig() async {
    return _data(await _request('GET', '/guest/comm/config'));
  }

  /// 登录，返回 auth_data。
  Future<String> login({
    required String email,
    required String password,
  }) async {
    final response = await _request(
      'POST',
      '/passport/auth/login',
      data: {'email': email, 'password': password},
    );
    final auth = _authDataFrom(_data(response));
    setAuthData(auth);
    return auth;
  }

  /// 注册（按 commConfig 决定是否带邀请码/验证码），成功即登录，返回 auth_data。
  Future<String> register({
    required String email,
    required String password,
    String? inviteCode,
    String? emailCode,
  }) async {
    final response = await _request(
      'POST',
      '/passport/auth/register',
      data: {
        'email': email,
        'password': password,
        if (inviteCode != null && inviteCode.isNotEmpty)
          'invite_code': inviteCode,
        if (emailCode != null && emailCode.isNotEmpty) 'email_code': emailCode,
      },
    );
    final auth = _authDataFrom(_data(response));
    setAuthData(auth);
    return auth;
  }

  /// 发送邮箱验证码。
  Future<void> sendEmailVerify({required String email}) async {
    await _request(
      'POST',
      '/passport/comm/sendEmailVerify',
      data: {'email': email},
    );
  }

  /// 忘记密码（通过邮箱验证码重置）。
  Future<void> forgetPassword({
    required String email,
    required String password,
    required String emailCode,
  }) async {
    await _request(
      'POST',
      '/passport/auth/forget',
      data: {
        'email': email,
        'password': password,
        'email_code': emailCode,
      },
    );
  }

  /// 修改密码。
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _request(
      'POST',
      '/user/changePassword',
      data: {'old_password': oldPassword, 'new_password': newPassword},
    );
  }

  /// 用户信息（套餐、流量、到期、余额等）。
  Future<Map<String, dynamic>> userInfo() async {
    return _data(await _request('GET', '/user/info'));
  }

  /// 订阅信息（含 subscribe_url、已用流量）。
  Future<Map<String, dynamic>> getSubscribe() async {
    return _data(await _request('GET', '/user/getSubscribe'));
  }

  /// 可购买套餐列表（/user/plan/fetch）。
  Future<List<Map<String, dynamic>>> fetchPlans() async {
    return _dataList(await _request('GET', '/user/plan/fetch'));
  }

  /// 支付方式（/user/order/getPaymentMethod）。
  Future<List<Map<String, dynamic>>> getPaymentMethods() async {
    return _dataList(await _request('GET', '/user/order/getPaymentMethod'));
  }

  /// 下单（/user/order/save），返回订单号 trade_no。
  Future<String> saveOrder({
    required int planId,
    required String period,
  }) async {
    final response = await _request(
      'POST',
      '/user/order/save',
      data: {'plan_id': planId, 'period': period},
    );
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : body;
    return data?.toString() ?? '';
  }

  /// 结账（/user/order/checkout）。返回完整响应体：
  /// `type` 指示支付方式，`data` 为 true(已支付)/支付链接/二维码参数。
  Future<Map<String, dynamic>> checkoutOrder({
    required String tradeNo,
    required Object method,
  }) async {
    final response = await _request(
      'POST',
      '/user/order/checkout',
      data: {'trade_no': tradeNo, 'method': method},
    );
    final body = response.data;
    return body is Map<String, dynamic> ? body : <String, dynamic>{};
  }

  /// 退出登录，清除本地 auth_data。
  void logout() {
    setAuthData(null);
  }

  List<Map<String, dynamic>> _dataList(Response<dynamic> response) {
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : body;
    if (data is List) {
      return [
        for (final item in data)
          if (item is Map<String, dynamic>) item,
      ];
    }
    return const [];
  }

  Map<String, dynamic> _data(Response<dynamic> response) {
    final body = response.data;
    if (body is Map<String, dynamic>) {
      final data = body['data'];
      if (data is Map<String, dynamic>) {
        return data;
      }
      return body;
    }
    return <String, dynamic>{};
  }

  String _authDataFrom(Map<String, dynamic> data) {
    final auth = data['auth_data'] ?? data['token'];
    if (auth == null) {
      throw Exception('login response missing auth_data');
    }
    return auth.toString();
  }
}

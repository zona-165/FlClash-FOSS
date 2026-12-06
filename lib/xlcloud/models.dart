/// v2board 用户信息（/user/info）。
class UserInfo {
  const UserInfo({
    required this.email,
    required this.transferEnable,
    required this.expiredAt,
    required this.balance,
    required this.commissionBalance,
    required this.planId,
    required this.deviceLimit,
    required this.uuid,
    required this.banned,
  });

  final String email;

  /// 套餐总流量（字节）。
  final int transferEnable;

  /// 到期时间戳（秒）；null 表示长期有效。
  final int? expiredAt;

  final num balance;
  final num commissionBalance;
  final int? planId;
  final int? deviceLimit;
  final String uuid;
  final bool banned;

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    int? asInt(dynamic value) =>
        value == null ? null : (value as num).toInt();
    return UserInfo(
      email: json['email']?.toString() ?? '',
      transferEnable: asInt(json['transfer_enable']) ?? 0,
      expiredAt: asInt(json['expired_at']),
      balance: (json['balance'] as num?) ?? 0,
      commissionBalance: (json['commission_balance'] as num?) ?? 0,
      planId: asInt(json['plan_id']),
      deviceLimit: asInt(json['device_limit']),
      uuid: json['uuid']?.toString() ?? '',
      banned: json['banned'] == 1 || json['banned'] == true,
    );
  }
}

/// 订阅信息（/user/getSubscribe），含订阅地址与已用流量。
class SubscribeInfo {
  const SubscribeInfo({
    required this.subscribeUrl,
    required this.upload,
    required this.download,
    required this.transferEnable,
    required this.expiredAt,
  });

  /// 真实订阅地址（隐藏入口时不展示，仅写入内核）。
  final String subscribeUrl;
  final int upload;
  final int download;
  final int transferEnable;
  final int? expiredAt;

  /// 已用流量（上行 + 下行）。
  int get used => upload + download;

  factory SubscribeInfo.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic value) => (value as num?)?.toInt() ?? 0;
    return SubscribeInfo(
      subscribeUrl: json['subscribe_url']?.toString() ?? '',
      upload: asInt(json['u']),
      download: asInt(json['d']),
      transferEnable: asInt(json['transfer_enable']),
      expiredAt: (json['expired_at'] as num?)?.toInt(),
    );
  }
}

/// 注册规则配置（/guest/comm/config）。
class CommConfig {
  const CommConfig({
    required this.isEmailVerify,
    required this.isInviteForce,
    required this.isRecaptcha,
    required this.recaptchaSiteKey,
    required this.emailWhitelistSuffix,
    required this.tosUrl,
  });

  final bool isEmailVerify;
  final bool isInviteForce;
  final bool isRecaptcha;
  final String recaptchaSiteKey;

  /// 允许的邮箱后缀白名单；空表示不限制。
  final List<String> emailWhitelistSuffix;

  final String tosUrl;

  factory CommConfig.fromJson(Map<String, dynamic> json) {
    bool flag(dynamic value) => value == 1 || value == true;
    List<String> suffixes(dynamic value) {
      if (value is List) {
        return value.map((e) => e.toString()).toList();
      }
      return const [];
    }

    return CommConfig(
      isEmailVerify: flag(json['is_email_verify']),
      isInviteForce: flag(json['is_invite_force']),
      isRecaptcha: flag(json['is_recaptcha']),
      recaptchaSiteKey: json['recaptcha_site_key']?.toString() ?? '',
      emailWhitelistSuffix: suffixes(json['email_whitelist_suffix']),
      tosUrl: json['tos_url']?.toString() ?? '',
    );
  }
}

/// 可购买套餐（/user/plan/fetch）。价格字段单位为分，展示时除以 100。
class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.content,
    required this.transferEnable,
    required this.deviceLimit,
    required this.prices,
  });

  final int id;
  final String name;

  /// 套餐说明（面板填写，可能含 HTML）。
  final String content;

  /// 流量额度，单位 GB。
  final int transferEnable;

  /// 设备数限制，null 表示不限。
  final int? deviceLimit;

  /// 周期 -> 价格(分)。周期 key 即下单所需的 period 值。
  final Map<String, int> prices;

  /// 展示用周期顺序与中文名。
  static const periodLabels = <String, String>{
    'month_price': '月付',
    'quarter_price': '季付',
    'half_year_price': '半年付',
    'year_price': '年付',
    'two_year_price': '两年付',
    'three_year_price': '三年付',
    'onetime_price': '一次性',
  };

  /// 主展示价格：优先月付，否则取最靠前的可用周期。
  MapEntry<String, int>? get primaryPrice {
    for (final key in periodLabels.keys) {
      final value = prices[key];
      if (value != null) return MapEntry(key, value);
    }
    return null;
  }

  factory Plan.fromJson(Map<String, dynamic> json) {
    int? asInt(dynamic value) => (value as num?)?.toInt();
    final prices = <String, int>{};
    for (final key in periodLabels.keys) {
      final value = asInt(json[key]);
      if (value != null && value >= 0) prices[key] = value;
    }
    return Plan(
      id: asInt(json['id']) ?? 0,
      name: json['name']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      transferEnable: asInt(json['transfer_enable']) ?? 0,
      deviceLimit: asInt(json['device_limit']),
      prices: prices,
    );
  }
}

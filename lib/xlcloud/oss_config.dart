import 'dart:convert';

import 'package:dio/dio.dart';

/// 星链云远程配置 (ConFigOss.json)，app 启动时加载。
/// 内容可能是明文 JSON，也可能是 base64 编码的 JSON。
class OssConfig {
  const OssConfig({
    required this.appName,
    required this.hostSource,
    required this.customer,
    required this.crisp,
    required this.inviteLink,
    required this.updateUrl,
    required this.hosts,
    this.showNotice = false,
    this.showExchange = false,
    this.showTrafficDetails = false,
    this.showOnlineTicket = false,
    this.campusHosts = const [],
  });

  /// 应用显示名（ConFigOss 的 Authentication 字段）。
  final String appName;

  /// 动态获取面板地址的来源。
  final String hostSource;

  /// 客服链接（Telegram 等）。
  final String customer;

  /// Crisp 在线客服 website id。
  final String crisp;

  /// 邀请注册链接前缀（后接邀请码）。
  final String inviteLink;

  /// 更新检查文件地址。
  final String updateUrl;

  /// v2board 面板 API 地址列表（多个用于故障切换）。
  final List<String> hosts;

  final bool showNotice;
  final bool showExchange;
  final bool showTrafficDetails;
  final bool showOnlineTicket;

  /// 校园网专用面板地址。
  final List<String> campusHosts;

  factory OssConfig.fromJson(Map<String, dynamic> json) {
    List<String> toStringList(dynamic value) =>
        (value as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
    bool toFlag(dynamic value) => value == 1 || value == true;
    return OssConfig(
      appName: json['Authentication']?.toString() ?? '',
      hostSource: json['host_source']?.toString() ?? '',
      customer: json['Customer']?.toString() ?? '',
      crisp: json['crisp']?.toString() ?? '',
      inviteLink: json['InviteLink']?.toString() ?? '',
      updateUrl: json['UpdateUrl']?.toString() ?? '',
      hosts: toStringList(json['hosts']),
      showNotice: toFlag(json['notice']),
      showExchange: toFlag(json['exchange']),
      showTrafficDetails: toFlag(json['TrafficDetails']),
      showOnlineTicket: toFlag(json['OnlineTicket']),
      campusHosts: toStringList(json['campusHosts']),
    );
  }
}

/// 从远程地址加载 [OssConfig]。内容为明文 JSON 或 base64(JSON) 均可。
class OssConfigLoader {
  OssConfigLoader({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  /// 内置默认地址，混淆后写入 app，远程失效时可回退到内置副本。
  static const defaultUrl =
      'https://raw.gitcode.com/my6616/xlc/raw/NetFlow/ConFigOss.json';

  Future<OssConfig> load({String url = defaultUrl}) async {
    final response = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );
    final raw = (response.data ?? '').trim();
    final map = jsonDecode(_decodeIfBase64(raw)) as Map<String, dynamic>;
    return OssConfig.fromJson(map);
  }

  String _decodeIfBase64(String raw) {
    if (raw.startsWith('{')) {
      return raw;
    }
    try {
      return utf8.decode(base64.decode(raw));
    } on FormatException {
      return raw;
    }
  }
}

import 'dart:async';

import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models.dart';
import 'oss_config.dart';
import 'session.dart';

/// 账号运行时状态：远程配置派生的 API 客户端、本地登录态、注册规则。
class XlcloudAccountState {
  const XlcloudAccountState({
    required this.api,
    required this.session,
    required this.loggedIn,
    this.commConfig,
  });

  final PanelApiClient api;
  final XlcloudSession session;
  final bool loggedIn;
  final CommConfig? commConfig;

  XlcloudAccountState copyWith({bool? loggedIn, CommConfig? commConfig}) {
    return XlcloudAccountState(
      api: api,
      session: session,
      loggedIn: loggedIn ?? this.loggedIn,
      commConfig: commConfig ?? this.commConfig,
    );
  }
}

/// 手写 riverpod provider（不依赖 build_runner 代码生成），
/// 启动时加载 ConFigOss、构造面板客户端、恢复登录态。
final xlcloudAccountProvider =
    AsyncNotifierProvider<XlcloudAccountNotifier, XlcloudAccountState>(
      XlcloudAccountNotifier.new,
    );

class XlcloudAccountNotifier extends AsyncNotifier<XlcloudAccountState> {
  bool _subscriptionSynced = false;

  @override
  Future<XlcloudAccountState> build() async {
    final session = await XlcloudSession.create();

    OssConfig config;
    try {
      config = await OssConfigLoader().load();
    } catch (_) {
      // 远程配置拉取失败时，先用最小占位，重试由界面触发。
      config = const OssConfig(
        appName: '星链云',
        hostSource: '',
        customer: '',
        crisp: '',
        inviteLink: '',
        updateUrl: '',
        hosts: [],
      );
    }

    final hosts = config.hosts.isNotEmpty
        ? config.hosts
        : const ['https://invalid.local'];
    final api = PanelApiClient(baseUrls: hosts);

    final auth = session.authData;
    if (auth != null && auth.isNotEmpty) {
      api.setAuthData(auth);
    }

    CommConfig? comm;
    try {
      comm = CommConfig.fromJson(await api.commConfig());
    } catch (_) {
      comm = null;
    }

    if (session.isLoggedIn) {
      unawaited(Future.microtask(syncSubscriptionIfPurchased));
    }

    return XlcloudAccountState(
      api: api,
      session: session,
      loggedIn: session.isLoggedIn,
      commConfig: comm,
    );
  }

  /// 账号已购买(有有效套餐)时，把订阅静默注入内核，让代理页出现节点。
  /// 本次会话只执行一次；退出登录后重置，便于再次登录重试。
  Future<void> syncSubscriptionIfPurchased() async {
    if (_subscriptionSynced) return;
    final current = state.asData?.value;
    if (current == null || !current.loggedIn) return;
    _subscriptionSynced = true;
    try {
      final info = UserInfo.fromJson(await current.api.userInfo());
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final purchased = info.planId != null &&
          (info.expiredAt == null || info.expiredAt! * 1000 > nowMs);
      if (!purchased) return;
      final subscribe = SubscribeInfo.fromJson(await current.api.getSubscribe());
      if (subscribe.subscribeUrl.isEmpty) return;
      await ref
          .read(profilesActionProvider.notifier)
          .installXlcloudSubscription(subscribe.subscribeUrl);
    } catch (_) {
      _subscriptionSynced = false;
    }
  }

  /// 登录/注册成功后调用：持久化 auth_data 并切换到已登录状态。
  Future<void> completeLogin(String authData) async {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    await current.session.save(authData: authData);
    state = AsyncData(current.copyWith(loggedIn: true));
    _subscriptionSynced = false;
    unawaited(syncSubscriptionIfPurchased());
  }

  /// 购买成功后强制重新同步订阅（绕过一次性守卫）。
  Future<void> forceResyncSubscription() async {
    _subscriptionSynced = false;
    await syncSubscriptionIfPurchased();
  }

  Future<void> logout() async {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    await current.session.clear();
    current.api.logout();
    _subscriptionSynced = false;
    state = AsyncData(current.copyWith(loggedIn: false));
  }
}

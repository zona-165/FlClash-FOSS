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

    return XlcloudAccountState(
      api: api,
      session: session,
      loggedIn: session.isLoggedIn,
      commConfig: comm,
    );
  }

  /// 登录/注册成功后调用：持久化 auth_data 并切换到已登录状态。
  Future<void> completeLogin(String authData) async {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    await current.session.save(authData: authData);
    state = AsyncData(current.copyWith(loggedIn: true));
  }

  Future<void> logout() async {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    await current.session.clear();
    current.api.logout();
    state = AsyncData(current.copyWith(loggedIn: false));
  }
}

import 'package:fl_clash/pages/home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account_provider.dart';
import 'login_page.dart';

/// 登录门禁：未登录显示登录页，登录后放行到主界面（强制登录）。
class XlcloudGate extends ConsumerWidget {
  const XlcloudGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountAsync = ref.watch(xlcloudAccountProvider);
    return accountAsync.when(
      loading: () => const _GateBusy(),
      error: (error, _) => _GateError(
        onRetry: () => ref.invalidate(xlcloudAccountProvider),
      ),
      data: (account) {
        if (account.loggedIn) {
          return const HomePage();
        }
        final comm = account.commConfig;
        return LoginPage(
          api: account.api,
          inviteForce: comm?.isInviteForce ?? false,
          emailVerify: comm?.isEmailVerify ?? false,
          onLoggedIn: (authData) => ref
              .read(xlcloudAccountProvider.notifier)
              .completeLogin(authData),
        );
      },
    );
  }
}

class _GateBusy extends StatelessWidget {
  const _GateBusy();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

class _GateError extends StatelessWidget {
  const _GateError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('加载失败，请检查网络后重试'),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}

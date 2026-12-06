import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/ui/ui.dart' show Scaffold, AppShape, AppCorner;
import 'package:flutter/material.dart' hide Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../account_provider.dart';
import '../api_client.dart';
import '../models.dart';

/// 套餐页：替代原「配置」入口。展示面板可购买套餐并支持下单支付。
class PlansView extends ConsumerStatefulWidget {
  const PlansView({super.key});

  @override
  ConsumerState<PlansView> createState() => _PlansViewState();
}

class _PlansViewState extends ConsumerState<PlansView> {
  late Future<List<Plan>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  PanelApiClient? get _api =>
      ref.read(xlcloudAccountProvider).asData?.value.api;

  Future<List<Plan>> _load() async {
    final api = _api;
    if (api == null) return const [];
    final raw = await api.fetchPlans();
    return [for (final item in raw) Plan.fromJson(item)];
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      title: '套餐',
      body: FutureBuilder<List<Plan>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _MessageState(
              text: '套餐加载失败，请检查网络后重试',
              onRetry: _reload,
            );
          }
          final plans = snapshot.data ?? const <Plan>[];
          if (plans.isEmpty) {
            return _MessageState(text: '暂无可购买套餐', onRetry: _reload);
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: plans.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (_, index) => _PlanCard(
                plan: plans[index],
                onBuy: () => _buy(plans[index]),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _buy(Plan plan) async {
    final api = _api;
    if (api == null) return;
    final periods = [
      for (final entry in Plan.periodLabels.entries)
        if (plan.prices[entry.key] != null) entry.key,
    ];
    if (periods.isEmpty) {
      dialogs.showBanner('该套餐暂不可购买', level: BannerLevel.error);
      return;
    }
    String? period = periods.first;
    if (periods.length > 1) {
      period = await _pickPeriod(plan, periods);
    }
    if (period == null) return;

    try {
      final tradeNo = await api.saveOrder(planId: plan.id, period: period);
      if (tradeNo.isEmpty) {
        dialogs.showBanner('下单失败，请稍后重试', level: BannerLevel.error);
        return;
      }
      final methods = await api.getPaymentMethods();
      Object method = 'balance';
      if (methods.length == 1) {
        method = methods.first['id'] ?? 'balance';
      } else if (methods.length > 1) {
        final picked = await _pickMethod(methods);
        if (picked == null) return;
        method = picked['id'] ?? 'balance';
      }
      final result = await api.checkoutOrder(tradeNo: tradeNo, method: method);
      await _handleCheckout(result);
    } catch (error) {
      dialogs.showBanner('购买失败：$error', level: BannerLevel.error);
    }
  }

  Future<void> _handleCheckout(Map<String, dynamic> result) async {
    final data = result['data'];
    if (data == true) {
      dialogs.showBanner('支付成功，正在同步节点');
      await ref.read(xlcloudAccountProvider.notifier).forceResyncSubscription();
      return;
    }
    if (data is String && data.startsWith('http')) {
      final uri = Uri.tryParse(data);
      if (uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        dialogs.showBanner('已打开支付页，支付完成后返回应用');
        return;
      }
    }
    dialogs.showBanner('订单已创建，请前往收银台完成支付', level: BannerLevel.info);
  }

  Future<String?> _pickPeriod(Plan plan, List<String> periods) {
    return showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选择购买周期', style: TextStyle(fontSize: 16)),
            ),
            for (final key in periods)
              ListTile(
                title: Text(Plan.periodLabels[key] ?? key),
                trailing: Text('¥${_yuan(plan.prices[key]!)}'),
                onTap: () => Navigator.of(context).pop(key),
              ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _pickMethod(List<Map<String, dynamic>> methods) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选择支付方式', style: TextStyle(fontSize: 16)),
            ),
            for (final method in methods)
              ListTile(
                title: Text(method['name']?.toString() ?? '支付'),
                onTap: () => Navigator.of(context).pop(method),
              ),
          ],
        ),
      ),
    );
  }
}

String _yuan(int cents) => (cents / 100).toStringAsFixed(2);

String _cleanContent(String raw) {
  return raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .trim();
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.onBuy});

  final Plan plan;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = plan.primaryPrice;
    final content = _cleanContent(plan.content);
    return Container(
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: AppShape.all(AppCorner.lg),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (primary != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '¥${_yuan(primary.value)}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      Plan.periodLabels[primary.key] ?? '',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _MetricChip(label: '流量', value: '${plan.transferEnable} GB'),
              const SizedBox(width: 12),
              _MetricChip(
                label: '设备',
                value: plan.deviceLimit == null ? '无限制' : '${plan.deviceLimit}',
              ),
            ],
          ),
          if (content.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(content, style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: onBuy, child: const Text('购买')),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: ShapeDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          shape: AppShape.all(AppCorner.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

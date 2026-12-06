import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart' show Scaffold, AppShape, AppCorner;
import 'package:flutter/material.dart' hide Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// 内核页：内核版本检查(跟随 App)+ GEO 数据更新并重启内核。
/// Android 上内核(mihomo)编译进 App，运行时不换二进制，新内核随 App 更新。
class KernelView extends ConsumerStatefulWidget {
  const KernelView({super.key});

  @override
  ConsumerState<KernelView> createState() => _KernelViewState();
}

class _KernelViewState extends ConsumerState<KernelView> {
  static const _appReleaseUrl =
      'https://github.com/zona-165/FlClash-FOSS/releases/tag/android-test';

  bool _checking = false;
  String? _latestKernel;
  String? _latestAppAt;
  bool _updatingGeo = false;

  Future<void> _checkUpdate() async {
    setState(() => _checking = true);
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
    ));
    try {
      final kernel = await dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/MetaCubeX/mihomo/releases/latest',
      );
      final app = await dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/zona-165/FlClash-FOSS/releases/tags/android-test',
      );
      if (!mounted) return;
      setState(() {
        _latestKernel = kernel.data?['tag_name']?.toString();
        _latestAppAt = (app.data?['published_at']?.toString() ?? '')
            .split('T')
            .first;
      });
      dialogs.showBanner('已获取最新内核与 App 版本');
    } catch (_) {
      dialogs.showBanner('检查更新失败，请检查网络');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openAppRelease() async {
    final uri = Uri.parse(_appReleaseUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _updateGeo() async {
    setState(() => _updatingGeo = true);
    final geo = ref.read(geoResourceActionProvider.notifier);
    try {
      for (final resource in GeoResource.values) {
        await geo.updateGeoResource(resource);
      }
      // 更新后重启内核，让新路由数据生效（内核未运行时 restartVpn 自身跳过）。
      await ref.read(setupActionProvider.notifier).restartVpn();
    } catch (_) {
      dialogs.showBanner('GEO 数据更新失败');
    } finally {
      if (mounted) setState(() => _updatingGeo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appVersion = globalState.packageInfo.version;
    return Scaffold(
      title: '内核',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _Card(
            children: [
              _row(theme, '内核来源', 'MetaCubeX mihomo'),
              const SizedBox(height: 8),
              _row(theme, '当前 App 版本', appVersion),
              if (_latestKernel != null) ...[
                const SizedBox(height: 8),
                _row(theme, '最新内核版本', _latestKernel!),
              ],
              if (_latestAppAt != null && _latestAppAt!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _row(theme, '最新 App 构建', _latestAppAt!),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _checking ? null : _checkUpdate,
                  child: Text(_checking ? '检查中…' : '检查内核 / App 更新'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _openAppRelease,
                  child: const Text('下载最新 App 包'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Android 上内核随 App 一起更新：有新内核时下载并安装最新 App 即可。',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Card(
            children: [
              Text(
                'GEO 路由数据',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '更新 geoip / geosite / mmdb（来源 MetaCubeX），完成后自动重启内核生效。',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _updatingGeo ? null : _updateGeo,
                  child: Text(_updatingGeo ? '更新中…' : '更新 GEO 数据'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(ThemeData theme, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: theme.textTheme.bodyMedium),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: theme.textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        shape: AppShape.all(AppCorner.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

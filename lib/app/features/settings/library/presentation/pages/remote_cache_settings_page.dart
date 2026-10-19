import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../../core/widgets/kohane_loading.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../data/services/remote_audio_cache_service.dart';
import '../../data/services/remote_cache_settings.dart';

/// 远程音频边播边缓存设置。
class RemoteCacheSettingsPage extends ConsumerStatefulWidget {
  const RemoteCacheSettingsPage({super.key});

  @override
  ConsumerState<RemoteCacheSettingsPage> createState() =>
      _RemoteCacheSettingsPageState();
}

class _RemoteCacheSettingsPageState
    extends ConsumerState<RemoteCacheSettingsPage> {
  ({int fileCount, int totalBytes})? _usage;
  bool _loadingUsage = true;
  bool _clearing = false;

  final _maxSizeController = TextEditingController();
  final _maxFilesController = TextEditingController();
  final _delayController = TextEditingController();
  final _speedController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshUsage();
  }

  @override
  void dispose() {
    _maxSizeController.dispose();
    _maxFilesController.dispose();
    _delayController.dispose();
    _speedController.dispose();
    super.dispose();
  }

  Future<void> _refreshUsage() async {
    setState(() => _loadingUsage = true);
    try {
      final u = await RemoteAudioCacheService.instance.usage();
      if (mounted) setState(() => _usage = u);
    } catch (_) {
      if (mounted) setState(() => _usage = (fileCount: 0, totalBytes: 0));
    } finally {
      if (mounted) setState(() => _loadingUsage = false);
    }
  }

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    if (b < 1024 * 1024 * 1024) {
      return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _clearCache() async {
    final ok = await KohaneConfirmDialog.show(
      context: context,
      title: '清空远程缓存',
      subtitle: '将删除所有已缓存的远程音频文件。曲库记录与收藏不受影响，下次播放会重新走网络。',
      confirmText: '清空',
      isDestructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _clearing = true);
    try {
      await RemoteAudioCacheService.instance.clearAll();
      if (mounted) {
        KohaneToast.success(context, '已清空远程音频缓存');
        await _refreshUsage();
      }
    } catch (e) {
      if (mounted) KohaneToast.error(context, '清空失败：$e');
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final configAsync = ref.watch(remoteCacheConfigProvider);

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '远程音频缓存',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: configAsync.when(
        loading: () => const Center(child: KohaneLoading.page()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (config) {
          if (_maxSizeController.text.isEmpty) {
            _maxSizeController.text = '${config.maxSizeMb}';
          }
          if (_maxFilesController.text.isEmpty) {
            _maxFilesController.text = '${config.maxFiles}';
          }
          if (_delayController.text.isEmpty) {
            _delayController.text = '${config.startDelaySec}';
          }
          if (_speedController.text.isEmpty) {
            _speedController.text = '${config.maxSpeedKBps}';
          }

          final notifier = ref.read(remoteCacheConfigProvider.notifier);

          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              KohaneBottomInset.ofContext(ref, context) + 24,
            ),
            children: [
              Text(
                '远程曲（OpenList）边播边缓存到本机。缓存文件不进入本地乐库扫描，'
                '库中仍是远程来源；文件名与源文件一致。',
                style: TextStyle(fontSize: 12, color: colors.secondaryText),
              ),
              const SizedBox(height: 16),
              _card(colors, [
                _switchTile(
                  colors,
                  title: '启用远程缓存',
                  subtitle: '关闭后始终直链播放，不读写缓存',
                  value: config.enabled,
                  onChanged: notifier.setEnabled,
                ),
                _div(colors),
                _switchTile(
                  colors,
                  title: '播放时缓存当前曲',
                  subtitle: '流式播放的同时后台分块下载完整文件',
                  value: config.cacheWhilePlaying,
                  onChanged: config.enabled ? notifier.setCacheWhilePlaying : null,
                ),
                _div(colors),
                _switchTile(
                  colors,
                  title: '预缓存下一首',
                  subtitle: '队列中下一首也后台下载（更耗流量）',
                  value: config.prefetchNext,
                  onChanged: config.enabled ? notifier.setPrefetchNext : null,
                ),
                _div(colors),
                _switchTile(
                  colors,
                  title: '优先在 Wi‑Fi 下缓存',
                  subtitle: '建议开启以减少蜂窝流量（平台无法识别网络时仍可能缓存）',
                  value: config.wifiOnly,
                  onChanged: config.enabled ? notifier.setWifiOnly : null,
                ),
                _div(colors),
                _switchTile(
                  colors,
                  title: '保留未下完的临时文件',
                  subtitle: '切歌后可断点续传；关闭则取消时删除半截文件',
                  value: config.keepPartial,
                  onChanged: config.enabled ? notifier.setKeepPartial : null,
                ),
              ]),
              const SizedBox(height: 16),
              Text(
                '不干扰播放',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: colors.secondaryText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '缓存与播放使用不同节奏：先延迟启动、再限速下载，并同时只下一个任务，'
                '避免抢占播放缓冲与封面/歌词请求。',
                style: TextStyle(fontSize: 12, color: colors.secondaryText),
              ),
              const SizedBox(height: 8),
              _card(colors, [
                ListTile(
                  title: Text(
                    '启动延迟（秒）',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.primaryText,
                    ),
                  ),
                  subtitle: Text(
                    '点播后等待再开始缓存，默认 15 秒',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: SizedBox(
                    width: 72,
                    child: TextField(
                      controller: _delayController,
                      enabled: config.enabled,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (v) {
                        final n = int.tryParse(v.trim()) ?? config.startDelaySec;
                        notifier.setStartDelaySec(n);
                      },
                    ),
                  ),
                ),
                _div(colors),
                ListTile(
                  title: Text(
                    '缓存限速（KB/s）',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.primaryText,
                    ),
                  ),
                  subtitle: Text(
                    '0 表示不限速（默认）；有卡顿时可改为 128～256',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: SizedBox(
                    width: 72,
                    child: TextField(
                      controller: _speedController,
                      enabled: config.enabled,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (v) {
                        final n = int.tryParse(v.trim()) ?? config.maxSpeedKBps;
                        notifier.setMaxSpeedKBps(n);
                      },
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Text(
                '容量限制',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: colors.secondaryText,
                ),
              ),
              const SizedBox(height: 8),
              _card(colors, [
                ListTile(
                  title: Text(
                    '最大容量（MB）',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.primaryText,
                    ),
                  ),
                  subtitle: Text(
                    '0 表示不限制；超出后按最久未用删除',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: SizedBox(
                    width: 88,
                    child: TextField(
                      controller: _maxSizeController,
                      enabled: config.enabled,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (v) {
                        final n = int.tryParse(v.trim()) ?? config.maxSizeMb;
                        notifier.setMaxSizeMb(n);
                      },
                      onEditingComplete: () {
                        final n = int.tryParse(_maxSizeController.text.trim()) ??
                            config.maxSizeMb;
                        notifier.setMaxSizeMb(n);
                      },
                    ),
                  ),
                ),
                _div(colors),
                ListTile(
                  title: Text(
                    '最大文件数',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.primaryText,
                    ),
                  ),
                  subtitle: Text(
                    '0 表示不限制完整缓存文件个数',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: SizedBox(
                    width: 88,
                    child: TextField(
                      controller: _maxFilesController,
                      enabled: config.enabled,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (v) {
                        final n = int.tryParse(v.trim()) ?? config.maxFiles;
                        notifier.setMaxFiles(n);
                      },
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Text(
                '占用与清理',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: colors.secondaryText,
                ),
              ),
              const SizedBox(height: 8),
              _card(colors, [
                ListTile(
                  title: Text(
                    '当前占用',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.primaryText,
                    ),
                  ),
                  subtitle: Text(
                    _loadingUsage
                        ? '计算中…'
                        : '${_usage?.fileCount ?? 0} 个文件 · ${_fmtBytes(_usage?.totalBytes ?? 0)}',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _loadingUsage ? null : _refreshUsage,
                  ),
                ),
                _div(colors),
                ListTile(
                  title: Text(
                    '清空全部缓存',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.danger,
                    ),
                  ),
                  subtitle: Text(
                    '不影响曲库与收藏，仅删除缓存文件',
                    style: TextStyle(fontSize: 12, color: colors.secondaryText),
                  ),
                  trailing: _clearing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.delete_outline, color: colors.danger),
                  onTap: _clearing ? null : _clearCache,
                ),
              ]),
              const SizedBox(height: 16),
              Text(
                '说明：缓存目录位于应用私有目录（kohane_remote_audio_cache），'
                '本地音乐扫描会跳过该目录；不会把缓存曲当成「本地音乐」入库。',
                style: TextStyle(fontSize: 11, color: colors.tertiaryText),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(AppColors colors, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: colors.cardBg,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _div(AppColors colors) {
    return Divider(
      height: 1,
      indent: 16,
      endIndent: 16,
      color: colors.secondaryText.withValues(alpha: 0.12),
    );
  }

  Widget _switchTile(
    AppColors colors, {
    required String title,
    required String subtitle,
    required bool value,
    required Future<void> Function(bool)? onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colors.primaryText,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: colors.secondaryText),
      ),
      value: value,
      onChanged: onChanged == null
          ? null
          : (v) async {
              await onChanged(v);
            },
    );
  }
}

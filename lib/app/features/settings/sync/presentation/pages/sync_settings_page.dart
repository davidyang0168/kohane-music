import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kohane/app/features/songs/data/services/cover_rebuild_service.dart';

import '../../../../../core/permission/full_disk_scan_permission.dart';
import '../../../../../core/widgets/kohane_action_sheet.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_dialog.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../data/models/sync_config.dart';
import '../../data/repositories/sync_repository.dart';
import '../../data/services/webdav_profile_store.dart';
import '../../data/services/webdav_service.dart';
import '../providers/sync_provider.dart';
import '../../../../../core/theme/app_colors.dart';

/// 同步设置页面。
///
/// - 同步方案选择（当前仅 WebDAV）
/// - 服务器状态与最后同步时间展示
/// - WebDAV 配置表单（地址/账号/密码/远端目录/自动备份频率）
/// - 测试连接 / 保存配置 / 立即同步
/// - 从远端备份恢复数据
class SyncSettingsPage extends ConsumerStatefulWidget {
  const SyncSettingsPage({super.key});

  @override
  ConsumerState<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends ConsumerState<SyncSettingsPage> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _remotePathController = TextEditingController();
  final _urlFocusNode = FocusNode();

  bool _passwordVisible = false;
  bool _formInitialized = false;
  String _frequency = SyncConfig.autoBackupDaily;

  /// 是否勾选"记住 WebDAV 信息"（默认未选中）
  bool _rememberWebdav = false;

  /// 是否已从 .kohane_music.json 回填过表单
  /// （回填后不再被本地 sync_config 覆盖）
  bool _filledFromFile = false;

  bool _testing = false;
  bool _saving = false;
  bool _syncing = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();

    // 进入页面时刷新各项状态，并按"记住"配置回填表单
    Future.microtask(() async {
      await ref.read(syncConfigProvider.notifier).refresh();
      await ref.read(lastBackupProvider.notifier).refresh();
      await ref.read(serverStatusProvider.notifier).check();
      await ref.read(remoteBackupsProvider.notifier).refresh();

      // 读取"记住 WebDAV 信息"勾选状态
      _rememberWebdav = await WebdavProfileStore.isRememberEnabled();

      // 勾选过且持久化文件存在时，优先用文件内容回填
      // （App 卸载重装后 app_settings 丢失，但 Music 目录的文件还在）
      if (_rememberWebdav) {
        final profile = await WebdavProfileStore.read();

        if (profile != null && mounted) {
          setState(() {
            _urlController.text = profile['serverUrl']?.toString() ?? '';
            _usernameController.text = profile['username']?.toString() ?? '';
            _remotePathController.text =
                profile['remotePath']?.toString() ?? '';
            _filledFromFile = true;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _remotePathController.dispose();
    _urlFocusNode.dispose();
    super.dispose();
  }

  // ============================================================
  // 构建
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final configValue = ref.watch(syncConfigProvider);
    final status = ref.watch(serverStatusProvider);
    final lastBackupAt = ref.watch(lastBackupProvider);
    final backupsValue = ref.watch(remoteBackupsProvider);

    // 配置加载完成后初始化表单（只初始化一次；
    // 若已从 .kohane_music.json 回填，则以文件内容为准）
    if (!_formInitialized) {
      configValue.whenData((config) {
        if (config != null && !_filledFromFile) {
          _urlController.text = config.serverUrl;
          _usernameController.text = config.username;
          _passwordController.text = config.password;
          _remotePathController.text = config.remotePath;
          _frequency = config.autoBackup;
        }
        _formInitialized = true;
      });
    }

    final busy = _testing || _saving || _syncing || _restoring;

    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '同步设置',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          _buildStatusCard(status, lastBackupAt, busy),
          const SizedBox(height: 20),
          _buildSectionHeader('同步方案'),
          const SizedBox(height: 8),
          _buildCardGroup([
            _buildListTile(
              icon: Icons.cloud_outlined,
              iconBgColor: const Color(0xFF0984E3),
              title: '同步方案',
              subtitle: 'WebDAV',
              onTap: _chooseScheme,
            ),
            _buildDivider(),
            _buildListTile(
              icon: Icons.autorenew_rounded,
              iconBgColor: const Color(0xFF6C5CE7),
              title: '自动备份频率',
              subtitle: _frequencyLabel(_frequency),
              onTap: busy ? null : _chooseFrequency,
            ),
          ]),
          const SizedBox(height: 20),
          _buildSectionHeader('WebDAV 配置'),
          const SizedBox(height: 8),
          _buildCardGroup([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  // 快捷输入按钮（填充网址常用片段）
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final text in const [
                          'http://',
                          'https://',
                          'webdav',
                          'com',
                          'cn',
                          '/',
                          '.',
                          ':',
                        ])
                          _buildQuickInputButton(text),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _urlController,
                    focusNode: _urlFocusNode,
                    hint: '服务器地址，如 https://example.com:5005/webdav',
                    icon: Icons.link_rounded,
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _usernameController,
                    hint: '用户名',
                    icon: Icons.person_outline_rounded,
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _passwordController,
                    hint: '密码',
                    icon: Icons.lock_outline_rounded,
                    obscure: !_passwordVisible,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _passwordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: context.appColors.secondaryText,
                      ),
                      onPressed: () {
                        setState(() {
                          _passwordVisible = !_passwordVisible;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildTextField(
                    controller: _remotePathController,
                    hint: '远端目录（留空默认 ${SyncConfig.defaultRemotePath}）',
                    icon: Icons.folder_outlined,
                  ),
                  const SizedBox(height: 4),
                  // 是否持久化 WebDAV 信息到 Music 目录隐藏文件
                  Row(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _rememberWebdav,
                          activeColor: const Color(0xFF6C5CE7),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: busy
                              ? null
                              : (value) {
                                  _onRememberWebdavChanged(value ?? true);
                                },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: busy
                              ? null
                              : () {
                                  _onRememberWebdavChanged(!_rememberWebdav);
                                },
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              '记住服务器地址、用户名、远端目录到 Music 目录'
                              '（卸载重装后可自动回填，密码不保存）',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.appColors.secondaryText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : _testConnection,
                          icon: _testing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.wifi_tethering_rounded,
                                  size: 18,
                                ),
                          label: Text(_testing ? '测试中…' : '测试连接'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF6C5CE7),
                            side: const BorderSide(color: Color(0xFF6C5CE7)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(23),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : _saveConfig,
                          icon: _saving
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.appColors.cardBg,
                                  ),
                                )
                              : const Icon(Icons.save_outlined, size: 18),
                          label: Text(_saving ? '保存中…' : '保存配置'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6C5CE7),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(23),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 20),
          _buildSectionHeader('恢复数据'),
          const SizedBox(height: 8),
          _buildCardGroup([
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '从远端备份中恢复（用于重装应用后找回数据）',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                      GestureDetector(
                        onTap: busy
                            ? null
                            : () async {
                                await ref
                                    .read(serverStatusProvider.notifier)
                                    .check();
                                await ref
                                    .read(remoteBackupsProvider.notifier)
                                    .refresh();
                              },
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: Color(0xFF6C5CE7),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildBackupsList(backupsValue, busy),
                ],
              ),
            ),
          ]),
          const KohaneBottomInsetSpace(),
        ],
      ),
    );
  }

  // ============================================================
  // 状态卡片（服务器状态 + 最后同步 + 立即同步按钮）
  // ============================================================

  Widget _buildStatusCard(
    SyncServerStatus status,
    int? lastBackupAt,
    bool busy,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00B894), Color(0xFF019875)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00B894).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _statusColor(status),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _statusColor(status).withOpacity(0.6),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _statusText(status),
                style: TextStyle(
                  color: context.appColors.cardBg,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '最后同步：${_formatTimestamp(lastBackupAt)}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: busy ? null : _syncNow,
              icon: _syncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF00B894),
                      ),
                    )
                  : const Icon(Icons.sync_rounded, size: 18),
              label: Text(_syncing ? '同步中…' : '立即同步（上传备份）'),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.appColors.cardBg,
                foregroundColor: const Color(0xFF00B894),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(21),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 备份列表
  // ============================================================
  Widget _buildBackupsList(AsyncValue<List<RemoteBackup>?> value, bool busy) {
    return value.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          '无法获取备份列表，请检查服务器配置',
          style: TextStyle(fontSize: 12, color: context.appColors.secondaryText),
        ),
      ),
      data: (backups) {
        if (backups == null) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              '请先保存 WebDAV 配置',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          );
        }

        if (backups.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              '远端暂无备份',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: backups.length,
          separatorBuilder: (_, _) => Divider(
            height: 1,
            thickness: 0.6,
            color: context.appColors.divider,
          ),
          itemBuilder: (context, index) {
            final backup = backups[index];

            // 旧格式（仅数据库 .db）备份：不支持恢复，置灰展示
            final isLegacy = backup.isLegacy;

            final iconColor = isLegacy
                ? context.appColors.tertiaryText
                : const Color(0xFF0984E3);

            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.description_outlined,
                  color: iconColor,
                  size: 20,
                ),
              ),
              title: Text(
                backup.name,
                style: TextStyle(fontSize: 13, color: context.appColors.primaryText),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                isLegacy
                    ? '旧格式备份（仅数据库），不支持恢复'
                    : '${_formatMTime(backup.mTime)} · ${_formatSize(backup.size)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              trailing: Icon(
                isLegacy ? Icons.block_rounded : Icons.download_rounded,
                color: context.appColors.iconMuted,
                size: 20,
              ),
              onTap: busy
                  ? null
                  : () {
                      if (isLegacy) {
                        KohaneToast.warning(context, '该备份为旧格式（仅数据库），不支持恢复');
                        return;
                      }

                      _restore(backup);
                    },
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 操作
  // ============================================================

  /// 选择同步方案（当前仅 WebDAV，其余占位）
  Future<void> _chooseScheme() async {
    await KohaneActionSheet.show(
      context: context,
      title: '同步方案',
      subtitle: '选择数据同步使用的方案',
      items: [
        KohaneActionSheetItem(
          id: 'webdav',
          icon: Icons.cloud_outlined,
          title: 'WebDAV',
          subtitle: '使用 WebDAV 服务器备份与恢复',
          trailing: const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF6C5CE7),
            size: 20,
          ),
          onTap: () {},
        ),
        const KohaneActionSheetItem(
          id: 'coming_soon',
          icon: Icons.more_horiz_rounded,
          title: '更多方案',
          subtitle: '即将支持',
          onTap: null,
        ),
      ],
    );
  }

  /// 选择自动备份频率
  Future<void> _chooseFrequency() async {
    await KohaneActionSheet.show(
      context: context,
      title: '自动备份频率',
      subtitle: '应用启动检查到服务器可用时，按此频率自动备份',
      items: [
        for (final option in SyncConfig.frequencyOptions)
          KohaneActionSheetItem(
            id: option.key,
            icon: Icons.autorenew_rounded,
            title: option.value,
            trailing: option.key == _frequency
                ? const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF6C5CE7),
                    size: 20,
                  )
                : null,
            onTap: () {
              setState(() {
                _frequency = option.key;
              });
            },
          ),
      ],
    );
  }

  /// 从表单构建配置，校验不通过时提示并返回 null
  SyncConfig? _buildConfigFromForm() {
    final url = _urlController.text.trim();

    if (url.isEmpty) {
      KohaneToast.warning(context, '请输入服务器地址');
      return null;
    }

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      KohaneToast.warning(context, '服务器地址须以 http:// 或 https:// 开头');
      return null;
    }

    if (_usernameController.text.trim().isEmpty) {
      KohaneToast.warning(context, '请输入用户名');
      return null;
    }

    return SyncConfig(
      scheme: SyncConfig.schemeWebdav,
      serverUrl: url,
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      remotePath: _remotePathController.text.trim(),
      autoBackup: _frequency,
    );
  }

  /// 测试连接（使用表单当前填写的值，不要求先保存）
  Future<void> _testConnection() async {
    final config = _buildConfigFromForm();

    if (config == null) {
      return;
    }

    setState(() {
      _testing = true;
    });

    try {
      await WebdavService(config).ping();

      ref.read(serverStatusProvider.notifier).state = SyncServerStatus.online;

      if (mounted) {
        KohaneToast.success(context, '连接成功');
      }
    } catch (e) {
      ref.read(serverStatusProvider.notifier).state = SyncServerStatus.offline;

      if (mounted) {
        KohaneToast.error(context, '连接失败：${_shortError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _testing = false;
        });
      }
    }
  }

  /// 勾选/取消「记住 WebDAV 信息」。
  ///
  /// 选中时需能写入 Music 目录隐藏文件，按全盘扫描同一套流程
  /// 检查并申请「所有文件访问」权限；未授权则保持未勾选。
  Future<void> _onRememberWebdavChanged(bool next) async {
    if (next) {
      final granted = await FullDiskScanPermission().handle(context);
      if (!mounted) return;
      if (!granted) {
        setState(() {
          _rememberWebdav = false;
        });
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _rememberWebdav = next;
    });
  }

  /// 保存配置
  Future<void> _saveConfig() async {
    final config = _buildConfigFromForm();

    if (config == null) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await ref.read(syncConfigProvider.notifier).save(config);

      // 保存"记住"勾选状态，并按勾选写入/删除 Music 目录的隐藏文件
      await WebdavProfileStore.setRememberEnabled(_rememberWebdav);

      if (_rememberWebdav) {
        // 写入前再走一遍权限流程，避免仅进页勾选过、之后被系统收回权限。
        final granted = await FullDiskScanPermission().handle(context);
        if (!mounted) return;
        if (!granted) {
          KohaneToast.warning(
            context,
            '配置已保存，但未获得所有文件访问权限，无法写入 Music 目录',
          );
        } else {
          try {
            await WebdavProfileStore.write(
              serverUrl: config.serverUrl,
              username: config.username,
              remotePath: config.remotePath,
            );
          } catch (e) {
            // 写入失败（如缺少存储权限）不影响配置本身
            if (mounted) {
              KohaneToast.warning(
                context,
                '配置已保存，但写入 Music 目录失败（可能没有存储权限）',
              );
            }
          }
        }
      } else {
        await WebdavProfileStore.delete();
      }

      // 保存成功后用新配置检查一次连通性
      await ref.read(serverStatusProvider.notifier).check();

      // 用新配置刷新下方"恢复数据"的备份列表，
      // 保存前远端不可用导致的空列表/错误态会自动恢复
      await ref.read(remoteBackupsProvider.notifier).refresh();

      if (mounted) {
        KohaneToast.success(context, '配置已保存');
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '保存失败：${_shortError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  /// 立即同步（上传备份）
  Future<void> _syncNow() async {
    setState(() {
      _syncing = true;
    });

    try {
      final timestamp = await ref.read(syncRepositoryProvider).backupNow();

      ref.read(lastBackupProvider.notifier).update(timestamp);
      ref.read(serverStatusProvider.notifier).state = SyncServerStatus.online;
      ref.read(remoteBackupsProvider.notifier).refresh();

      if (mounted) {
        KohaneToast.success(context, '备份成功');
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '备份失败：${_shortError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
        });
      }
    }
  }

  /// 从远端备份恢复
  Future<void> _restore(RemoteBackup backup) async {
    // 旧格式（仅数据库 .db）备份不支持恢复
    if (backup.isLegacy) {
      KohaneToast.warning(context, '该备份为旧格式（仅数据库），不支持恢复');
      return;
    }

    // 先确认，覆盖式恢复不可撤销
    final confirmed = await KohaneConfirmDialog.show(
      context: context,
      title: '恢复数据',
      subtitle:
          '将使用备份「${backup.name}」覆盖当前全部数据'
          '（歌曲、歌单、收藏、统计等），此操作不可撤销。'
          '建议先执行一次"立即同步"备份当前数据。',
      confirmText: '恢复',
      cancelText: '取消',
      isDestructive: true,
      topIcon: Icons.restore_rounded,
    );

    if (!confirmed) {
      return;
    }

    setState(() {
      _restoring = true;
    });

    try {
      await ref.read(syncRepositoryProvider).restoreBackup(backup);

      if (!mounted) {
        return;
      }

      // 恢复后 App 私有目录的封面缓存已被清空（重装场景），
      // 数据库里的封面路径全部失效。
      // 在提示重启前先把缺失的封面重建出来，
      // 用户重启应用后封面直接可用。
      await CoverRebuildService.run(context, ref);

      if (!mounted) {
        return;
      }

      // 恢复完成后需要重启应用，各页面的数据才会重新加载
      final restart = await KohaneConfirmDialog.show(
        context: context,
        title: '恢复成功',
        subtitle: '数据已恢复，重启应用后生效',
        confirmText: '重启应用',
        cancelText: '稍后手动重启',
        topIcon: Icons.check_circle_outline_rounded,
        iconGradientColors: const [Color(0xFF00B894), Color(0xFF019875)],
      );

      if (restart) {
        await SystemNavigator.pop();
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '恢复失败：${_shortError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _restoring = false;
        });
      }
    }
  }

  // ============================================================
  // 通用 UI 组件（与设置主页风格保持一致）
  // ============================================================

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: context.appColors.secondaryText,
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: context.appColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // 裁剪 ListTile 矩形水波纹，避免圆角处溢出三角
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    required VoidCallback? onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconBgColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.appColors.primaryText,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.appColors.iconMuted,
        size: 22,
      ),
      onTap: onTap,
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 56,
      endIndent: 16,
      color: context.appColors.divider,
    );
  }

  /// 网址快捷输入按钮（http:// https:// / . webdav :），
  /// 点击把对应文字插入到地址输入框光标处
  Widget _buildQuickInputButton(String text) {
    return GestureDetector(
      onTap: () => _appendToUrl(text),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: context.appColors.divider,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE4E7EF)),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6C5CE7),
          ),
        ),
      ),
    );
  }

  /// 把文字插入到地址输入框的光标位置，
  /// 没有有效光标时追加到末尾
  void _appendToUrl(String text) {
    final value = _urlController.value;
    final selection = value.selection;
    final baseText = value.text;

    final String newText;
    final int newOffset;

    if (selection.isValid &&
        selection.start >= 0 &&
        selection.start <= baseText.length &&
        selection.end <= baseText.length) {
      newText =
          baseText.substring(0, selection.start) +
          text +
          baseText.substring(selection.end);
      newOffset = selection.start + text.length;
    } else {
      newText = baseText + text;
      newOffset = newText.length;
    }

    _urlController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
    );

    // 插入后聚焦地址输入框，方便继续输入
    _urlFocusNode.requestFocus();
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    FocusNode? focusNode,
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      obscureText: obscure,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        prefixIcon: Icon(icon, size: 18, color: Colors.grey),
        suffixIcon: suffixIcon,
        hintText: hint,
        hintStyle: TextStyle(color: context.appColors.secondaryText, fontSize: 13),
        filled: true,
        fillColor: context.appColors.divider,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
      ),
    );
  }

  // ============================================================
  // 文案与格式化
  // ============================================================

  Color _statusColor(SyncServerStatus status) {
    switch (status) {
      case SyncServerStatus.online:
        return const Color(0xFFFFFFFF);
      case SyncServerStatus.offline:
        return const Color(0xFFFFEAA7);
      case SyncServerStatus.checking:
      case SyncServerStatus.notConfigured:
      case SyncServerStatus.unknown:
        return context.appColors.iconMuted;
    }
  }

  String _statusText(SyncServerStatus status) {
    switch (status) {
      case SyncServerStatus.online:
        return '服务器在线';
      case SyncServerStatus.offline:
        return '服务器离线';
      case SyncServerStatus.checking:
        return '正在检查服务器…';
      case SyncServerStatus.notConfigured:
        return '未配置同步';
      case SyncServerStatus.unknown:
        return '尚未检查';
    }
  }

  String _frequencyLabel(String frequency) {
    for (final option in SyncConfig.frequencyOptions) {
      if (option.key == frequency) {
        return option.value;
      }
    }
    return SyncConfig.autoBackupDaily;
  }

  /// 格式化同步时间为相对时间：刚刚 / n分钟前 / n小时前 / n天前 / n个月前 / n年前
  String _formatTimestamp(int? timestamp) {
    if (timestamp == null) {
      return '从未备份';
    }

    final diff = DateTime.now().millisecondsSinceEpoch - timestamp;

    // 未来时间或一分钟内都算"刚刚"
    if (diff < 60 * 1000) {
      return '刚刚';
    }

    final minutes = diff ~/ (60 * 1000);
    if (minutes < 60) {
      return '$minutes分钟前';
    }

    final hours = minutes ~/ 60;
    if (hours < 24) {
      return '$hours小时前';
    }

    final days = hours ~/ 24;
    if (days < 30) {
      return '$days天前';
    }

    final months = days ~/ 30;
    if (months < 12) {
      return '$months个月前';
    }

    return '${months ~/ 12}年前';
  }

  String _formatMTime(DateTime? mTime) {
    if (mTime == null) {
      return '时间未知';
    }

    final local = mTime.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }

  String _shortError(Object e) {
    final s = e.toString();

    if (s.length > 80) {
      return '${s.substring(0, 80)}…';
    }

    return s;
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../data/models/media_source_model.dart';
import '../../data/services/external_media_settings.dart';
import '../../data/repositories/media_source_repository.dart';
import '../providers/media_source_provider.dart';
import '../../data/services/openlist_scan_flow.dart';

/// 添加 / 编辑 OpenList 媒体服务器。
class MediaSourceEditPage extends ConsumerStatefulWidget {
  const MediaSourceEditPage({super.key, this.existing});

  final MediaSourceModel? existing;

  @override
  ConsumerState<MediaSourceEditPage> createState() =>
      _MediaSourceEditPageState();
}

class _MediaSourceEditPageState extends ConsumerState<MediaSourceEditPage> {
  final _nameController = TextEditingController();
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _rootPathController = TextEditingController(text: '/');

  bool _passwordVisible = false;
  bool _enabled = true;
  bool _saving = false;
  bool _testing = false;
  RemoteFilenameStyle _filenameStyle = RemoteFilenameStyle.none;
  bool _deepScan = false;
  List<LyricsSource> _mediaPriority =
      List<LyricsSource>.from(kDefaultLyricsPriority);
  ExternalMediaMode _externalMediaMode = ExternalMediaMode.shared;
  final _lyricsDirController = TextEditingController();
  final _coverDirController = TextEditingController();

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameController.text = e.name;
      _urlController.text = e.baseUrl;
      _usernameController.text = e.username;
      _passwordController.text = e.password;
      _rootPathController.text = e.rootPath;
      _enabled = e.enabled;
      _filenameStyle = e.filenameStyle;
      _mediaPriority = List<LyricsSource>.from(e.lyricsPriority);
      _externalMediaMode = e.externalMediaMode;
      _lyricsDirController.text = e.lyricsDir;
      _coverDirController.text = e.coverDir;
      _deepScan = e.enableDeepScan;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _rootPathController.dispose();
    _lyricsDirController.dispose();
    _coverDirController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: colors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          _isEdit ? '编辑服务器' : '添加服务器',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          KohaneBottomInset.ofContext(ref, context) + 24,
        ),
        children: [
          Text(
            '类型：OpenList（兼容 Alist 登录与文件 API）\n'
            '地址填写站点根 URL，例如 https://example.com，不要带 /api。',
            style: TextStyle(fontSize: 12, color: colors.secondaryText),
          ),
          const SizedBox(height: 16),
          _field(
            label: '显示名称',
            controller: _nameController,
            hint: '例如：家里 NAS',
          ),
          _field(
            label: '服务器地址',
            controller: _urlController,
            hint: 'https://example.com',
            keyboardType: TextInputType.url,
          ),
          _field(
            label: '用户名',
            controller: _usernameController,
            hint: 'admin',
          ),
          _field(
            label: '密码',
            controller: _passwordController,
            hint: '登录密码',
            obscure: !_passwordVisible,
            suffix: IconButton(
              onPressed: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
              icon: Icon(
                _passwordVisible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: colors.secondaryText,
              ),
            ),
          ),
          _field(
            label: '音乐根目录',
            controller: _rootPathController,
            hint: '/',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '启用',
              style: TextStyle(color: colors.primaryText),
            ),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          const SizedBox(height: 8),
          Text(
            '文件名解析',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.secondaryText,
            ),
          ),
          const SizedBox(height: 6),
          ...RemoteFilenameStyle.values.map((style) {
            return RadioListTile<RemoteFilenameStyle>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                style.displayName,
                style: TextStyle(color: colors.primaryText, fontSize: 14),
              ),
              value: style,
              groupValue: _filenameStyle,
              onChanged: (v) {
                if (v != null) setState(() => _filenameStyle = v);
              },
            );
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '保存后深扫元数据',
              style: TextStyle(color: colors.primaryText),
            ),
            subtitle: Text(
              'Range 读文件头解析标签/时长/封面/歌词；源不支持则自动跳过',
              style: TextStyle(fontSize: 12, color: colors.secondaryText),
            ),
            value: _deepScan,
            onChanged: (v) => setState(() => _deepScan = v),
          ),
          const SizedBox(height: 12),
          Text(
            '本服务器 · 歌词与封面',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.secondaryText,
            ),
          ),
          Text(
            '与设置页「外置歌词与封面」逻辑一致，但配置仅作用于本服务器。'
            '歌词与封面共用同一套优先级：内嵌 → 同目录 → 配置目录。',
            style: TextStyle(fontSize: 12, color: colors.secondaryText),
          ),
          const SizedBox(height: 10),
          Text(
            '来源优先级（歌词 / 封面共用）',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.secondaryText,
            ),
          ),
          ...List.generate(_mediaPriority.length, (index) {
            final src = _mediaPriority[index];
            final desc = switch (src) {
              LyricsSource.embedded => '音频内嵌歌词与封面',
              LyricsSource.sameDir => '远程同目录 .lrc / 封面图',
              LyricsSource.configDir => '本机外置目录中的同名 .lrc / 封面图',
            };
            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                '${index + 1}. ${src.label}',
                style: TextStyle(color: colors.primaryText, fontSize: 14),
              ),
              subtitle: Text(
                desc,
                style: TextStyle(fontSize: 11, color: colors.secondaryText),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_upward, size: 20),
                    onPressed: index == 0
                        ? null
                        : () => setState(() {
                              final item = _mediaPriority.removeAt(index);
                              _mediaPriority.insert(index - 1, item);
                            }),
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward, size: 20),
                    onPressed: index >= _mediaPriority.length - 1
                        ? null
                        : () => setState(() {
                              final item = _mediaPriority.removeAt(index);
                              _mediaPriority.insert(index + 1, item);
                            }),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          Text(
            '文件夹模式',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.secondaryText,
            ),
          ),
          RadioListTile<ExternalMediaMode>(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '歌词和封面在同一个文件夹',
              style: TextStyle(color: colors.primaryText, fontSize: 14),
            ),
            subtitle: Text(
              '只配置一个路径，同时用于 .lrc 与封面图',
              style: TextStyle(fontSize: 11, color: colors.secondaryText),
            ),
            value: ExternalMediaMode.shared,
            groupValue: _externalMediaMode,
            onChanged: (v) {
              if (v != null) setState(() => _externalMediaMode = v);
            },
          ),
          RadioListTile<ExternalMediaMode>(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '分别指定文件夹',
              style: TextStyle(color: colors.primaryText, fontSize: 14),
            ),
            subtitle: Text(
              '歌词文件夹与封面文件夹各自独立',
              style: TextStyle(fontSize: 11, color: colors.secondaryText),
            ),
            value: ExternalMediaMode.separate,
            groupValue: _externalMediaMode,
            onChanged: (v) {
              if (v != null) setState(() => _externalMediaMode = v);
            },
          ),
          _field(
            label: _externalMediaMode == ExternalMediaMode.shared
                ? '歌词与封面文件夹（本机路径，可空=用全局设置）'
                : '歌词文件夹（本机路径，可空=用全局设置）',
            controller: _lyricsDirController,
            hint: '/storage/emulated/0/Lyrics',
          ),
          if (_externalMediaMode == ExternalMediaMode.separate)
            _field(
              label: '封面文件夹（本机路径，可空=用全局设置）',
              controller: _coverDirController,
              hint: '/storage/emulated/0/Covers',
            ),
          Text(
            '匹配规则：歌词「主文件名.lrc」；封面同名图或 cover/folder/album'
            '（jpg/png/webp）。空路径时回退到全局「外置歌词与封面」目录。',
            style: TextStyle(fontSize: 12, color: colors.secondaryText),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _testing || _saving ? null : _onTest,
                  child: _testing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('测试连接'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _saving || _testing ? null : _onSave,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_isEdit ? '保存' : '添加'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    String? hint,
    bool obscure = false,
    TextInputType? keyboardType,
    Widget? suffix,
  }) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.secondaryText,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboardType,
            style: TextStyle(color: colors.primaryText),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: colors.tertiaryText),
              filled: true,
              fillColor: colors.cardBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              suffixIcon: suffix,
            ),
          ),
        ],
      ),
    );
  }

  MediaSourceModel _buildModel({String token = ''}) {
    final repo = ref.read(mediaSourceRepositoryProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = widget.existing;
    final baseUrl = _urlController.text.trim();
    final username = _usernameController.text.trim();

    var name = _nameController.text.trim();
    if (name.isEmpty) {
      name = MediaSourceType.openlist.displayName;
    }

    var root = _rootPathController.text.trim();
    if (root.isEmpty) root = '/';
    if (!root.startsWith('/')) root = '/$root';

    final id = existing?.id ??
        repo.createSourceId(
          type: MediaSourceType.openlist,
          baseUrl: baseUrl,
          username: username,
          rootPath: root,
        );

    return MediaSourceModel(
      id: id,
      name: name,
      type: MediaSourceType.openlist,
      baseUrl: baseUrl,
      username: username,
      password: _passwordController.text,
      token: token.isNotEmpty ? token : (existing?.token ?? ''),
      rootPath: root,
      enabled: _enabled,
      filenameStyle: _filenameStyle,
      lyricsPriority: List<LyricsSource>.from(_mediaPriority),
      externalMediaMode: _externalMediaMode,
      lyricsDir: _lyricsDirController.text.trim(),
      coverDir: _coverDirController.text.trim(),
      enableDeepScan: _deepScan,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
  }

  Future<void> _onTest() async {
    if (_urlController.text.trim().isEmpty) {
      KohaneToast.error(context, '请填写服务器地址');
      return;
    }
    setState(() => _testing = true);
    try {
      final model = _buildModel();
      await ref.read(mediaSourceRepositoryProvider).testAndUpdateToken(model);
      ref.invalidate(mediaSourcesProvider);
      if (mounted) {
        KohaneToast.success(context, '连接成功，已保存 token');
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _onSave() async {
    if (_urlController.text.trim().isEmpty) {
      KohaneToast.error(context, '请填写服务器地址');
      return;
    }
    setState(() => _saving = true);
    try {
      final model = _buildModel();
      await ref.read(mediaSourceRepositoryProvider).saveSource(model);
      ref.invalidate(mediaSourcesProvider);
      if (!mounted) return;
      final deep = _deepScan;
      final id = model.id;
      setState(() => _saving = false);
      await OpenListScanFlow.run(
        context,
        ref,
        sourceId: id,
        enableDeepScan: deep,
      );
      if (mounted) {
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, e.toString());
      }
      if (mounted) setState(() => _saving = false);
    }
  }
}

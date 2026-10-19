import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/services/music_file_scanner.dart';
import '../../../../../core/widgets/kohane_bottom_inset.dart';
import '../../../../../core/widgets/kohane_toast.dart';
import '../../../../songs/data/models/song_model.dart';
import '../../../../songs/data/repositories/music_repository.dart';
import '../../../../songs/presentation/providers/song_list_provider.dart';
import '../../data/services/music_scan_flow.dart';
import '../../data/services/scan_settings.dart';
import '../../../../../core/theme/app_colors.dart';

/// 修复索引页。
///
/// 用于"音乐文件被移动 / 重命名"后的手动修复：
///
/// 1. 「失联歌曲」= 数据库里有记录、但磁盘上已不存在
/// 2. 「新发现的文件」= 磁盘上有、但数据库里没有
///
/// 用户从两个列表中各选一个手动配对：
/// 配对后旧记录的 path 被更新为新路径，id 不变，
/// 收藏 / 歌单 / 历史 / 统计全部保留。
///
/// 未配对且确认文件已删除的失联歌曲，可标记删除。
class RepairIndexPage extends ConsumerStatefulWidget {
  const RepairIndexPage({super.key});

  @override
  ConsumerState<RepairIndexPage> createState() => _RepairIndexPageState();
}

class _RepairIndexPageState extends ConsumerState<RepairIndexPage> {
  /// 是否正在分析。
  bool _loading = true;

  /// 分析失败信息。
  String? _error;

  /// 失联歌曲（数据库有、磁盘无）。
  List<SongModel> _missingSongs = const [];

  /// 新发现的文件（磁盘有、数据库无）。
  List<String> _unknownFiles = const [];

  /// 当前选中的失联歌曲 id。
  String? _selectedMissingId;

  /// 当前选中的新文件路径。
  String? _selectedUnknownPath;

  /// 已确认的配对。
  ///
  /// 直接把 SongModel 存进来，取消配对时原样放回列表，
  /// 不需要额外的备份。
  final List<({SongModel song, String newPath})> _pairs = [];

  /// 已标记删除的失联歌曲 id。
  final Set<String> _deleteIds = {};

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  /// 对比数据库与磁盘，找出失联歌曲和新文件。
  Future<void> _analyze() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final directories = await ScanSettings.getDirectories();

      final config = MusicScannerConfig(
        rootPaths: directories,
        excludedDirectories: MusicScanFlow.defaultExcludedDirectories,
      );

      // 只收集路径，不解析音频，速度很快
      final scanner = MusicFileScanner(config: config);
      final diskPaths = await scanner.scanPaths();

      final allSongs = await MusicRepository().getSongs();
      final songs = allSongs.where((s) => s.isLocalSource).toList();

      final diskPathSet = diskPaths.toSet();
      final dbPathSet = songs.map((song) => song.path).toSet();

      final missing = <SongModel>[];

      for (final song in songs) {
        if (diskPathSet.contains(song.path)) {
          continue;
        }

        // 文件仍然存在，只是不在当前扫描范围内
        // （例如所属文件夹被移出了扫描范围）。
        // 与 syncMusicLibrary 的保留规则保持一致，
        // 不算失联，避免被误删。
        if (File(song.path).existsSync()) {
          continue;
        }

        missing.add(song);
      }

      final unknown =
          diskPaths.where((path) => !dbPathSet.contains(path)).toList()..sort();

      if (mounted) {
        setState(() {
          _missingSongs = missing;
          _unknownFiles = unknown;
          _selectedMissingId = null;
          _selectedUnknownPath = null;
          _pairs.clear();
          _deleteIds.clear();
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  /// 确认当前选中的两个条目配对。
  void _confirmPair() {
    final missingId = _selectedMissingId;
    final unknownPath = _selectedUnknownPath;

    if (missingId == null || unknownPath == null) {
      return;
    }

    final song = _missingSongs.firstWhere((s) => s.id == missingId);

    setState(() {
      _pairs.add((song: song, newPath: unknownPath));
      _missingSongs = _missingSongs.where((s) => s.id != missingId).toList();
      _unknownFiles = _unknownFiles
          .where((path) => path != unknownPath)
          .toList();
      _selectedMissingId = null;
      _selectedUnknownPath = null;
    });
  }

  /// 取消一条已确认的配对。
  void _cancelPair(int index) {
    final pair = _pairs[index];

    setState(() {
      _pairs.removeAt(index);
      _missingSongs = [..._missingSongs, pair.song]
        ..sort((a, b) => a.path.compareTo(b.path));
      _unknownFiles = [..._unknownFiles, pair.newPath]..sort();
    });
  }

  /// 应用全部配对和删除。
  Future<void> _apply() async {
    try {
      await MusicRepository().applyIndexRepairs(
        relLinks: _pairs
            .map((pair) => (songId: pair.song.id, newPath: pair.newPath))
            .toList(),
        deleteSongIds: _deleteIds.toList(),
      );

      ref.invalidate(songsProvider);

      final pairCount = _pairs.length;
      final deleteCount = _deleteIds.length;

      if (mounted) {
        KohaneToast.success(context, '修复完成：配对 $pairCount 首，删除 $deleteCount 首');

        // 重新分析，处理剩下的条目
        await _analyze();
      }
    } catch (e) {
      if (mounted) {
        KohaneToast.error(context, '修复失败：$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: context.appColors.scaffoldBg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          '修复索引',
          style: TextStyle(
            color: context.appColors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _buildBody(),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF6C5CE7)),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: Color(0xFFFF7675),
              ),
              const SizedBox(height: 12),
              Text(
                '分析失败：$_error',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.appColors.secondaryText),
              ),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: _analyze, child: const Text('重试')),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        KohaneBottomInset.ofContext(ref, context),
      ),
      children: [
        // 警告卡片
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFF7675).withOpacity(0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            '移动或重命名过音乐文件后，请先在当前页完成配对，'
            '再点击「开始扫描」。\n直接扫描会把失联歌曲连同其收藏、'
            '歌单引用一起删除，无法恢复。',
            style: TextStyle(
              fontSize: 13,
              color: context.appColors.primaryText,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 已配对的列表
        if (_pairs.isNotEmpty) ...[
          _buildSectionTitle('已配对（${_pairs.length}）'),
          const SizedBox(height: 8),
          ...List.generate(_pairs.length, (index) {
            final pair = _pairs[index];

            return _buildItemCard(
              icon: Icons.link_rounded,
              iconColor: const Color(0xFF00B894),
              title: pair.song.title ?? pair.song.fileName,
              subtitle: '新位置：${pair.newPath}',
              trailing: IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  color: context.appColors.secondaryText,
                  size: 20,
                ),
                onPressed: () => _cancelPair(index),
              ),
            );
          }),
          const SizedBox(height: 16),
        ],

        // 失联歌曲
        _buildSectionTitle('失联歌曲（${_missingSongs.length}）'),
        const SizedBox(height: 8),
        if (_missingSongs.isEmpty)
          _buildEmptyHint('没有失联歌曲')
        else
          ...List.generate(_missingSongs.length, (index) {
            final song = _missingSongs[index];
            final selected = _selectedMissingId == song.id;
            final markedDelete = _deleteIds.contains(song.id);

            return _buildItemCard(
              icon: Icons.music_note_rounded,
              iconColor: markedDelete
                  ? const Color(0xFFFF7675)
                  : const Color(0xFF6C5CE7),
              title: song.title ?? song.fileName,
              subtitle: song.path,
              backgroundColor: selected
                  ? const Color(0xFF6C5CE7).withOpacity(0.08)
                  : Colors.white,
              onTap: markedDelete
                  ? null
                  : () {
                      setState(() {
                        _selectedMissingId = selected ? null : song.id;
                      });
                    },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF6C5CE7),
                      size: 22,
                    ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (markedDelete) {
                          _deleteIds.remove(song.id);
                        } else {
                          _deleteIds.add(song.id);
                          if (_selectedMissingId == song.id) {
                            _selectedMissingId = null;
                          }
                        }
                      });
                    },
                    child: Text(
                      markedDelete ? '取消删除' : '删除',
                      style: TextStyle(
                        fontSize: 12,
                        color: markedDelete
                            ? Colors.grey
                            : const Color(0xFFFF7675),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 16),

        // 新发现的文件
        _buildSectionTitle('新发现的文件（${_unknownFiles.length}）'),
        const SizedBox(height: 8),
        if (_unknownFiles.isEmpty)
          _buildEmptyHint('没有新文件')
        else
          ...List.generate(_unknownFiles.length, (index) {
            final path = _unknownFiles[index];
            final selected = _selectedUnknownPath == path;

            return _buildItemCard(
              icon: Icons.audio_file_rounded,
              iconColor: const Color(0xFF00CEC9),
              title: path.split('/').last,
              subtitle: path,
              backgroundColor: selected
                  ? const Color(0xFF6C5CE7).withOpacity(0.08)
                  : Colors.white,
              onTap: () {
                setState(() {
                  _selectedUnknownPath = selected ? null : path;
                });
              },
              trailing: selected
                  ? const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF6C5CE7),
                      size: 22,
                    )
                  : null,
            );
          }),
      ],
    );
  }

  /// 底部操作栏。
  ///
  /// 底部留白与导航条 / 圆盘高度对齐。
  Widget? _buildBottomBar() {
    if (_loading || _error != null) {
      return null;
    }

    final canPair = _selectedMissingId != null && _selectedUnknownPath != null;
    final canApply = _pairs.isNotEmpty || _deleteIds.isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        KohaneBottomInset.ofContext(ref, context),
      ),
      child: Row(
        children: [
          // 配对按钮
          Expanded(
            child: OutlinedButton.icon(
              onPressed: canPair ? _confirmPair : null,
              icon: const Icon(Icons.link_rounded),
              label: const Text('配对'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF6C5CE7),
                side: const BorderSide(color: Color(0xFF6C5CE7)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // 应用修复按钮
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: canApply ? _apply : null,
              icon: const Icon(Icons.check_rounded),
              label: const Text('应用修复'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00B894),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 分区标题。
  Widget _buildSectionTitle(String title) {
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

  /// 空列表提示。
  Widget _buildEmptyHint(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          text,
          style: const TextStyle(fontSize: 13, color: Colors.grey),
        ),
      ),
    );
  }

  /// 通用条目卡片。
  Widget _buildItemCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Color backgroundColor = Colors.white,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: context.appColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.appColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

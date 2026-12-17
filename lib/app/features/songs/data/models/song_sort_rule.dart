import 'package:flutter/material.dart';

/// 歌曲列表排序规则。
///
/// 用于：
/// - 排序菜单执行后持久化记录
/// - 页面顶栏直接展示当前规则（文案 + 图标）
///
/// 全部歌曲与歌单共用同一套规则定义，
/// 但各自独立记忆（存不同的 key）。
enum SongSortRule {
  /// 默认顺序（从未排序，或执行了「恢复加入顺序」）。
  defaultOrder,

  /// 按歌曲名称升序。
  nameAsc,

  /// 按歌曲名称降序。
  nameDesc,

  /// 按歌手名称升序。
  artistAsc,

  /// 按歌手名称降序。
  artistDesc,

  /// 按最近播放升序。
  lastPlayedAsc,

  /// 按最近播放降序。
  lastPlayedDesc,

  /// 按最近添加升序。
  addedAsc,

  /// 按最近添加降序。
  addedDesc,

  /// 按最多播放升序。
  mostPlayedAsc,

  /// 按最多播放降序。
  mostPlayedDesc;

  /// 持久化存储用的 ID。
  String get id {
    return switch (this) {
      defaultOrder => 'default',
      nameAsc => 'name_asc',
      nameDesc => 'name_desc',
      artistAsc => 'artist_asc',
      artistDesc => 'artist_desc',
      lastPlayedAsc => 'last_played_asc',
      lastPlayedDesc => 'last_played_desc',
      addedAsc => 'added_asc',
      addedDesc => 'added_desc',
      mostPlayedAsc => 'most_played_asc',
      mostPlayedDesc => 'most_played_desc',
    };
  }

  /// 页面顶栏显示的文案。
  String get label {
    return switch (this) {
      defaultOrder => '默认顺序',
      nameAsc => '按歌曲名称升序',
      nameDesc => '按歌曲名称降序',
      artistAsc => '按歌手名称升序',
      artistDesc => '按歌手名称降序',
      lastPlayedAsc => '按最近播放升序',
      lastPlayedDesc => '按最近播放降序',
      addedAsc => '按最近添加升序',
      addedDesc => '按最近添加降序',
      mostPlayedAsc => '按最多播放升序',
      mostPlayedDesc => '按最多播放降序',
    };
  }

  /// 页面顶栏显示的图标。
  ///
  /// 与排序菜单中各选项的图标保持一致，
  /// 让用户不看文字也能识别当前规则。
  IconData get icon {
    return switch (this) {
      defaultOrder => Icons.restore_rounded,
      nameAsc => Icons.arrow_upward_rounded,
      nameDesc => Icons.arrow_downward_rounded,
      artistAsc => Icons.person_rounded,
      artistDesc => Icons.person_rounded,
      lastPlayedAsc => Icons.history_rounded,
      lastPlayedDesc => Icons.history_rounded,
      addedAsc => Icons.schedule_rounded,
      addedDesc => Icons.schedule_rounded,
      mostPlayedAsc => Icons.trending_up_rounded,
      mostPlayedDesc => Icons.trending_up_rounded,
    };
  }

  /// 从持久化 ID 解析规则。
  ///
  /// ID 为空或无法识别时返回 [SongSortRule.defaultOrder]。
  static SongSortRule fromId(String? id) {
    for (final rule in values) {
      if (rule.id == id) {
        return rule;
      }
    }

    return defaultOrder;
  }
}

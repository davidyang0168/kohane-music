
import '../../../../core/database/app_database.dart';
import '../models/user_profile.dart';

/// user_profile 表操作。
///
/// 表中只有一行数据（id 固定为 1），首次读取不存在时返回默认值。
class UserProfileDatabase {
  UserProfileDatabase({AppDatabase? database})
    : _appDatabase = database ?? AppDatabase.instance;

  final AppDatabase _appDatabase;

  /// 用户资料固定使用 id = 1 的单行存储
  static const int _rowId = 1;

  /// 读取用户资料，未设置过时返回默认值
  Future<UserProfile> getProfile() async {
    final db = await _appDatabase.database;

    final rows = await db.query(
      'user_profile',
      where: 'id = ?',
      whereArgs: [_rowId],
      limit: 1,
    );

    if (rows.isEmpty) {
      return const UserProfile();
    }

    final row = rows.first;

    return UserProfile(
      nickname: row['nickname']?.toString() ?? UserProfile.defaultNickname,
      avatar: row['avatar']?.toString() ?? '',
      cardBackground: row['card_background']?.toString() ?? '',
    );
  }

  /// 保存用户资料（存在则更新，不存在则插入）
  Future<void> saveProfile(UserProfile profile) async {
    final db = await _appDatabase.database;

    final data = <String, dynamic>{
      'id': _rowId,
      'nickname': profile.nickname,
      'avatar': profile.avatar,
      'card_background': profile.cardBackground,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };

    final count = await db.update(
      'user_profile',
      data,
      where: 'id = ?',
      whereArgs: [_rowId],
    );

    if (count == 0) {
      await db.insert('user_profile', data);
    }
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/user_profile_database.dart';
import '../../data/models/user_profile.dart';

final userProfileDatabaseProvider = Provider<UserProfileDatabase>(
  (ref) => UserProfileDatabase(),
);

/// 用户资料（昵称、头像）
final userProfileProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfile>(
      UserProfileNotifier.new,
    );

class UserProfileNotifier extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() {
    return ref.read(userProfileDatabaseProvider).getProfile();
  }

  /// 更新用户资料并刷新状态
  Future<void> updateProfile(UserProfile profile) async {
    await ref.read(userProfileDatabaseProvider).saveProfile(profile);
    state = AsyncData(profile);
  }
}

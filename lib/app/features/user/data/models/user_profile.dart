/// 用户资料模型。
class UserProfile {
  /// 默认昵称
  static const String defaultNickname = 'Kohane Music';

  final String nickname;

  /// 头像：本地文件路径或 http(s) 网络地址，
  /// 空字符串表示使用默认头像
  final String avatar;

  /// 用户卡片背景：本地文件路径或 http(s) 网络地址，
  /// 空字符串表示使用默认渐变背景
  final String cardBackground;

  const UserProfile({
    this.nickname = defaultNickname,
    this.avatar = '',
    this.cardBackground = '',
  });

  UserProfile copyWith({
    String? nickname,
    String? avatar,
    String? cardBackground,
  }) {
    return UserProfile(
      nickname: nickname ?? this.nickname,
      avatar: avatar ?? this.avatar,
      cardBackground: cardBackground ?? this.cardBackground,
    );
  }
}

import 'package:flutter/material.dart';

/// 应用语义色（亮 / 暗各一套）。
///
/// 页面与组件通过 [ThemeExtension] 读取，不要在业务里写 `isDark ?`。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.scaffoldBg,
    required this.cardBg,
    required this.primaryText,
    required this.secondaryText,
    required this.tertiaryText,
    required this.brand,
    required this.brandSoft,
    required this.divider,
    required this.iconMuted,
    required this.danger,
  });

  /// 页面底色（对应原 #F7F9FC）。
  final Color scaffoldBg;

  /// 卡片底色。
  final Color cardBg;

  /// 主文字（原 #2D3436）。
  final Color primaryText;

  /// 次要文字。
  final Color secondaryText;

  /// 更弱说明文字。
  final Color tertiaryText;

  /// 品牌紫（原 #6C5CE7）。
  final Color brand;

  /// 品牌浅底。
  final Color brandSoft;

  /// 分割线。
  final Color divider;

  /// 次要图标（箭头等）。
  final Color iconMuted;

  /// 危险操作。
  final Color danger;

  /// 浅色模式（贴近当前默认 UI）。
  static const light = AppColors(
    scaffoldBg: Color(0xFFF7F9FC),
    cardBg: Color(0xFFFFFFFF),
    primaryText: Color(0xFF2D3436),
    secondaryText: Color(0xFF636E72),
    tertiaryText: Color(0xFFB2BEC3),
    brand: Color(0xFF6C5CE7),
    brandSoft: Color(0x1A6C5CE7),
    divider: Color(0xFFF1F2F6),
    iconMuted: Color(0xFFDFE6E9),
    danger: Color(0xFFE17055),
  );

  /// 深色模式。
  static const dark = AppColors(
    scaffoldBg: Color(0xFF121418),
    cardBg: Color(0xFF1C1F26),
    primaryText: Color(0xFFF5F6FA),
    secondaryText: Color(0xFFA0A4AE),
    tertiaryText: Color(0xFF6B7280),
    brand: Color(0xFFA29BFE),
    brandSoft: Color(0x33A29BFE),
    divider: Color(0xFF2A2E36),
    iconMuted: Color(0xFF5C6370),
    danger: Color(0xFFFF7675),
  );

  @override
  AppColors copyWith({
    Color? scaffoldBg,
    Color? cardBg,
    Color? primaryText,
    Color? secondaryText,
    Color? tertiaryText,
    Color? brand,
    Color? brandSoft,
    Color? divider,
    Color? iconMuted,
    Color? danger,
  }) {
    return AppColors(
      scaffoldBg: scaffoldBg ?? this.scaffoldBg,
      cardBg: cardBg ?? this.cardBg,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      tertiaryText: tertiaryText ?? this.tertiaryText,
      brand: brand ?? this.brand,
      brandSoft: brandSoft ?? this.brandSoft,
      divider: divider ?? this.divider,
      iconMuted: iconMuted ?? this.iconMuted,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      scaffoldBg: Color.lerp(scaffoldBg, other.scaffoldBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      tertiaryText: Color.lerp(tertiaryText, other.tertiaryText, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      iconMuted: Color.lerp(iconMuted, other.iconMuted, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

/// 便捷读取。
extension AppColorsX on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}

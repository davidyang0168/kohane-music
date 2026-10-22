import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../features/settings/sync/data/sync_bootstrap.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import 'theme/hide_status_bar_provider.dart';
import 'theme/theme_mode_provider.dart';

//初始化app
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return _buildProviderScope();
  }

  //flutter_riverpod状态管理
  Widget _buildProviderScope() {
    // 使用全局根 Container，保证 runApp 之外的启动同步检查
    // 与界面内的状态读写的是同一份 Provider 状态
    return UncontrolledProviderScope(
      container: ensureAppRootContainer(),
      child: _buildScreenUtil(),
    );
  }

  //屏幕适配
  Widget _buildScreenUtil() {
    return ScreenUtilInit(
      // 1. 设计稿尺寸（单位：dp/pt），通常依据 UI 给出的设计图设置
      designSize: const Size(375, 812),
      // 2. 是否根据宽度/高度的最小值缩放文本
      minTextAdapt: true,
      // 3. 支持分屏模式下的字体适配
      splitScreenMode: true,
      // 4. 构建 MaterialApp 回调函数
      builder: _buildMaterialApp,
    );
  }

  //使用 Material App，并绑定路由；主题模式由 [themeModeProvider] 驱动。
  // [hideStatusBarProvider] 在根部 watch，以便启动时同步系统栏并保持定时器存活。
  Widget _buildMaterialApp(BuildContext context, Widget? child) {
    return Consumer(
      builder: (context, ref, _) {
        final themeMode =
            ref.watch(themeModeProvider).value ?? ThemeMode.system;
        // 仅用于驱动 Notifier.build / 定时器，不参与 UI 分支。
        ref.watch(hideStatusBarProvider);

        return MaterialApp.router(
          routerConfig: AppRouter.router,
          debugShowCheckedModeBanner: false,
          title: 'music',
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeMode,
        );
      },
    );
  }
}

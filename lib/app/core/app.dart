import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../features/settings/sync/data/sync_bootstrap.dart';
import 'router.dart';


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

  //使用 Material App，并绑定路由
  Widget _buildMaterialApp(BuildContext context, Widget? child) {
    return MaterialApp.router(
      // 注入 GoRouter 配置
      routerConfig: AppRouter.router,
      debugShowCheckedModeBanner: false,
      title: 'music',
      // theme: _buildTheme(),
    );
  }

  //自定义主题
  ThemeData _buildTheme() {
    return ThemeData(
      canvasColor: Colors.transparent,
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      useMaterial3: true,
      // 1. 设置所有 Scaffold 页面的默认背景色
      scaffoldBackgroundColor: Color.fromARGB(255, 244, 244, 244),
      // 2. 以该颜色为种子色，生成一套匹配的主题配色方案
      colorScheme: ColorScheme.fromSeed(
        seedColor: Color.fromARGB(255, 243, 243, 243),
        brightness: Brightness.light, // 如果需要深色模式可改用 Brightness.dark
      ),
    );
  }
}

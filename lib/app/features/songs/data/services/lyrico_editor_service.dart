import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lyrico 编辑结果。
enum LyricoEditResult {
  /// 成功拉起 Lyrico。
  launched,

  /// 设备未安装 Lyrico（release / debug 包都没有）。
  notInstalled,

  /// 发生错误，错误原因见 [LyricoEditorService.lastError]。
  error,
}

/// Lyrico 外部编辑服务。
///
/// 职责：
/// 1. 通过 MethodChannel 调用原生侧，把绝对路径转换成 content:// URI
/// 2. 按 Lyrico 外部编辑协议拉起编辑页
/// 3. Lyrico 保存返回、App 回到前台时，回调刷新指定歌曲
///
/// 协议来源：
/// https://github.com/Replica0110/Lyrico 外部编辑接入指南
class LyricoEditorService with WidgetsBindingObserver {
  LyricoEditorService._();

  /// 全局单例。
  static final LyricoEditorService instance = LyricoEditorService._();

  static const MethodChannel _channel = MethodChannel('kohane/lyrico');

  /// 最近一次 [openEditor] 的错误信息。
  String? lastError;

  bool _observing = false;

  /// 待刷新歌曲。
  ///
  /// key   = 歌曲 ID
  /// value = 回到前台时要执行的刷新回调
  final Map<String, VoidCallback> _pendingRefresh = {};

  /// 打开 Lyrico 编辑指定音频文件。
  ///
  /// [filePath]
  /// 原始音频的绝对路径。
  ///
  /// [songId]
  /// 歌曲在音乐库中的 ID，用于返回后定位要刷新的歌曲。
  ///
  /// [onReturnRefresh]
  /// Lyrico 保存成功、App 回到前台时执行的回调
  /// （在这里重新读取歌曲并刷新 Provider）。
  Future<LyricoEditResult> openEditor({
    required String filePath,
    required String songId,
    required VoidCallback onReturnRefresh,
  }) async {
    lastError = null;

    final file = File(filePath);

    if (!await file.exists()) {
      lastError = '音频文件不存在';
      return LyricoEditResult.error;
    }

    final Map<Object?, Object?>? response;

    try {
      response = await _channel.invokeMapMethod<Object?, Object?>('editTags', {
        'filePath': filePath,
      });
    } on PlatformException catch (e) {
      lastError = e.message;
      return LyricoEditResult.error;
    }

    final result = response?['result'] as String? ?? 'error';

    switch (result) {
      case 'launched':
        // 记录待刷新歌曲，回到前台时统一回调。
        _startObserving();

        _pendingRefresh[songId] = onReturnRefresh;

        return LyricoEditResult.launched;

      case 'not_installed':
        return LyricoEditResult.notInstalled;

      default:
        lastError = response?['message'] as String? ?? '未知错误';
        return LyricoEditResult.error;
    }
  }

  // ============================================================
  // 生命周期监听
  //
  // Lyrico 点击「保存」后会写入文件并退出编辑页，
  // 播放器回到前台（resumed）时刷新歌曲数据。
  //
  // 不使用 ActivityResult：
  // Lyrico 的 RESULT_OK 只代表「保存成功」，
  // 标签数据的刷新统一放在 resumed 时机，
  // 取消 / 保存两种返回都能正确覆盖。
  // ============================================================

  void _startObserving() {
    if (_observing) {
      return;
    }

    _observing = true;

    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }

    if (_pendingRefresh.isEmpty) {
      return;
    }

    // 先取出并清空，避免回调内部再次注册造成重复刷新。
    final callbacks = _pendingRefresh.values.toList(growable: false);

    _pendingRefresh.clear();

    for (final callback in callbacks) {
      callback();
    }
  }
}

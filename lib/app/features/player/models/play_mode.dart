import 'package:flutter/material.dart';

/// 播放模式。
///
/// shuffle     随机播放
/// sequence    顺序播放
/// singleLoop  单曲循环
/// loop        列表循环
enum PlayMode {
  shuffle(Icons.shuffle, '随机播放'),
  sequence(Icons.format_list_bulleted, '顺序播放'),
  singleLoop(Icons.repeat_one, '单曲循环'),
  loop(Icons.repeat, '列表循环');

  final IconData icon;
  final String label;

  const PlayMode(this.icon, this.label);
}

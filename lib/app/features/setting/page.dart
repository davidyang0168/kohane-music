import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kohane/app/features/setting/scan_file.dart';

class SettingPage extends ConsumerWidget {
  const SettingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Container(
          child: ElevatedButton(
            onPressed: () => ScanFile.handle(context, ref),
            child: const Text('扫描本地文件'),
          ),
        ),
      ),
    );
  }
}

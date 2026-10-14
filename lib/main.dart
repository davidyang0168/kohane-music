import 'package:flutter/material.dart';
import 'app/core/audio/audio_service_initializer.dart';
import 'app/core/init.dart';

Future<void> main() async {
  //系统播放栏
  WidgetsFlutterBinding.ensureInitialized();
  await AudioServiceInitializer.init(); 

  print('hello');

  runApp(MyApp());
}

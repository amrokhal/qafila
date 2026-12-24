import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'data/save_repository.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(QafilaApp(controller: GameController(SaveRepository())));
}

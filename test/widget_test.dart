import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qafila/data/save_repository.dart';
import 'package:qafila/domain/engine.dart';
import 'package:qafila/ui/app.dart';

void main() {
  testWidgets('السوق يظهر عربياً RTL من أول شاشة', (tester) async {
    final dir = Directory.systemTemp.createTempSync('qafila_widget');
    addTearDown(() => dir.deleteSync(recursive: true));
    final controller = GameController(SaveRepository(dir));
    controller.state = newGame(42);
    await tester.pumpWidget(QafilaApp(controller: controller));
    await tester.pump();

    expect(find.text('قافلة النيل'), findsOneWidget);
    expect(find.textContaining('الأبيض'), findsWidgets);
    expect(find.text('صمغ عربي'), findsOneWidget);
    final dir2 = Directionality.of(tester.element(find.text('صمغ عربي')));
    expect(dir2, TextDirection.rtl);
  });
  testWidgets('لا فيض HUD عند عرض هاتف 390 وشاشة مرجع العالم تفتح', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('qafila_widget390');
    addTearDown(() => dir.deleteSync(recursive: true));
    final controller = GameController(SaveRepository(dir));
    controller.state = newGame(42);
    await tester.pumpWidget(QafilaApp(controller: controller));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'فيض بصري عند عرض 390');
    expect(find.textContaining('مستوحى'), findsWidgets);
    await tester.tap(find.byIcon(Icons.auto_stories));
    await tester.pumpAndSettle();
    expect(find.text('مرجع العالم'), findsOneWidget);
    expect(find.textContaining('أم دورور'), findsWidgets);
  });
}

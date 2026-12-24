// اختبارات انحدار لاستغلالات تدقيق 2026-12-24 (AUDIT.md).
// كل اختبار يعيد تشغيل الاستغلال نفسه كما في التقارير الفرعية.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qafila/data/save_repository.dart';
import 'package:qafila/domain/content.dart';
import 'package:qafila/domain/engine.dart';

void main() {
  group('C1 حلقة أم دورور نفس اليوم مسدودة', () {
    test('شراء/بيع فوري يوم السوق الريفي لا يربح لأي سلعة', () {
      for (final seed in [1, 7, 42, 99]) {
        for (final g in goods) {
          final s = newGame(seed);
          // يوم 2: أم دورور قرب الأبيض (مدينة البداية)
          restDay(s);
          restDay(s);
          expect(s.marketDayHere, isTrue);
          final start = s.money;
          var peak = start;
          for (var i = 0; i < 15; i++) {
            final qty = 5;
            if (buy(s, g.id, qty) != null) break;
            if (sell(s, g.id, qty) != null) break;
            if (s.money > peak) peak = s.money;
          }
          expect(
            peak,
            lessThanOrEqualTo(start + 5),
            reason: '${g.id} seed=$seed peak=$peak start=$start',
          );
          expect(s.day, 2);
        }
      }
    });

    test('العلاوة للبضاعة المحمولة فقط لا المشتراة محلياً', () {
      final s = newGame(42);
      restDay(s);
      restDay(s); // يوم أم دورور قرب الأبيض
      expect(marketPremiumLeft(s, 'gum'), 0);
      buy(s, 'gum', 10);
      expect(
        marketPremiumLeft(s, 'gum'),
        0,
        reason: 'شراء محلي قبل/يوم السوق لا يستحق العلاوة',
      );
      s.cargo['gum']!.carriedQty = 10; // كما لو وصلت من مدينة أخرى
      expect(marketPremiumLeft(s, 'gum'), 10);
    });
  });

  group('السيولة التكاملية والأسعار الكسرية', () {
    test('تجزئة الشراء لا أرخص من الجملة', () {
      int cost(bool split, String good, int total, int batch) {
        final s = newGame(42);
        restDay(s);
        s.money = 100000;
        s.water = 0;
        s.food = 0;
        final before = s.money;
        if (split) {
          for (var i = 0; i < total ~/ batch; i++) {
            buy(s, good, batch);
          }
        } else {
          buy(s, good, total);
        }
        return before - s.money;
      }

      // قبل الإصلاح: صمغ 880 جملة مقابل 720 مجزأ، كركديه 1110 مقابل 840
      expect(
        cost(true, 'gum', 20, 1),
        greaterThanOrEqualTo(cost(false, 'gum', 20, 20)),
      );
      expect(
        cost(true, 'hibiscus', 30, 3),
        greaterThanOrEqualTo(cost(false, 'hibiscus', 30, 30)),
      );
    });

    test('الأسعار لا تنجرف منهجياً تحت الهدف', () {
      var ratioSum = 0.0;
      for (var seed = 1; seed <= 20; seed++) {
        final s = newGame(seed);
        for (var d = 0; d < 60; d++) {
          restDay(s);
        }
        final target = targetPrice('gadarif', goodById('sorghum'), s.day);
        ratioSum += s.priceMilli('gadarif', 'sorghum') / target;
      }
      // قبل الإصلاح كان المتوسط ~0.50-0.61
      expect(ratioSum / 20, inInclusiveRange(0.85, 1.15));
    });

    test('الرحلة الأولى التعليمية رابحة وسيطاً بالجملة', () {
      final profits = <int>[];
      for (var seed = 1; seed <= 200; seed++) {
        final s = newGame(seed);
        final start = s.money;
        buy(s, 'gum', 10);
        buy(s, 'hibiscus', 5);
        if (s.water < 14) {
          buySupplies(s, (14 - s.water).clamp(0, s.freeSlots), 0);
        }
        if (s.food < 7) buySupplies(s, 0, (7 - s.food).clamp(0, s.freeSlots));
        startTravel(s, 'obeid_khartoum', false);
        var guard = 0;
        while (s.phase != Phase.city &&
            s.phase != Phase.finished &&
            guard++ < 40) {
          if (s.phase == Phase.event) {
            if (resolveEvent(s, false) != null) resolveEvent(s, true);
          } else {
            travelStep(s);
          }
        }
        for (final g in s.cargo.keys.toList()) {
          sell(s, g, s.cargo[g]!.qty);
        }
        profits.add(s.money - start);
      }
      profits.sort();
      // قبل الإصلاح: وسيط −56 وخسارة 77%
      expect(profits[100], greaterThan(0));
      expect(profits.where((p) => p < 0).length, lessThan(60));
    });
  });

  group('الثقة والدين', () {
    test('زراعة الثقة بدورات وحدة لا ترفعها', () {
      final s = newGame(42);
      restDay(s);
      final t0 = s.trust[s.nodeId]!;
      for (var i = 0; i < 45; i++) {
        if (buy(s, 'gum', 1) != null) break;
        if (sell(s, 'gum', 1) != null) break;
      }
      expect(s.trust[s.nodeId], t0); // قبل الإصلاح: 10 ← 100 بكلفة 65
    });

    test('ثقة الصفقات بسقف يومي', () {
      final s = newGame(42);
      s.money = 100000;
      final t0 = s.trust[s.nodeId]!;
      for (var i = 0; i < 10; i++) {
        buy(s, 'coffee', 5);
        sell(s, 'coffee', 5);
      }
      expect(s.trust[s.nodeId]! - t0, lessThanOrEqualTo(3));
    });

    test('سداد متأخر: لا مكافأة ورسالة صادقة، والسداد عند الدائن فقط', () {
      final s = newGame(5);
      s.trust['el_obeid'] = 30;
      expect(buy(s, 'gum', 5, credit: true), isNull);
      final debt = s.debts.first;
      s.nodeId = 'kosti';
      expect(
        repayDebt(s, debt.id),
        isNotNull,
        reason: 'لا سداد بعيداً عن الدائن',
      );
      s.nodeId = 'el_obeid';
      s.day = debt.dueDay + 3;
      debt.overdue = true;
      final t0 = s.trust['el_obeid']!;
      expect(repayDebt(s, debt.id), isNull);
      expect(s.trust['el_obeid'], t0);
      expect(s.lastMessage, contains('بعد موعده'));
      expect(s.lastMessage, isNot(contains('في موعده. ثقتك ارتفعت')));
    });

    test('دين متأخر يغلق الآجل ويآكل الثقة يومياً', () {
      final s = newGame(5);
      s.trust['el_obeid'] = 40;
      expect(buy(s, 'gum', 5, credit: true), isNull);
      s.day = s.debts.first.dueDay;
      restDay(s); // يتجاوز الاستحقاق
      expect(s.debts.first.overdue, isTrue);
      expect(s.creditLimitAt('el_obeid'), 0);
      expect(buy(s, 'gum', 1, credit: true), isNotNull);
      final t0 = s.trust['el_obeid']!;
      restDay(s);
      expect(s.trust['el_obeid'], lessThan(t0));
    });

    test('حد الائتمان يتناسب مع الثقة ويخصم الديون القائمة', () {
      final s = newGame(5);
      s.trust['el_obeid'] = 20;
      expect(s.creditLimitAt('el_obeid'), 200);
      // دين صغير متكرر لا يزرع الثقة: مكافأة السداد حسب المبلغ
      expect(buy(s, 'sorghum', 1, credit: true), isNull);
      final t0 = s.trust['el_obeid']!;
      expect(repayDebt(s, s.debts.first.id), isNull);
      expect(s.trust['el_obeid']! - t0, lessThanOrEqualTo(1));
    });

    test('إفلاس لا ينهي الجولة إن كان الآجل ينقذها', () {
      final s = newGame(5);
      s.trust['el_obeid'] = 50;
      s.money = 15;
      s.cargo.clear();
      restDay(s);
      expect(s.phase, isNot(Phase.finished));
      final s2 = newGame(5);
      s2.money = 15;
      s2.cargo.clear();
      restDay(s2);
      expect(s2.phase, Phase.finished);
    });
  });

  group('الجمال والماء', () {
    test('آخر جمل يموت وتنتهي الجولة، لا صحة سالبة خالدة', () {
      final s = newGame(3);
      s.camels = 1;
      s.camelHealth = 10;
      s.water = 0;
      s.food = 0;
      startTravel(s, 'obeid_khartoum', true);
      var guard = 0;
      while ((s.phase == Phase.traveling || s.phase == Phase.event) &&
          guard++ < 30) {
        if (s.phase == Phase.event) {
          if (resolveEvent(s, false) != null) resolveEvent(s, true);
        } else {
          travelStep(s);
        }
      }
      expect(s.phase, Phase.finished);
      expect(s.camelHealth, 0);
    });

    test('شفاء بالراحة والعلاج وشراء جمل', () {
      final s = newGame(3);
      s.camelHealth = 50;
      restDay(s);
      expect(s.camelHealth, greaterThan(50));
      final moneyBefore = s.money;
      expect(treatCamels(s), isNull);
      expect(s.camelHealth, greaterThan(80));
      expect(s.money, moneyBefore - treatCost);
      s.money = 5000;
      final capBefore = s.capacity;
      expect(buyCamel(s), isNull);
      expect(s.capacity, capBefore + camelCapacity);
    });

    test('ماء الصيف لأطول طريق ضمن السعة مع بضاعة', () {
      final r = routeById('khartoum_port');
      for (final fast in [true, false]) {
        final v = variantOf(r, fast, summer: true);
        final supplies = v.waterTotal + v.days; // ماء + طعام
        expect(supplies, lessThan(36), reason: 'fast=$fast supplies=$supplies');
        expect(
          36 - supplies,
          greaterThanOrEqualTo(8),
          reason: 'خانات بضاعة صيفاً fast=$fast',
        );
      }
      // الآمن أقل ماءً إجمالاً من السريع في كل طريق
      for (final route in routes) {
        if (route.waterPerDay == 0) continue;
        expect(
          variantOf(route, false).waterTotal,
          lessThan(variantOf(route, true).waterTotal),
          reason: route.id,
        );
        expect(
          variantOf(route, false, summer: true).waterTotal,
          lessThan(variantOf(route, true, summer: true).waterTotal),
          reason: '${route.id} summer',
        );
      }
    });

    test('جسر التوأم: يوم واحد بلا ماء ورسم رمزي', () {
      final bridge = routeById('omdurman_khartoum');
      expect(bridge.waterPerDay, 0);
      expect(bridge.fee, lessThan(routeById('khartoum_port').fee));
      expect(variantOf(bridge, true).days, 1);
      expect(variantOf(bridge, false).days, 1);
      expect(variantOf(bridge, false).waterTotal, 0);
    });
  });

  group('الميناء وصافي القيمة والأحداث', () {
    test('واردات الميناء محدودة الكمية', () {
      final s = newGame(42);
      s.nodeId = 'port_sudan';
      s.money = 100000;
      s.water = 0;
      s.food = 0;
      var bought = 0;
      for (var i = 0; i < 10; i++) {
        if (buy(s, 'sugar', 3) == null) {
          bought += 3;
          s.cargo.clear();
        }
      }
      expect(bought, lessThanOrEqualTo(importCaps['sugar']!));
      expect(buy(s, 'sugar', 1), isNotNull);
    });

    test('صافي القيمة بقيمة تصفية تساوي البيع الفعلي', () {
      final s = newGame(42);
      s.nodeId = 'port_sudan';
      s.money = 500;
      s.water = 0;
      s.food = 0;
      s.cargo['gum'] = Lot(30, 40000, 1000);
      final hold = s.netWorth;
      sell(s, 'gum', 30);
      // قبل الإصلاح: احتفاظ 2900 مقابل بيع 2392
      expect(hold, s.money);
    });

    test('أحداث لا تعطي بلا مقابل ولا تُدفع بلا مال', () {
      // طلب خاص بلا حمولة
      var s = newGame(3);
      startTravel(s, 'obeid_kosti', false);
      s.phase = Phase.event;
      s.pendingEventId = 'special_request';
      s.cargo.clear();
      final money0 = s.money;
      expect(resolveEvent(s, true), isNotNull);
      expect(s.money, money0);
      expect(resolveEvent(s, false), isNull);
      // بئر مزدحمة بلا مال: خيار الدفع مرفوض لا مجاني
      s = newGame(3);
      startTravel(s, 'obeid_khartoum', true);
      s.phase = Phase.event;
      s.pendingEventId = 'crowded_well';
      s.money = 0;
      final water0 = s.water;
      expect(resolveEvent(s, false), isNotNull);
      expect(s.water, water0);
      // بلدة محتاجة بلا مؤن: لا ثقة مجانية
      s = newGame(3);
      startTravel(s, 'obeid_kosti', false);
      s.phase = Phase.event;
      s.pendingEventId = 'village_need';
      s.water = 0;
      s.food = 0;
      final trust0 = s.trust[s.destId]!;
      expect(resolveEvent(s, true), isNull);
      expect(s.trust[s.destId], trust0);
    });

    test('مدخلات عدائية تُرفض برسالة لا باستثناء', () {
      final s = newGame(3);
      expect(dropSupplies(s, -20, -10), isNotNull);
      expect(s.water, 8);
      final money0 = s.money;
      expect(buyNews(s, 'nowhere'), isNotNull);
      expect(s.money, money0);
      expect(buy(s, 'unobtainium', 1), isNotNull);
      expect(startTravel(s, 'no_route', true), isNotNull);
    });
  });

  group('الحفظ: سباق وschema واحتياطي', () {
    test('20 حفظاً متزامناً ينتهي بآخر حالة بلا أخطاء', () async {
      final dir = await Directory.systemTemp.createTemp('qafila_race');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SaveRepository(dir);
      final futures = <Future<void>>[];
      for (var i = 0; i < 20; i++) {
        final s = newGame(i);
        s.money = 1000 + i;
        futures.add(repo.save(s));
      }
      await Future.wait(futures); // قبل الإصلاح: 19 خطأ وضياع الحفظ
      final loaded = await repo.load();
      expect(loaded!.state!.money, 1019);
      expect(loaded.fromBackup, isFalse);
      final tmps = dir.listSync().where((e) => e.path.endsWith('.tmp'));
      expect(tmps, isEmpty);
    });

    test('schema أحدث أو قيم فاسدة تُرفض ويُجرَّب الاحتياطي', () async {
      final dir = await Directory.systemTemp.createTemp('qafila_schema');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SaveRepository(dir);
      final good = newGame(1);
      await repo.save(good);
      final newer = newGame(2);
      newer.money = 777;
      await repo.save(newer); // bak = good, main = newer
      // إفساد دلالي مع CRC صحيح: مدينة وهمية ومال سالب
      final bad = newGame(3).toJson()
        ..['nodeId'] = 'nowhere'
        ..['money'] = -5000;
      await _writeWrapped(dir, 'autosave.json', bad);
      var loaded = await repo.load();
      expect(loaded!.fromBackup, isTrue);
      expect(loaded.state!.money, startMoney);
      // schema مستقبلي
      final future = newGame(4).toJson()..['schemaVersion'] = 999;
      await _writeWrapped(dir, 'autosave.json', future);
      loaded = await repo.load();
      expect(loaded!.fromBackup, isTrue);
    });

    test('حفظ بعد استرجاع الاحتياطي لا ينسخ الفاسد فوق السليم', () async {
      final dir = await Directory.systemTemp.createTemp('qafila_bak');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SaveRepository(dir);
      await repo.save(newGame(1));
      final s2 = newGame(2);
      s2.money = 777;
      await repo.save(s2);
      await File('${dir.path}/autosave.json').writeAsString('CORRUPT');
      final loaded = await repo.load();
      expect(loaded!.fromBackup, isTrue);
      // أول حفظ بعد الاسترجاع: قبل الإصلاح كان يمحو bak السليم بالفاسد
      final s3 = newGame(3);
      s3.money = 555;
      await repo.save(s3);
      final bakText = await File('${dir.path}/autosave.json.bak')
          .readAsString();
      expect(bakText, isNot(contains('CORRUPT')));
      // والاحتياطي ما زال قابلاً للتحميل إن فسد الرئيسي مجدداً
      await File('${dir.path}/autosave.json').writeAsString('CORRUPT2');
      final reloaded = await repo.load();
      expect(reloaded!.state, isNotNull);
    });

    test('فساد النسختين يُبلَّغ lostSave لا تصفير صامت', () async {
      final dir = await Directory.systemTemp.createTemp('qafila_lost');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SaveRepository(dir);
      await repo.save(newGame(1));
      await File('${dir.path}/autosave.json').writeAsString('x');
      await File('${dir.path}/autosave.json.bak').writeAsString('y');
      final loaded = await repo.load();
      expect(loaded!.lostSave, isTrue);
      expect(loaded.state, isNull);
    });

    test('ترحيل حفظ v1: أسعار الجنيه تصبح ملياً', () {
      final j = newGame(9).toJson();
      j['schemaVersion'] = 1;
      j['prices'] = (j['prices'] as Map).map(
        (k, v) => MapEntry(k, (v as int) ~/ 1000),
      );
      j.remove('importStock');
      j.remove('marketSoldToday');
      j.remove('trustGainToday');
      j.remove('routeDaysTotal');
      final s = GameState.fromJson(j.cast<String, dynamic>());
      expect(s.price('el_obeid', 'gum'), greaterThan(0));
      expect(s.importStock['sugar'], importCaps['sugar']);
    });
  });
}

// يكتب حفظاً مغلفاً بـCRC صحيح لمحتوى معطى (محاكاة فساد دلالي).
Future<void> _writeWrapped(
  Directory dir,
  String name,
  Map<String, dynamic> stateJson,
) async {
  final payload = jsonEncode(stateJson);
  var crc = 0xFFFFFFFF;
  for (final b in utf8.encode(payload)) {
    crc ^= b;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  crc = (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  await File('${dir.path}/$name')
      .writeAsString(jsonEncode({'crc': crc, 'payload': payload}));
}

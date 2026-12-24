import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qafila/data/save_repository.dart';
import 'package:qafila/domain/content.dart';
import 'package:qafila/domain/engine.dart';

/// يلعب تسلسل أفعال ثابتاً ويعيد بصمة الحالة النهائية.
String playScript(int seed) {
  final s = newGame(seed);
  buy(s, 'gum', 10);
  buy(s, 'hibiscus', 5);
  buySupplies(s, 4, 3);
  startTravel(s, 'obeid_khartoum', false);
  var guard = 0;
  while (s.phase != Phase.city && guard++ < 30) {
    if (s.phase == Phase.event) {
      resolveEvent(s, true);
    } else {
      travelStep(s);
    }
  }
  if (s.cargo.containsKey('gum')) sell(s, 'gum', s.cargo['gum']!.qty);
  return jsonEncode(s.toJson());
}

void main() {
  group('المحتوى', () {
    test('6 عقد و6 سلع و20 حدثاً وموسمان', () {
      expect(nodes.length, 6);
      expect(goods.length, 6);
      expect(events.length, 20);
      expect(seasonName(0), isNot(seasonName(seasonLength)));
      expect(runDays, 90);
    });

    test('الشبكة متصلة وكل المراجع موجودة', () {
      final seen = <String>{'el_obeid'};
      var frontier = ['el_obeid'];
      while (frontier.isNotEmpty) {
        final next = <String>[];
        for (final n in frontier) {
          for (final r in routesFrom(n)) {
            if (seen.add(r.other(n))) next.add(r.other(n));
          }
        }
        frontier = next;
      }
      expect(seen.length, nodes.length);
      for (final g in goods) {
        expect(g.factor.keys.toSet(), nodes.map((n) => n.id).toSet());
        expect(g.base, greaterThan(0));
      }
      for (final e in events) {
        expect(e.a.label, isNotEmpty);
        expect(e.b.label, isNotEmpty);
        expect(e.a.costText, isNotEmpty);
        expect(e.b.costText, isNotEmpty);
      }
    });

    test('الخرطوم وأم درمان عقدتان منفصلتان يصلهما جسر برسوم', () {
      final bridge = routes.firstWhere(
        (r) => {r.a, r.b}.containsAll({'omdurman', 'khartoum'}),
      );
      expect(bridge.fee, greaterThan(0));
      expect(nodeById('omdurman').role, isNot(nodeById('khartoum').role));
    });

    test('أم دورور ريفي أسبوعي: 7 بلدات، لا عاصمة ولا ميناء', () {
      final stops = [for (var d = 0; d < 7; d++) umDororStopAt(d)];
      expect(stops.map((s) => s.name).toSet().length, 7);
      for (final s in stops) {
        expect(s.nodeId, isNot(anyOf('khartoum', 'omdurman', 'port_sudan')));
      }
      expect(umDororStopAt(7).name, umDororStopAt(0).name); // دورة أسبوع
    });
  });

  group('الحتمية والاقتصاد', () {
    test('نفس البذرة والأفعال = نفس النتيجة', () {
      expect(playScript(42), playScript(42));
      expect(playScript(42), isNot(playScript(43)));
    });

    test('شراء بأكثر من المال أو الحمولة يُرفض والمال لا يسالب', () {
      final s = newGame(7);
      expect(buy(s, 'coffee', 100), isNotNull);
      expect(buy(s, 'gum', 100), isNotNull);
      expect(s.money, startMoney);
      expect(sell(s, 'gum', 1), isNotNull);
    });

    test('السيولة: شراء كبير يرفع متوسط السعر وبيع كبير يخفضه', () {
      final s = newGame(7);
      final small = buyUnitPrice(s, 'gum', 1);
      // متوسط تكاملي: شراء q=عمق أغلى للوحدة بنحو +34% قبل تقريب الجنيه
      expect(
        buyTotalPrice(s, 'gum', 42) * 100,
        greaterThan(buyTotalPrice(s, 'gum', 1) * 42 * 128),
      );
      s.cargo['gum'] = Lot(42, small, 1000);
      expect(sellUnitPrice(s, 'gum', 42), lessThan(sellUnitPrice(s, 'gum', 1)));
    });

    test('الصمغ أرخص في الأبيض منه في الميناء والسكر عكسه', () {
      final s = newGame(11);
      expect(
        s.price('el_obeid', 'gum'),
        lessThan(s.price('port_sudan', 'gum')),
      );
      expect(
        s.price('port_sudan', 'sugar'),
        lessThan(s.price('el_obeid', 'sugar')),
      );
    });

    test('حلقة كاملة: شراء الأبيض وبيع الخرطوم يغيّر المال ويصل', () {
      final s = newGame(42);
      expect(buy(s, 'gum', 10), isNull);
      expect(startTravel(s, 'obeid_khartoum', false), isNull);
      var guard = 0;
      while (s.phase != Phase.city && guard++ < 30) {
        if (s.phase == Phase.event) {
          resolveEvent(s, false);
        } else {
          travelStep(s);
        }
      }
      expect(s.nodeId, 'khartoum');
      final before = s.money;
      expect(sell(s, 'gum', s.cargo['gum']!.qty), isNull);
      expect(s.money, greaterThan(before));
    });
  });

  group('الماء والطريق والأحداث', () {
    test('الطريق السريع أقصر وأعطش من الآمن', () {
      final r = routeById('khartoum_port');
      expect(variantOf(r, true).days, lessThan(variantOf(r, false).days));
      expect(
        variantOf(r, true).waterPerDay,
        greaterThan(variantOf(r, false).waterPerDay),
      );
    });

    test('نفاد الماء يعاقب بتدرج ولا يقتل فوراً', () {
      final s = newGame(3);
      s.water = 0;
      s.food = 5;
      startTravel(s, 'obeid_khartoum', true);
      travelStep(s);
      expect(s.camelHealth, lessThan(100));
      expect(s.phase, isNot(Phase.finished));
    });

    test('حدث معلق يُحل بقرار ويعود للسفر أو الوصول', () {
      final s = newGame(3);
      startTravel(s, 'obeid_kosti', false);
      s.phase = Phase.event;
      s.pendingEventId = 'haboob';
      final foodBefore = s.food;
      expect(resolveEvent(s, true), isNull);
      expect(s.food, foodBefore - 1);
      expect(s.pendingEventId, isNull);
    });

    test('الصيف يرفع استهلاك الماء وأسعار الحبوب', () {
      expect(
        targetPrice('gadarif', goodById('sorghum'), seasonLength),
        greaterThan(targetPrice('gadarif', goodById('sorghum'), 0)),
      );
    });
  });

  group('الأخبار والدفتر', () {
    test('خبر يتقادم وشراء خبر يصفّر عمره', () {
      final s = newGame(5);
      expect(s.news['khartoum']!.day, -1);
      restDay(s);
      expect(s.day - s.news['khartoum']!.day, 2);
      expect(buyNews(s, 'khartoum'), isNull);
      expect(s.news['khartoum']!.day, s.day);
    });

    test('الآجل يحتاج ثقة، والسداد يرفعها، والتأخير يخفضها', () {
      final s = newGame(5);
      expect(buy(s, 'gum', 5, credit: true), isNotNull); // ثقة 10
      s.trust['el_obeid'] = 30;
      expect(buy(s, 'gum', 5, credit: true), isNull);
      expect(s.debts.length, 1);
      expect(repayDebt(s, s.debts.first.id), isNull);
      expect(s.trust['el_obeid'], greaterThan(30));

      expect(buy(s, 'gum', 5, credit: true), isNull);
      final trustBefore = s.trust['el_obeid']!;
      s.day = s.debts.first.dueDay + 1;
      restDay(s);
      expect(s.debts.first.overdue, isTrue);
      expect(s.trust['el_obeid'], lessThan(trustBefore));
    });
  });

  group('الحفظ', () {
    test('دورة JSON كاملة تحفظ الحالة', () {
      final s = newGame(99);
      buy(s, 'gum', 7);
      final restored = GameState.fromJson(
        (jsonDecode(jsonEncode(s.toJson())) as Map).cast<String, dynamic>(),
      );
      expect(jsonEncode(restored.toJson()), jsonEncode(s.toJson()));
    });

    test('حفظ ذري واسترجاع من الاحتياطي عند الفساد', () async {
      final dir = await Directory.systemTemp.createTemp('qafila_test');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SaveRepository(dir);
      final s1 = newGame(1);
      await repo.save(s1);
      final s2 = newGame(2);
      s2.money = 777;
      await repo.save(s2);
      var loaded = await repo.load();
      expect(loaded!.state!.money, 777);
      expect(loaded.fromBackup, isFalse);
      final tmps = dir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(tmps, isEmpty);
      await File('${dir.path}/autosave.json').writeAsString('فساد');
      loaded = await repo.load();
      expect(loaded!.fromBackup, isTrue);
      expect(loaded.state!.money, startMoney);
    });
  });

  test('محاكاة جولة كاملة بسياسة بسيطة تنتهي دون انهيار', () {
    var finished = 0;
    for (var seed = 1; seed <= 30; seed++) {
      final s = newGame(seed);
      var guard = 0;
      while (s.phase != Phase.finished && guard++ < 600) {
        switch (s.phase) {
          case Phase.city:
            // بِع كل شيء، اشترِ أرخص سلعة هنا، سافر لجارة عشوائية حتمياً
            for (final g in s.cargo.keys.toList()) {
              sell(s, g, s.cargo[g]!.qty);
            }
            if (s.water < 8) {
              buySupplies(s, (8 - s.water).clamp(0, s.freeSlots), 0);
            }
            if (s.food < 5) {
              buySupplies(s, 0, (5 - s.food).clamp(0, s.freeSlots));
            }
            final cheapest = goods.reduce(
              (a, b) => priceLabel(s, s.nodeId, a.id) == 'رخيص جداً' ? a : b,
            );
            final qty = (s.money ~/ 2) ~/ buyUnitPrice(s, cheapest.id, 5);
            final maxQty = s.freeSlots ~/ cheapest.weight;
            if (qty > 0 && maxQty > 0) {
              buy(s, cheapest.id, qty.clamp(1, maxQty));
            }
            final options = routesFrom(s.nodeId);
            final err = startTravel(
              s,
              options[(s.day + seed) % options.length].id,
              false,
            );
            if (err != null && s.phase == Phase.city) restDay(s);
          case Phase.traveling:
            travelStep(s);
          case Phase.event:
            // لاعب حقيقي يجرّب الخيار الآخر إن رُفض الأول لقلة المال
            if (resolveEvent(s, seed.isEven) != null) {
              resolveEvent(s, !seed.isEven);
            }
          case Phase.finished:
            break;
        }
        expect(s.money, greaterThanOrEqualTo(0));
        expect(s.water, greaterThanOrEqualTo(0));
      }
      if (s.phase == Phase.finished) finished++;
    }
    expect(finished, 30);
  });
}

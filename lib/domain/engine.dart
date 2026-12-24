/// محرك «قافلة النيل» النقي: Dart خالص، حتمي ببذرة، أعداد صحيحة في المال.
/// نفس البذرة + نفس الأفعال = نفس النتيجة دائماً (TECH §2).
///
/// إصلاحات تدقيق 2026-12-24:
/// - الأسعار الداخلية كسرية (ملي-جنيه ×1000) وسيولة تكاملية هامشية،
///   فتجزئة الصفقة لا تربح شيئاً ولا تنجرف الأسعار تحت هدفها بالتقطيع.
/// - أم دورور ريفي أسبوعي: علاوة طلب على الشراء والبيع معاً وبسقف كمية،
///   فلا حلقة مال في نفس اليوم.
/// - ثقة بسقف يومي وحسب قيمة الصفقة، دين بإنفاذ ورسالة سداد صادقة.
/// - جمال تموت وتُشفى وتُشترى، ماء طريق إجمالي ضمن السعة صيفاً.
/// - حد كمية لواردات الميناء، صافي قيمة بقيمة تصفية واقعية،
///   فحص schema وقيم عند تحميل الحفظ (مع ترحيل v1).
library;

import 'content.dart';

const startMoney = 1000;
// ضُبط بمحاكاة المحرك الفعلي (sim-audit/، 250 بذرة): بوت خبير أفضل-متغير
// يحققه 49%، آمن 68% بذيل خسارة أسمك، سريع 48%، ميكرو 50% بلا ميزة تجزئة.
const goalMoney = 2800;
const runDays = seasonLength * 2; // 90
const camelCapacity = 12;
const maxCamels = 5;
const camelPrice = 650;
const treatCost = 30; // علاج جمال في المدينة: +40 صحة
const marketFeePermille = 50; // رسم سوق 5%
const creditMarkupPermille = 1100; // شراء آجل +10%
const creditTrustNeeded = 20;
const newsPrice = 8;
const schemaVersion = 2;

// سيولة تكاملية: السعر الهامشي يتحرك خطياً مع الكمية التراكمية،
// فمتوسط صفقة q=عمق: شراء +34% وبيع −30%، والتجزئة تساوي الجملة.
const _buySlopePermille = 680; // هامشي عند q=عمق: +68%، المتوسط +34%
const _sellSlopePermille = 600; // هامشي عند q=عمق: −60%، المتوسط −30%

// أم دورور: علاوة طلب على الطرفين لسلع ريفية، بسقف كمية بيع يومي.
const umDororPremiumPermille = 1250; // +25% شراءً وبيعاً

// واردات الميناء المحددة: مخزون يتجدد ببطء (ويسرّعه خبر سفينة).
const importCaps = {'sugar': 15, 'coffee': 10};
const _importDailyRefill = {'sugar': 3, 'coffee': 2};

class Rng {
  Rng(this.state);
  int state;
  int next() {
    var x = state & 0xFFFFFFFF;
    if (x == 0) x = 0x9E3779B9;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    state = x & 0xFFFFFFFF;
    return state;
  }

  int range(int n) => next() % n; // 0..n-1
  int permille() => next() % 1000;
}

class Lot {
  Lot(this.qty, this.avgCostMilli, this.qualityPermille, {this.carriedQty = 0});
  int qty, avgCostMilli, qualityPermille;
  // وحدات وصلت محمولة من مدينة أخرى: وحدها تستحق علاوة أم دورور،
  // فلا ربح من شراء محلي قبل يوم السوق وبيعه فيه بلا سفر.
  int carriedQty;
  int get avgCost => (avgCostMilli + 500) ~/ 1000; // للعرض
  Map<String, dynamic> toJson() => {
    'qty': qty,
    'avgCostMilli': avgCostMilli,
    'quality': qualityPermille,
    'carriedQty': carriedQty,
  };
  static Lot fromJson(Map<String, dynamic> j) => Lot(
    j['qty'] as int,
    (j['avgCostMilli'] as int?) ?? (j['avgCost'] as int) * 1000,
    j['quality'] as int,
    carriedQty: (j['carriedQty'] as int?) ?? 0,
  );
}

class Debt {
  Debt(this.id, this.nodeId, this.amount, this.dueDay, this.overdue);
  int id, amount, dueDay;
  String nodeId;
  bool overdue;
  Map<String, dynamic> toJson() => {
    'id': id,
    'node': nodeId,
    'amount': amount,
    'dueDay': dueDay,
    'overdue': overdue,
  };
  static Debt fromJson(Map<String, dynamic> j) => Debt(
    j['id'] as int,
    j['node'] as String,
    j['amount'] as int,
    j['dueDay'] as int,
    j['overdue'] as bool,
  );
}

class News {
  News(this.day, this.prices);
  int day;
  Map<String, int> prices; // goodId -> سعر عرض (جنيه) وقت الخبر
  Map<String, dynamic> toJson() => {'day': day, 'prices': prices};
  static News fromJson(Map<String, dynamic> j) => News(
    j['day'] as int,
    (j['prices'] as Map).map((k, v) => MapEntry(k as String, v as int)),
  );
}

enum Phase { city, traveling, event, finished }

class GameState {
  GameState({
    required this.seed,
    required this.rngState,
    this.day = 0,
    this.nodeId = 'el_obeid',
    this.money = startMoney,
    this.water = 8,
    this.food = 6,
    this.camels = 3,
    this.camelHealth = 100,
    this.phase = Phase.city,
    this.routeId,
    this.destId,
    this.daysLeft = 0,
    this.fastVariant = false,
    this.pendingEventId,
    this.lastEventDay = -10,
    this.nextDebtId = 1,
    this.routeDaysTotal = 0,
    this.routeWaterTotal = 0,
    this.routeDayIndex = 0,
    Map<String, Lot>? cargo,
    Map<String, int>? prices,
    Map<String, News>? news,
    Map<String, int>? trust,
    List<Debt>? debts,
    List<String>? log,
    Map<String, int>? importStock,
    Map<String, int>? marketSoldToday,
    Map<String, int>? trustGainToday,
    this.lastMessage = '',
    this.totalProfit = 0,
  }) : cargo = cargo ?? {},
       prices = prices ?? {},
       news = news ?? {},
       trust = trust ?? {for (final n in nodes) n.id: 10},
       debts = debts ?? [],
       log = log ?? [],
       importStock = importStock ?? Map.of(importCaps),
       marketSoldToday = marketSoldToday ?? {},
       trustGainToday = trustGainToday ?? {};

  final int seed;
  int rngState, day, money, water, food, camels, camelHealth;
  String nodeId;
  Phase phase;
  String? routeId, destId, pendingEventId;
  int daysLeft, lastEventDay, nextDebtId, totalProfit;
  int routeDaysTotal, routeWaterTotal, routeDayIndex;
  bool fastVariant;
  Map<String, Lot> cargo;
  Map<String, int> prices; // "node:good" -> سعر حقيقي حالي بالملي-جنيه
  Map<String, News> news;
  Map<String, int> trust;
  List<Debt> debts;
  List<String> log;
  Map<String, int> importStock; // كمية واردات متاحة في الميناء
  Map<String, int> marketSoldToday; // بيع بسعر أم دورور اليوم لكل سلعة
  Map<String, int> trustGainToday; // ثقة مكتسبة من صفقات اليوم لكل مدينة
  String lastMessage;

  int get capacity => camels * camelCapacity;
  int get usedSlots =>
      cargo.entries.fold(
        0,
        (s, e) => s + e.value.qty * goodById(e.key).weight,
      ) +
      water +
      food;
  int get freeSlots => capacity - usedSlots;
  bool get summer => isSummer(day);
  bool get marketDayHere => umDororAt(day) == nodeId && phase == Phase.city;
  int priceMilli(String node, String good) => prices['$node:$good'] ?? 0;
  int price(String node, String good) =>
      (priceMilli(node, good) + 500) ~/ 1000; // سعر عرض مقرب
  int get debtTotal => debts.fold(0, (s, d) => s + d.amount);
  bool get hasOverdueDebt => debts.any((d) => d.overdue);

  /// قيمة تصفية الحمولة: ما تجنيه فعلاً لو بعت الآن (سيولة + جودة + رسم)،
  /// بلا علاوة أم دورور، وبأسعار الوجهة إن كنت في الطريق.
  int get cargoValueHere {
    final node = (phase == Phase.traveling || phase == Phase.event)
        ? (destId ?? nodeId)
        : nodeId;
    var total = 0;
    for (final e in cargo.entries) {
      total += _sellGrossAt(
        node,
        e.key,
        e.value.qty,
        baseMilli: priceMilli(node, e.key),
        qualityPermille: e.value.qualityPermille,
        marketPremiumQty: 0,
      );
    }
    return total - total * marketFeePermille ~/ 1000;
  }

  int get netWorth => money + cargoValueHere - debtTotal;
  bool get goalReached => netWorth >= goalMoney;

  /// حد الائتمان في مدينة: يتناسب مع الثقة، وينغلق تماماً مع دين متأخر.
  int creditLimitAt(String node) =>
      hasOverdueDebt ? 0 : (trust[node] ?? 0) * 10;

  GameState clone() => GameState(
    seed: seed,
    rngState: rngState,
    day: day,
    nodeId: nodeId,
    money: money,
    water: water,
    food: food,
    camels: camels,
    camelHealth: camelHealth,
    phase: phase,
    routeId: routeId,
    destId: destId,
    daysLeft: daysLeft,
    fastVariant: fastVariant,
    pendingEventId: pendingEventId,
    lastEventDay: lastEventDay,
    nextDebtId: nextDebtId,
    routeDaysTotal: routeDaysTotal,
    routeWaterTotal: routeWaterTotal,
    routeDayIndex: routeDayIndex,
    cargo: cargo.map(
      (k, v) => MapEntry(
        k,
        Lot(v.qty, v.avgCostMilli, v.qualityPermille, carriedQty: v.carriedQty),
      ),
    ),
    prices: Map.of(prices),
    news: news.map((k, v) => MapEntry(k, News(v.day, Map.of(v.prices)))),
    trust: Map.of(trust),
    debts: debts
        .map((d) => Debt(d.id, d.nodeId, d.amount, d.dueDay, d.overdue))
        .toList(),
    log: List.of(log),
    importStock: Map.of(importStock),
    marketSoldToday: Map.of(marketSoldToday),
    trustGainToday: Map.of(trustGainToday),
    lastMessage: lastMessage,
    totalProfit: totalProfit,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'seed': seed,
    'rngState': rngState,
    'day': day,
    'nodeId': nodeId,
    'money': money,
    'water': water,
    'food': food,
    'camels': camels,
    'camelHealth': camelHealth,
    'phase': phase.name,
    'routeId': routeId,
    'destId': destId,
    'daysLeft': daysLeft,
    'fastVariant': fastVariant,
    'pendingEventId': pendingEventId,
    'lastEventDay': lastEventDay,
    'nextDebtId': nextDebtId,
    'routeDaysTotal': routeDaysTotal,
    'routeWaterTotal': routeWaterTotal,
    'routeDayIndex': routeDayIndex,
    'totalProfit': totalProfit,
    'lastMessage': lastMessage,
    'cargo': cargo.map((k, v) => MapEntry(k, v.toJson())),
    'prices': prices,
    'news': news.map((k, v) => MapEntry(k, v.toJson())),
    'trust': trust,
    'debts': debts.map((d) => d.toJson()).toList(),
    'importStock': importStock,
    'marketSoldToday': marketSoldToday,
    'trustGainToday': trustGainToday,
    'log': log.length > 80 ? log.sublist(log.length - 80) : log,
  };

  /// تحميل مع فحص schema وقيم ومراجع. أي خلل = FormatException
  /// فيجرّب مستودع الحفظ النسخة الاحتياطية بدل الانهيار لاحقاً.
  /// schema 1 (أسعار بالجنيه الصحيح) يُرحَّل؛ أحدث من المعروف يُرفض.
  static GameState fromJson(Map<String, dynamic> j) {
    final v = j['schemaVersion'];
    if (v is! int || v < 1 || v > schemaVersion) {
      throw FormatException('schemaVersion غير مدعوم: $v');
    }
    final s = GameState(
      seed: j['seed'] as int,
      rngState: j['rngState'] as int,
      day: j['day'] as int,
      nodeId: j['nodeId'] as String,
      money: j['money'] as int,
      water: j['water'] as int,
      food: j['food'] as int,
      camels: j['camels'] as int,
      camelHealth: j['camelHealth'] as int,
      phase: Phase.values.byName(j['phase'] as String),
      routeId: j['routeId'] as String?,
      destId: j['destId'] as String?,
      daysLeft: j['daysLeft'] as int,
      fastVariant: j['fastVariant'] as bool,
      pendingEventId: j['pendingEventId'] as String?,
      lastEventDay: j['lastEventDay'] as int,
      nextDebtId: j['nextDebtId'] as int,
      routeDaysTotal: (j['routeDaysTotal'] as int?) ?? 0,
      routeWaterTotal: (j['routeWaterTotal'] as int?) ?? 0,
      routeDayIndex: (j['routeDayIndex'] as int?) ?? 0,
      totalProfit: j['totalProfit'] as int,
      lastMessage: j['lastMessage'] as String? ?? '',
      cargo: (j['cargo'] as Map).map(
        (k, val) => MapEntry(
          k as String,
          Lot.fromJson((val as Map).cast<String, dynamic>()),
        ),
      ),
      prices: (j['prices'] as Map).map(
        (k, val) => MapEntry(k as String, (val as int) * (v == 1 ? 1000 : 1)),
      ),
      news: (j['news'] as Map).map(
        (k, val) => MapEntry(
          k as String,
          News.fromJson((val as Map).cast<String, dynamic>()),
        ),
      ),
      trust: (j['trust'] as Map).map(
        (k, val) => MapEntry(k as String, val as int),
      ),
      debts: (j['debts'] as List)
          .map((d) => Debt.fromJson((d as Map).cast<String, dynamic>()))
          .toList(),
      importStock: (j['importStock'] as Map?)?.map(
        (k, val) => MapEntry(k as String, val as int),
      ),
      marketSoldToday: (j['marketSoldToday'] as Map?)?.map(
        (k, val) => MapEntry(k as String, val as int),
      ),
      trustGainToday: (j['trustGainToday'] as Map?)?.map(
        (k, val) => MapEntry(k as String, val as int),
      ),
      log: (j['log'] as List).cast<String>(),
    );
    _validate(s);
    return s;
  }

  static void _validate(GameState s) {
    void bad(String what) => throw FormatException('حفظ غير صالح: $what');
    if (!nodes.any((n) => n.id == s.nodeId)) bad('مدينة مجهولة ${s.nodeId}');
    if (s.day < 0 || s.day > runDays) bad('يوم ${s.day}');
    if (s.money < 0 || s.money > 10000000) bad('مال ${s.money}');
    if (s.water < 0 || s.water > 999 || s.food < 0 || s.food > 999) {
      bad('مؤن');
    }
    if (s.camels < 1 || s.camels > maxCamels) bad('جمال ${s.camels}');
    if (s.camelHealth < 0 || s.camelHealth > 100) {
      bad('صحة جمال ${s.camelHealth}');
    }
    if (s.daysLeft < 0 || s.daysLeft > 30) bad('أيام متبقية');
    if (s.phase == Phase.traveling || s.phase == Phase.event) {
      if (s.routeId == null || !routes.any((r) => r.id == s.routeId)) {
        bad('طريق مفقود أثناء السفر');
      }
      if (s.destId == null || !nodes.any((n) => n.id == s.destId)) {
        bad('وجهة مفقودة أثناء السفر');
      }
    }
    if (s.phase == Phase.event &&
        (s.pendingEventId == null ||
            !events.any((e) => e.id == s.pendingEventId))) {
      bad('حدث معلق مجهول');
    }
    for (final n in nodes) {
      final t = s.trust[n.id];
      if (t == null || t < 0 || t > 100) bad('ثقة ${n.id}');
      for (final g in goods) {
        final p = s.prices['${n.id}:${g.id}'];
        if (p == null || p <= 0 || p > 100000000) bad('سعر ${n.id}:${g.id}');
      }
    }
    for (final e in s.cargo.entries) {
      if (!goods.any((g) => g.id == e.key)) bad('سلعة مجهولة ${e.key}');
      if (e.value.qty <= 0 || e.value.qty > 10000) bad('كمية حمولة');
      if (e.value.avgCostMilli < 0) bad('كلفة حمولة');
      if (e.value.qualityPermille < 100 || e.value.qualityPermille > 2000) {
        bad('جودة حمولة');
      }
    }
    for (final d in s.debts) {
      if (!nodes.any((n) => n.id == d.nodeId)) bad('دين لمدينة مجهولة');
      if (d.amount <= 0 || d.amount > 10000000) bad('مبلغ دين');
      if (d.dueDay < 0 || d.dueDay > runDays + 30) bad('استحقاق دين');
    }
    for (final e in s.news.entries) {
      if (!nodes.any((n) => n.id == e.key)) bad('خبر مدينة مجهولة');
      for (final g in e.value.prices.keys) {
        if (!goods.any((x) => x.id == g)) bad('خبر سلعة مجهولة');
      }
    }
    for (final e in s.importStock.entries) {
      if (!importCaps.containsKey(e.key) || e.value < 0) bad('مخزون واردات');
    }
  }
}

/// سعر هدف بالملي-جنيه، بلا تقريب مزدوج يضغط الأسعار الصغيرة.
int targetPrice(String node, GoodDef g, int day) {
  final season = isSummer(day) ? g.summerPermille : g.winterPermille;
  return g.base * g.factor[node]! * season ~/ 1000;
}

GameState newGame(int seed) {
  final rng = Rng(seed);
  final s = GameState(seed: seed, rngState: seed);
  for (final n in nodes) {
    for (final g in goods) {
      final t = targetPrice(n.id, g, 0);
      s.prices['${n.id}:${g.id}'] = t * (920 + rng.range(161)) ~/ 1000;
    }
  }
  s.rngState = rng.state;
  _refreshNews(s, 'el_obeid', 0);
  _refreshNews(s, 'kosti', -1);
  _refreshNews(s, 'khartoum', -1);
  s.log.add(
    'بدأت في سوق الأبيض: صمغ وكركديه رخيصان، وخبر يقول إن الخرطوم أغلى.',
  );
  s.lastMessage = 'اشترِ رخيصاً هنا، بِع غالياً هناك، ولا تمت عطشاً في الطريق.';
  return s;
}

void _refreshNews(GameState s, String node, int day) {
  s.news[node] = News(day, {for (final g in goods) g.id: s.price(node, g.id)});
}

void _say(GameState s, String msg) {
  s.lastMessage = msg;
  s.log.add('يوم ${s.day}: $msg');
  if (s.log.length > 80) s.log.removeRange(0, s.log.length - 80);
}

/// هل تسري علاوة أم دورور على هذه السلعة هنا اليوم؟
bool _marketPremium(GameState s, String good) =>
    s.marketDayHere && umDororGoods.contains(good);

/// كمية البيع المؤهلة لعلاوة أم دورور: محمولة من مدينة أخرى فقط،
/// وبسقف يومي. الشراء المحلي قبل السوق لا يستحق العلاوة.
int marketPremiumLeft(GameState s, String good) {
  if (!_marketPremium(s, good)) return 0;
  final cap = nodeById(s.nodeId).liquidity ~/ 2;
  final left = cap - (s.marketSoldToday[good] ?? 0);
  final carried = s.cargo[good]?.carriedQty ?? 0;
  final eligible = left < carried ? left : carried;
  return eligible < 0 ? 0 : eligible;
}

/// إجمالي شراء تكاملي (جنيه، مقرب لأعلى): تكامل السعر الهامشي الخطي.
/// شراء q على دفعات = شراؤها جملة، لأن سعر السوق يتحرك لنهاية التكامل.
int buyTotalPrice(GameState s, String good, int qty) {
  if (qty <= 0) return 0;
  final depth = nodeById(s.nodeId).liquidity;
  var p = s.priceMilli(s.nodeId, good);
  if (_marketPremium(s, good)) p = p * umDororPremiumPermille ~/ 1000;
  // total = qty*p/1000 * (1 + slope*qty/(2000*depth))  [p بالملي]
  final num = qty * p * (2000 * depth + _buySlopePermille * qty);
  final den = 1000 * 2000 * depth;
  return (num + den - 1) ~/ den;
}

/// متوسط سعر وحدة الشراء للعرض.
int buyUnitPrice(GameState s, String good, int qty) => qty <= 0
    ? s.price(s.nodeId, good)
    : (buyTotalPrice(s, good, qty) * 2 + qty) ~/ (2 * qty);

int _sellGrossAt(
  String node,
  String good,
  int qty, {
  required int baseMilli,
  required int qualityPermille,
  required int marketPremiumQty,
}) {
  if (qty <= 0) return 0;
  final depth = nodeById(node).liquidity;
  final p = baseMilli;
  int integral(int q, int baseMilli) {
    if (q <= 0) return 0;
    final num = q * baseMilli * (2000 * depth - _sellSlopePermille * q);
    final den = 1000 * 2000 * depth;
    return num ~/ den; // تقريب لأسفل: التجزئة لا تربح من التقريب
  }

  var gross = integral(qty, p);
  if (marketPremiumQty > 0) {
    final premQty = marketPremiumQty > qty ? qty : marketPremiumQty;
    // علاوة على الجزء المؤهل فقط: فرق تكامل السعر المضاعف عن الأساسي
    // لأول premQty وحدة (أعلى سعر هامشي في الصفقة).
    final premBase = p * umDororPremiumPermille ~/ 1000;
    gross += integral(premQty, premBase) - integral(premQty, p);
  }
  return gross * qualityPermille ~/ 1000;
}

/// إجمالي بيع قبل رسم السوق (جنيه، مقرب لأسفل).
int sellTotalPrice(GameState s, String good, int qty) {
  if (qty <= 0) return 0;
  return _sellGrossAt(
    s.nodeId,
    good,
    qty,
    baseMilli: s.priceMilli(s.nodeId, good),
    qualityPermille: s.cargo[good]?.qualityPermille ?? 1000,
    marketPremiumQty: marketPremiumLeft(s, good),
  );
}

/// متوسط سعر وحدة البيع للعرض (قبل الرسم).
int sellUnitPrice(GameState s, String good, int qty) =>
    qty <= 0 ? s.price(s.nodeId, good) : sellTotalPrice(s, good, qty) ~/ qty;

/// ثقة من صفقة: حسب قيمتها وبسقف يومي لكل مدينة، فلا زراعة بالنقرات.
void _gainTradeTrust(GameState s, int value) {
  var gain = value ~/ 250;
  if (gain > 2) gain = 2;
  if (gain <= 0) return;
  final used = s.trustGainToday[s.nodeId] ?? 0;
  if (used >= 3) return;
  if (used + gain > 3) gain = 3 - used;
  s.trustGainToday[s.nodeId] = used + gain;
  s.trust[s.nodeId] = ((s.trust[s.nodeId] ?? 0) + gain).clamp(0, 100);
}

String? buy(GameState s, String good, int qty, {bool credit = false}) {
  if (s.phase != Phase.city) return 'لا سوق أثناء السفر';
  if (qty <= 0) return 'كمية غير صالحة';
  if (!goods.any((g) => g.id == good)) return 'سلعة غير معروفة';
  final g = goodById(good);
  if (qty * g.weight > s.freeSlots) {
    return 'الحمولة لا تتسع: حرّر خانات أو قلّل الماء/الطعام';
  }
  // حد واردات الميناء: سكر/بن بكمية محددة تتجدد ببطء.
  if (s.nodeId == 'port_sudan' && importCaps.containsKey(good)) {
    final stock = s.importStock[good] ?? 0;
    if (qty > stock) {
      return 'واردات الميناء من ${g.name} محدودة: المتاح الآن $stock وحدة فقط، ويتجدد مع السفن.';
    }
  }
  var total = buyTotalPrice(s, good, qty);
  if (credit) {
    if (s.hasOverdueDebt) {
      return 'لديك دين متأخر، والآجل مغلق في كل الأسواق حتى تسدّده.';
    }
    if ((s.trust[s.nodeId] ?? 0) < creditTrustNeeded) {
      return 'ثقة تجار ${nodeById(s.nodeId).name} لا تكفي للآجل بعد (تحتاج $creditTrustNeeded)';
    }
    total = (total * creditMarkupPermille + 999) ~/ 1000;
    final limit = s.creditLimitAt(s.nodeId);
    if (s.debtTotal + total > limit) {
      return 'تجاوزت حد ائتمانك هنا ($limit جنيهاً، وديونك الحالية ${s.debtTotal})';
    }
  } else if (total > s.money) {
    return 'مالك لا يكفي ($total جنيهاً)';
  }
  final rng = Rng(s.rngState);
  final quality = 920 + rng.range(161);
  s.rngState = rng.state;
  final unitMilli = total * 1000 ~/ qty;
  final lot = s.cargo[good];
  if (lot == null) {
    s.cargo[good] = Lot(qty, unitMilli, quality);
  } else {
    lot.avgCostMilli =
        (lot.avgCostMilli * lot.qty + unitMilli * qty) ~/ (lot.qty + qty);
    lot.qualityPermille =
        (lot.qualityPermille * lot.qty + quality * qty) ~/ (lot.qty + qty);
    lot.qty += qty;
  }
  if (s.nodeId == 'port_sudan' && importCaps.containsKey(good)) {
    s.importStock[good] = (s.importStock[good] ?? 0) - qty;
  }
  if (credit) {
    s.debts.add(Debt(s.nextDebtId++, s.nodeId, total, s.day + 14, false));
    _say(
      s,
      'اشتريت $qty ${g.name} بالآجل بـ$total جنيهاً، السداد قبل يوم ${s.day + 14}.',
    );
  } else {
    s.money -= total;
    _say(s, 'اشتريت $qty ${g.name} بـ$total جنيهاً.');
  }
  // سعر السوق يتحرك لنهاية التكامل الهامشي، فيتعافى بالانجراف اليومي.
  final depth = nodeById(s.nodeId).liquidity;
  final key = '${s.nodeId}:$good';
  s.prices[key] =
      s.prices[key]! *
      (1000 * depth + _buySlopePermille * qty) ~/
      (1000 * depth);
  _gainTradeTrust(s, total);
  _refreshNews(s, s.nodeId, s.day);
  return null;
}

String? sell(GameState s, String good, int qty) {
  if (s.phase != Phase.city) return 'لا سوق أثناء السفر';
  final lot = s.cargo[good];
  if (lot == null || qty <= 0 || qty > lot.qty) return 'لا تملك هذه الكمية';
  final premiumQty = marketPremiumLeft(s, good);
  final gross = sellTotalPrice(s, good, qty);
  final fee = gross * marketFeePermille ~/ 1000;
  final profit = gross - fee - lot.avgCostMilli * qty ~/ 1000;
  s.money += gross - fee;
  s.totalProfit += profit;
  if (premiumQty > 0) {
    s.marketSoldToday[good] =
        (s.marketSoldToday[good] ?? 0) + (premiumQty > qty ? qty : premiumQty);
  }
  lot.qty -= qty;
  lot.carriedQty -= qty < lot.carriedQty ? qty : lot.carriedQty;
  if (lot.qty == 0) s.cargo.remove(good);
  final depth = nodeById(s.nodeId).liquidity;
  final key = '${s.nodeId}:$good';
  var newPrice =
      s.prices[key]! *
      (1000 * depth - _sellSlopePermille * qty) ~/
      (1000 * depth);
  if (newPrice < 100) newPrice = 100;
  s.prices[key] = newPrice;
  _gainTradeTrust(s, gross);
  _say(
    s,
    'بعت $qty ${goodById(good).name} بـ${gross - fee} جنيهاً بعد رسم السوق${premiumQty > 0 ? ' (علاوة أم دورور الريفي)' : ''}. ${profit >= 0 ? 'ربح' : 'خسارة'} ${profit.abs()} عن سعر الشراء.',
  );
  _refreshNews(s, s.nodeId, s.day);
  _checkBankrupt(s);
  return null;
}

/// أسعار مؤن فعالة هنا اليوم (أم دورور: مؤن أرخص).
({int water, int food}) supplyPrices(GameState s) {
  final n = nodeById(s.nodeId);
  if (!s.marketDayHere) return (water: n.waterPrice, food: n.foodPrice);
  return (water: (n.waterPrice + 1) ~/ 2, food: (n.foodPrice + 1) ~/ 2);
}

String? buySupplies(GameState s, int waterQty, int foodQty) {
  if (s.phase != Phase.city) return 'لا سوق أثناء السفر';
  if (waterQty < 0 || foodQty < 0 || waterQty + foodQty == 0) {
    return 'اختر كمية';
  }
  if (waterQty + foodQty > s.freeSlots) return 'الحمولة لا تتسع للمؤن';
  final p = supplyPrices(s);
  final cost = p.water * waterQty + p.food * foodQty;
  if (cost > s.money) return 'مالك لا يكفي ($cost جنيهاً)';
  s.money -= cost;
  s.water += waterQty;
  s.food += foodQty;
  _say(s, 'جهزت $waterQty ماء و$foodQty طعاماً بـ$cost جنيهاً.');
  return null;
}

String? dropSupplies(GameState s, int waterQty, int foodQty) {
  if (waterQty < 0 || foodQty < 0) return 'كمية غير صالحة';
  if (waterQty > s.water || foodQty > s.food) return 'لا تملك هذه الكمية';
  s.water -= waterQty;
  s.food -= foodQty;
  _say(s, 'خففت الحمولة: −$waterQty ماء −$foodQty طعام.');
  return null;
}

String? buyCamel(GameState s) {
  if (s.phase != Phase.city) return 'شراء الجمال في المدن فقط';
  if (s.camels >= maxCamels) return 'قافلتك بلغت حدها ($maxCamels جمال)';
  if (s.money < camelPrice) return 'الجمل بـ$camelPrice جنيهاً، مالك لا يكفي';
  s.money -= camelPrice;
  s.camels++;
  _say(
    s,
    'اشتريت جملاً بـ$camelPrice جنيهاً. صارت قافلتك ${s.camels} جمال بسعة ${s.capacity} خانة.',
  );
  return null;
}

String? treatCamels(GameState s) {
  if (s.phase != Phase.city) return 'العلاج في المدن فقط';
  if (s.camelHealth >= 100) return 'جمالك بصحة كاملة';
  if (s.money < treatCost) return 'العلاج بـ$treatCost جنيهاً، مالك لا يكفي';
  s.money -= treatCost;
  s.camelHealth = (s.camelHealth + 40).clamp(0, 100);
  _say(s, 'عالجت الجمال وارتاحت: صحتها الآن ${s.camelHealth}/100.');
  return null;
}

String? buyNews(GameState s, String node) {
  if (s.phase != Phase.city) return 'الأخبار تُشترى في الأسواق';
  if (!nodes.any((n) => n.id == node)) return 'مدينة غير معروفة';
  if (node == s.nodeId) return 'أنت هنا، السعر أمامك دقيق';
  if (s.money < newsPrice) return 'تحتاج $newsPrice جنيهات لخبر الدلّال';
  s.money -= newsPrice;
  _refreshNews(s, node, s.day);
  _say(s, 'اشتريت خبر أسعار ${nodeById(node).name} الطازج من دلّال السوق.');
  return null;
}

String? repayDebt(GameState s, int debtId) {
  final i = s.debts.indexWhere((d) => d.id == debtId);
  if (i < 0) return 'دين غير موجود';
  final d = s.debts[i];
  if (s.phase != Phase.city) return 'السداد في السوق، لا أثناء السفر';
  if (s.nodeId != d.nodeId) {
    return 'هذا الدين لتجار ${nodeById(d.nodeId).name}، سدّده عندهم هناك.';
  }
  if (s.money < d.amount) return 'مالك لا يكفي للسداد (${d.amount})';
  final late = d.overdue || s.day > d.dueDay;
  s.money -= d.amount;
  s.debts.removeAt(i);
  if (late) {
    _say(
      s,
      'سدّدت دين ${nodeById(d.nodeId).name} (${d.amount} جنيهاً) بعد موعده. أُغلق الدين، لكن الثقة لا ترتفع بسداد متأخر.',
    );
  } else {
    final bonus = d.amount >= 300
        ? 8
        : d.amount >= 150
        ? 5
        : d.amount >= 50
        ? 3
        : 1;
    s.trust[d.nodeId] = ((s.trust[d.nodeId] ?? 0) + bonus).clamp(0, 100);
    _say(
      s,
      'سدّدت دين ${nodeById(d.nodeId).name} (${d.amount} جنيهاً) في موعده. ثقتك ارتفعت +$bonus.',
    );
  }
  return null;
}

/// مفاضلة الطريق: سريع عطشان أم بطيء آمن. الماء إجمالي للطريق كله،
/// والآمن أقل ماءً إجمالاً من السريع دائماً (لا أعطش منه).
({int days, int waterPerDay, int waterTotal, int eventBonus}) variantOf(
  RouteDef r,
  bool fast, {
  bool summer = false,
}) {
  if (r.waterPerDay == 0) {
    // جسر المدينتين التوأم: يوم عبور واحد، بلا ماء، بلا أحداث طريق.
    return (days: 1, waterPerDay: 0, waterTotal: 0, eventBonus: -1000);
  }
  final baseWater = r.days * r.waterPerDay;
  final int days;
  final int waterTotal;
  if (fast) {
    days = r.days - 1 < 1 ? 1 : r.days - 1;
    waterTotal = baseWater + r.days; // جهد أسرع = عطش إجمالي أعلى بوضوح
  } else {
    days = r.days + 1;
    waterTotal = baseWater; // إيقاع هادئ ومحطات: نفس الماء على أيام أكثر
  }
  final total = summer ? (waterTotal * 5 + 3) ~/ 4 : waterTotal; // صيف +25%
  return (
    days: days,
    waterPerDay: (total + days - 1) ~/ days,
    waterTotal: total,
    eventBonus: fast ? 220 : -80,
  );
}

String? startTravel(GameState s, String routeId, bool fast) {
  if (s.phase != Phase.city) return 'أنت في الطريق أصلاً';
  if (!routes.any((r) => r.id == routeId)) return 'طريق غير معروف';
  final r = routeById(routeId);
  if (r.a != s.nodeId && r.b != s.nodeId) return 'هذا الطريق لا يبدأ من هنا';
  if (s.freeSlots < 0) return 'حمولتك فوق سعة الجمال، خففها قبل السفر';
  if (s.money < r.fee) return 'تحتاج رسم عبور ${r.fee} جنيهاً';
  s.money -= r.fee;
  s.routeId = routeId;
  s.destId = r.other(s.nodeId);
  s.fastVariant = fast;
  final v = variantOf(r, fast, summer: s.summer);
  s.daysLeft = v.days;
  s.routeDaysTotal = v.days;
  s.routeWaterTotal = v.waterTotal;
  s.routeDayIndex = 0;
  s.phase = Phase.traveling;
  _say(
    s,
    'انطلقت من ${nodeById(s.nodeId).name} إلى ${nodeById(s.destId!).name} (${r.waterPerDay == 0
        ? 'عبور الجسر'
        : fast
        ? 'الطريق السريع العطشان'
        : 'الطريق الآمن البطيء'}، ${s.daysLeft} أيام، ماء الطريق نحو ${v.waterTotal}).',
  );
  return null;
}

bool _creditCanSave(GameState s) =>
    s.phase == Phase.city &&
    !s.hasOverdueDebt &&
    (s.trust[s.nodeId] ?? 0) >= creditTrustNeeded &&
    s.creditLimitAt(s.nodeId) - s.debtTotal >= 50;

void _checkBankrupt(GameState s) {
  if (s.phase == Phase.city &&
      s.money < 20 &&
      s.cargo.isEmpty &&
      !_creditCanSave(s)) {
    s.phase = Phase.finished;
    _say(
      s,
      'نفد المال والبضاعة ولا آجل ينقذك. انتهت الجولة بصافي ${s.netWorth} جنيهاً.',
    );
  }
}

void _advanceDay(GameState s, Rng rng) {
  s.day++;
  s.marketSoldToday = {};
  s.trustGainToday = {};
  for (final n in nodes) {
    for (final g in goods) {
      final key = '${n.id}:${g.id}';
      final t = targetPrice(n.id, g, s.day);
      var p = s.prices[key]!;
      p += (t - p) * 12 ~/ 100; // تجار يغلقون الفروق
      p = p * (960 + rng.range(81)) ~/ 1000; // ضجيج ±4% حول المتوسط
      s.prices[key] = p.clamp(t ~/ 2, t * 22 ~/ 10).clamp(100, 100000000);
    }
  }
  // تلف الحمولة اليومي الاحتمالي العادل
  for (final e in s.cargo.entries.toList()) {
    final spoil = goodById(e.key).spoilPermille;
    final lost =
        e.value.qty * spoil ~/ 1000 +
        (rng.permille() < (e.value.qty * spoil) % 1000 ? 1 : 0);
    if (lost > 0) {
      e.value.qty -= lost.clamp(0, e.value.qty);
      if (e.value.carriedQty > e.value.qty) {
        e.value.carriedQty = e.value.qty;
      }
      if (e.value.qty == 0) s.cargo.remove(e.key);
    }
  }
  // واردات الميناء تتجدد ببطء
  for (final e in importCaps.entries) {
    final cur = s.importStock[e.key] ?? 0;
    final next = cur + (_importDailyRefill[e.key] ?? 0);
    s.importStock[e.key] = next > e.value ? e.value : next;
  }
  for (final d in s.debts) {
    if (!d.overdue && s.day > d.dueDay) {
      d.overdue = true;
      s.trust[d.nodeId] = ((s.trust[d.nodeId] ?? 0) - 10).clamp(0, 100);
      _say(
        s,
        'فات موعد دين ${nodeById(d.nodeId).name}! ثقتك هناك انخفضت، والآجل مغلق حتى تسدّد.',
      );
    } else if (d.overdue) {
      // إنفاذ مستمر: الثقة تتآكل كل يوم تأخير
      s.trust[d.nodeId] = ((s.trust[d.nodeId] ?? 0) - 1).clamp(0, 100);
    }
  }
  if (s.day == seasonLength) {
    _say(s, 'بدأ موسم الصيف والهبوب: ماء أكثر استهلاكاً، وأسعار الحبوب ترتفع.');
  }
  if (s.day >= runDays) {
    s.phase = Phase.finished;
    _say(
      s,
      s.goalReached
          ? 'انتهت الجولة وقد حققت الهدف. صافي قيمتك ${s.netWorth} جنيهاً.'
          : 'انتهت الجولة. صافي قيمتك ${s.netWorth} جنيهاً من هدف $goalMoney.',
    );
  } else {
    _checkBankrupt(s);
  }
}

String? restDay(GameState s) {
  if (s.phase != Phase.city) return 'أنت في الطريق';
  if (s.money >= 4) {
    s.money -= 4; // مبيت ومؤن يوم
  } else if (s.money > 0) {
    s.money = 0;
  }
  final fed = s.food > 0;
  if (fed) {
    s.food--;
    // راحة وطعام في المدينة تشفي الجمال تدريجياً
    s.camelHealth = (s.camelHealth + 8).clamp(0, 100);
  } else {
    s.camelHealth = (s.camelHealth - 4).clamp(0, 100);
  }
  final rng = Rng(s.rngState);
  _advanceDay(s, rng);
  s.rngState = rng.state;
  if (s.phase != Phase.finished) {
    _refreshNews(s, s.nodeId, s.day);
    final stop = umDororStopAt(s.day);
    _say(
      s,
      'انتظرت يوماً في ${nodeById(s.nodeId).name}. ${stop.nodeId == s.nodeId ? 'اليوم أم دورور في ${stop.name} قربك: طلب ريفي على المحاصيل ومؤن أرخص!' : 'أم دورور اليوم في ${stop.name}.'}${fed ? '' : ' بلا طعام، صحة الجمال تنخفض.'}',
    );
  }
  return null;
}

/// فقدان جمل أو نهاية الجولة عند نفاد الصحة، مع تخفيف الحمولة الزائدة.
void _camelHealthCheck(GameState s) {
  if (s.camelHealth > 0) return;
  if (s.camels > 1) {
    s.camels--;
    s.camelHealth = 60;
    _say(s, 'مات جمل من الإنهاك. بقي ${s.camels} جمال، سعتك نقصت.');
    _shedOverload(s);
  } else {
    s.camelHealth = 0;
    s.phase = Phase.finished;
    _say(
      s,
      'مات آخر جمل في الطريق وتوقفت القافلة. انتهت الجولة بصافي ${s.netWorth} جنيهاً.',
    );
  }
}

void _shedOverload(GameState s) {
  while (s.freeSlots < 0 && s.water > 0) {
    s.water--;
  }
  while (s.freeSlots < 0 && s.food > 0) {
    s.food--;
  }
  // ثم بضاعة: الأرخص قيمة للخانة أولاً
  while (s.freeSlots < 0 && s.cargo.isNotEmpty) {
    final entries = s.cargo.entries.toList()
      ..sort(
        (a, b) => (s.price(s.nodeId, a.key) ~/ goodById(a.key).weight)
            .compareTo(s.price(s.nodeId, b.key) ~/ goodById(b.key).weight),
      );
    final e = entries.first;
    e.value.qty--;
    _say(s, 'تُركت وحدة ${goodById(e.key).name} لعجز الجمال عن الحمل.');
    if (e.value.qty == 0) s.cargo.remove(e.key);
  }
}

/// خطوة يوم سفر واحد. قد تُوقف عند حدث بقرارين.
String? travelStep(GameState s) {
  if (s.phase != Phase.traveling) return 'لست في الطريق';
  final r = routeById(s.routeId!);
  final v = variantOf(r, s.fastVariant, summer: s.summer);
  // ماء اليوم: توزيع إجمالي الطريق على أيامه (محسوب عند الانطلاق)
  final totalDays = s.routeDaysTotal > 0 ? s.routeDaysTotal : v.days;
  final totalWater = s.routeDaysTotal > 0 ? s.routeWaterTotal : v.waterTotal;
  final idx = s.routeDayIndex.clamp(0, totalDays - 1);
  final waterNeed =
      totalWater * (idx + 1) ~/ totalDays - totalWater * idx ~/ totalDays;
  s.routeDayIndex++;
  final rng = Rng(s.rngState);
  var thirsty = false;
  if (s.water >= waterNeed) {
    s.water -= waterNeed;
  } else {
    s.water = 0;
    thirsty = true;
    s.camelHealth -= 18;
    _spoilCargo(s, 50, rng);
    _say(
      s,
      'نفد الماء! الجمال عطشى وتلف جزء من الحمولة. صحتها ${s.camelHealth}.',
    );
  }
  var hungry = false;
  if (r.waterPerDay == 0) {
    // عبور جسر: لا طعام يوم كامل
  } else if (s.food > 0) {
    s.food--;
  } else {
    hungry = true;
    s.camelHealth -= 6;
    _say(s, 'لا طعام للطاقم اليوم، المعنويات تنخفض.');
  }
  if (!thirsty && !hungry && r.waterPerDay > 0) {
    // إيقاع آمن مع مؤن كاملة يريح الجمال؛ السريع يجهدها
    s.camelHealth = (s.camelHealth + (s.fastVariant ? -4 : 3)).clamp(0, 100);
  }
  s.daysLeft--;
  _advanceDay(s, rng);
  if (s.phase == Phase.finished) {
    s.rngState = rng.state;
    return null;
  }
  _camelHealthCheck(s);
  if (s.phase == Phase.finished) {
    s.rngState = rng.state;
    return null;
  }
  // حدث: واحد كحد أقصى كل يومين، حتى في يوم الوصول، لا على الجسر
  final chance = 360 + v.eventBonus + (s.summer ? 80 : 0);
  if (r.waterPerDay > 0 &&
      s.day - s.lastEventDay >= 2 &&
      rng.permille() < chance) {
    final portRoute = r.a == 'port_sudan' || r.b == 'port_sudan';
    final pool = events
        .where(
          (e) =>
              (!e.summerOnly || s.summer) &&
              (!e.dryOnly || r.waterPerDay >= 3) &&
              (!e.ruralOnly || !portRoute),
        )
        .toList();
    final ev = pool[rng.range(pool.length)];
    s.pendingEventId = ev.id;
    s.lastEventDay = s.day;
    s.phase = Phase.event;
    s.rngState = rng.state;
    _say(s, 'حدث في الطريق: ${ev.title}');
    return null;
  }
  s.rngState = rng.state;
  if (s.daysLeft <= 0) _arrive(s);
  return null;
}

/// تلف حدث احتمالي عادل (لا تقريب لأعلى يمحو الحمولات الصغيرة).
void _spoilCargo(GameState s, int permille, Rng rng) {
  for (final e in s.cargo.entries.toList()) {
    final lost =
        e.value.qty * permille ~/ 1000 +
        (rng.permille() < (e.value.qty * permille) % 1000 ? 1 : 0);
    e.value.qty -= lost.clamp(0, e.value.qty);
    if (e.value.carriedQty > e.value.qty) e.value.carriedQty = e.value.qty;
    if (e.value.qty == 0) s.cargo.remove(e.key);
  }
}

void _arrive(GameState s) {
  s.nodeId = s.destId!;
  s.phase = Phase.city;
  s.routeId = null;
  s.destId = null;
  s.routeDaysTotal = 0;
  s.routeWaterTotal = 0;
  s.routeDayIndex = 0;
  for (final lot in s.cargo.values) {
    lot.carriedQty = lot.qty;
  }
  _refreshNews(s, s.nodeId, s.day);
  final stop = umDororStopAt(s.day);
  _say(
    s,
    'وصلت ${nodeById(s.nodeId).name}.${stop.nodeId == s.nodeId ? ' وصادفت أم دورور في ${stop.name}: طلب ريفي على المحاصيل اليوم!' : ' أم دورور اليوم في ${stop.name}.'}',
  );
}

String? resolveEvent(GameState s, bool chooseA) {
  if (s.phase != Phase.event || s.pendingEventId == null) return 'لا حدث معلق';
  final ev = events.where((e) => e.id == s.pendingEventId).firstOrNull;
  if (ev == null) return 'حدث غير معروف';
  final c = chooseA ? ev.a : ev.b;
  // لا أثر مدفوع بلا مال، ولا مكافأة مقابل ما لا تملكه.
  if (c.money < 0 && s.money < -c.money) {
    return 'لا مال كافٍ لهذا الخيار (${-c.money} جنيهاً)، اختر غيره.';
  }
  if (ev.id == 'special_request' && chooseA && s.cargo.isEmpty) {
    return 'لا بضاعة معك تبيعها للتاجر، اختر غيره.';
  }
  // مكافأة ثقة مقابل ما لا تملكه تُلغى بدل رفض الخيار، حتى لا يُغلق
  // الخياران معاً على لاعب مفلس (لا طريق مسدود في حدث).
  final trustPayable =
      !((c.food < 0 && s.food < -c.food) ||
          (c.water < 0 && s.water < -c.water));
  final rng = Rng(s.rngState);
  s.money += c.money;
  // نقص ماء/طعام عن المطلوب يجهد الجمال بدل أن يكون مجانياً
  final waterAfter = s.water + c.water;
  final foodAfter = s.food + c.food;
  if (waterAfter < 0) s.camelHealth += waterAfter * 3;
  if (foodAfter < 0) s.camelHealth += foodAfter * 3;
  s.water = waterAfter.clamp(0, 999);
  s.food = foodAfter.clamp(0, 999);
  while (s.freeSlots < 0 && s.water > 0) {
    s.water--;
  }
  while (s.freeSlots < 0 && s.food > 0) {
    s.food--;
  }
  if (c.spoilPermille > 0) _spoilCargo(s, c.spoilPermille, rng);
  if (c.health != 0) {
    s.camelHealth = (s.camelHealth + c.health).clamp(0, 100);
  }
  if (c.trust != 0 && (c.trust < 0 || trustPayable)) {
    final n = s.destId ?? s.nodeId;
    s.trust[n] = ((s.trust[n] ?? 0) + c.trust).clamp(0, 100);
  }
  if (ev.id == 'ship_arrival' && chooseA) {
    for (final e in importCaps.entries) {
      s.importStock[e.key] = e.value;
    }
  }
  s.daysLeft += c.delay;
  if (s.daysLeft < 0) s.daysLeft = 0;
  s.pendingEventId = null;
  s.phase = Phase.traveling;
  s.rngState = rng.state;
  _say(s, '${ev.title}: اخترت «${c.label}» (${c.costText}).');
  _camelHealthCheck(s);
  if (s.phase != Phase.finished && s.daysLeft <= 0) _arrive(s);
  return null;
}

/// شارة قراءة سعر: رخيص/عادل/غالٍ نسبة لمتوسط العقد.
String priceLabel(GameState s, String node, String good) {
  final p = s.priceMilli(node, good);
  final avg =
      nodes.fold(0, (sum, n) => sum + s.priceMilli(n.id, good)) ~/ nodes.length;
  if (avg <= 0) return 'عادل';
  final ratio = p * 1000 ~/ avg;
  if (ratio < 750) return 'رخيص جداً';
  if (ratio < 920) return 'رخيص';
  if (ratio <= 1080) return 'عادل';
  if (ratio <= 1300) return 'غالٍ';
  return 'غالٍ جداً';
}

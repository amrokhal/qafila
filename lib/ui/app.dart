import 'package:material_ui/material_ui.dart';

import '../data/save_repository.dart';
import '../domain/content.dart';
import '../domain/engine.dart';
import '../l10n/strings_ar.dart';

const sand = Color(0xFFEFE3C8);
const sandDeep = Color(0xFFD9BE8C);
const clay = Color(0xFFA85B32);
const ink = Color(0xFF2A1D14);
const nile = Color(0xFF146B6B);
const nileDeep = Color(0xFF0E4A52);
const wheat = Color(0xFFE3A72F);
const brick = Color(0xFFB23A2E);
const savanna = Color(0xFF5C7A3A);

class GameController extends ChangeNotifier {
  GameController(this.repo);
  final SaveRepository repo;
  GameState? state;
  String? error;
  bool loadedFromBackup = false;
  bool lostSave = false;

  Future<void> init() async {
    try {
      final loaded = await repo.load();
      if (loaded != null && loaded.state != null) {
        state = loaded.state;
        loadedFromBackup = loaded.fromBackup;
      } else {
        lostSave = loaded?.lostSave ?? false;
        state = newGame(DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF);
        await repo.save(state!);
      }
    } catch (e) {
      error = 'تعذّر فتح الحفظ: $e';
      state = newGame(42);
    }
    notifyListeners();
  }

  void _saveQuietly(GameState s) {
    repo.save(s).catchError((Object e) {
      error = 'تعذّر الحفظ التلقائي: $e';
      notifyListeners();
    });
  }

  void act(String? Function(GameState) fn) {
    final next = state!.clone();
    final err = fn(next);
    if (err != null) {
      error = err;
    } else {
      error = null;
      state = next;
      _saveQuietly(next); // حفظ تلقائي مسلسل بعد كل فعل ملتزم
    }
    notifyListeners();
  }

  Future<void> newRun() async {
    await repo.flush(); // لا حفظ قديم يطغى على الجولة الجديدة
    state = newGame(DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF);
    error = null;
    loadedFromBackup = false;
    lostSave = false;
    await repo.save(state!);
    notifyListeners();
  }
}

class QafilaApp extends StatelessWidget {
  const QafilaApp({super.key, required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Tajawal',
        scaffoldBackgroundColor: sand,
        colorScheme: ColorScheme.fromSeed(
          seedColor: clay,
          surface: sand,
          onSurface: ink,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: clay,
            foregroundColor: Colors.white,
            minimumSize: const Size(64, 52),
            textStyle: const TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: HomeScreen(controller: controller),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});
  final GameController controller;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int tab = 0;
  GameController get c => widget.controller;
  GameState get s => c.state!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_onChange);
    if (c.state == null) c.init();
  }

  void _onChange() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_onChange);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached) &&
        c.state != null) {
      c._saveQuietly(c.state!);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (c.state == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: nileDeep,
        foregroundColor: Colors.white,
        title: const Text(
          S.appName,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_stories),
            tooltip: 'مرجع العالم',
            onPressed: () => _showReference(context),
          ),
          IconButton(
            icon: const Icon(Icons.restart_alt),
            tooltip: S.newRun,
            onPressed: () => _confirmNewRun(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _Hud(s: s),
            if (c.loadedFromBackup)
              const _Banner(
                'استُعيد حفظك من النسخة الاحتياطية، آخر خطوة قد تكون مفقودة.',
              ),
            if (c.lostSave)
              const _Banner(
                'تعذّر استرجاع حفظك السابق لفساد نسختيه، فبدأت جولة جديدة. نعتذر عن ضياع الجولة.',
                danger: true,
              ),
            if (c.error != null) _Banner(c.error!, danger: true),
            if (s.lastMessage.isNotEmpty) _Banner(s.lastMessage),
            Expanded(child: _body()),
          ],
        ),
      ),
      bottomNavigationBar: s.phase == Phase.city
          ? NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.storefront),
                  label: S.market,
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2),
                  label: S.load,
                ),
                NavigationDestination(icon: Icon(Icons.map), label: S.map),
                NavigationDestination(
                  icon: Icon(Icons.menu_book),
                  label: S.ledger,
                ),
                NavigationDestination(
                  icon: Icon(Icons.newspaper),
                  label: S.news,
                ),
              ],
            )
          : null,
    );
  }

  Widget _body() {
    switch (s.phase) {
      case Phase.event:
        return _EventScreen(c: c);
      case Phase.traveling:
        return _TravelScreen(c: c);
      case Phase.finished:
        return _FinishedScreen(c: c);
      case Phase.city:
        return switch (tab) {
          0 => _MarketScreen(c: c),
          1 => _LoadScreen(c: c),
          2 => _MapScreen(c: c),
          3 => _LedgerScreen(c: c),
          _ => _NewsScreen(c: c),
        };
    }
  }

  Future<void> _confirmNewRun(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(S.newRun),
        content: const Text('ستبدأ جولة جديدة ويُستبدل الحفظ الحالي. متأكد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ابدأ من جديد'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await c.newRun();
      setState(() => tab = 0);
    }
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.danger = false});
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: danger
        ? brick.withValues(alpha: .15)
        : sandDeep.withValues(alpha: .55),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 15, color: danger ? brick : ink),
    ),
  );
}

class _Hud extends StatelessWidget {
  const _Hud({required this.s});
  final GameState s;
  @override
  Widget build(BuildContext context) {
    final pct = (s.netWorth * 100 ~/ goalMoney).clamp(0, 999);
    return Container(
      color: nileDeep,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _hudItem(Icons.payments, '${s.money} جنيهاً')),
              Expanded(child: _hudItem(Icons.water_drop, '${s.water} ماء')),
              Expanded(child: _hudItem(Icons.lunch_dining, '${s.food} طعام')),
              Expanded(
                flex: 2,
                child: _hudItem(
                  Icons.calendar_month,
                  '${S.day} ${s.day}/$runDays · ${seasonName(s.day)}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  '${S.goal}: صافي $goalMoney جنيهاً ($pct%)',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LinearProgressIndicator(
                  value: (s.netWorth / goalMoney).clamp(0, 1),
                  color: wheat,
                  backgroundColor: Colors.white24,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hudItem(IconData icon, String text) => Row(
    children: [
      Icon(icon, color: wheat, size: 18),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ),
    ],
  );
}

Widget _card({required Widget child}) => Card(
  color: Colors.white.withValues(alpha: .72),
  elevation: 0,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
    side: const BorderSide(color: sandDeep),
  ),
  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  child: Padding(padding: const EdgeInsets.all(14), child: child),
);

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({
    required this.qty,
    required this.onChanged,
    this.max = 99,
  });
  final int qty;
  final int max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        icon: const Icon(Icons.remove_circle_outline),
        tooltip: 'إنقاص الكمية',
        onPressed: qty > 1 ? () => onChanged(qty - 1) : null,
      ),
      Text(
        '$qty',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      IconButton(
        icon: const Icon(Icons.add_circle_outline),
        tooltip: 'زيادة الكمية',
        onPressed: qty < max ? () => onChanged(qty + 1) : null,
      ),
    ],
  );
}

class _MarketScreen extends StatefulWidget {
  const _MarketScreen({required this.c});
  final GameController c;
  @override
  State<_MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<_MarketScreen> {
  final Map<String, int> qty = {};
  @override
  Widget build(BuildContext context) {
    final s = widget.c.state!;
    final node = nodeById(s.nodeId);
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${node.name} — ${node.role}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.marketDayHere
                    ? 'اليوم أم دورور في ${umDororStopAt(s.day).name}: طلب ريفي يرفع أسعار المحاصيل شراءً وبيعاً (+25%، بيعاً حتى ${marketPremiumLeft(s, 'gum')} وحدة لكل محصول) ومؤن أرخص.'
                    : 'أم دورور اليوم في ${umDororStopAt(s.day).name}، وغداً في ${umDororStopAt(s.day + 1).name}. سوق ريفي أسبوعي، لكل بلدة يومها.',
              ),
              Text(
                'ثقة التجار بك هنا: ${s.trust[s.nodeId]}/100 · حد ائتمانك: ${s.creditLimitAt(s.nodeId)} · حمولة حرة: ${s.freeSlots} خانة',
              ),
              const Text(
                'عالم سوداني تجاري متخيَّل مستوحى من السودان الحقيقي، لا محاكاة لحقبة بعينها؛ كل الأسعار أرقام لعبة.',
                style: TextStyle(fontSize: 12.5, color: nile),
              ),
            ],
          ),
        ),
        for (final g in goods) _goodRow(s, g),
        Padding(
          padding: const EdgeInsets.all(12),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.nightlight_round),
            label: const Text('${S.restDay} (مبيت 4 جنيهات)'),
            onPressed: () => widget.c.act(restDay),
          ),
        ),
      ],
    );
  }

  Widget _goodRow(GameState s, GoodDef g) {
    final q = qty[g.id] ?? 5;
    final lot = s.cargo[g.id];
    final label = priceLabel(s, s.nodeId, g.id);
    final labelColor = label.contains('رخيص')
        ? nile
        : label.contains('غالٍ')
        ? brick
        : ink;
    // أفضل خبر معروف عن مدينة أخرى
    String hint = '';
    var bestRatio = 0;
    for (final n in nodes) {
      if (n.id == s.nodeId) continue;
      final news = s.news[n.id];
      if (news == null) continue;
      final p = news.prices[g.id] ?? 0;
      final ratio = p * 10 ~/ s.price(s.nodeId, g.id);
      if (ratio > bestRatio) {
        bestRatio = ratio;
        hint = 'في ${n.name} نحو $p (خبر منذ ${s.day - news.day} يوم)';
      }
    }
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  g.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Chip(
                label: Text(label, style: TextStyle(color: labelColor)),
                backgroundColor: sand,
              ),
              const SizedBox(width: 8),
              Text(
                '${s.price(s.nodeId, g.id)} جنيهاً',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Text(
            'خانة/وحدة: ${g.weight} · تلف يومي: ${g.spoilPermille}/1000${lot != null ? ' · تملك ${lot.qty} (شراء ${lot.avgCost}، جودة ${lot.qualityPermille ~/ 10}%)' : ''}${s.nodeId == 'port_sudan' && importCaps.containsKey(g.id) ? ' · واردات متاحة الآن: ${s.importStock[g.id] ?? 0} وحدة (كمية محددة تتجدد مع السفن)' : ''}',
          ),
          if (hint.isNotEmpty) Text(hint, style: const TextStyle(color: nile)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _QtyStepper(
                qty: q,
                max: (s.freeSlots ~/ g.weight).clamp(1, 99),
                onChanged: (v) => setState(() => qty[g.id] = v),
              ),
              FilledButton(
                onPressed: () => widget.c.act((st) => buy(st, g.id, q)),
                child: Text('${S.buy} ${buyTotalPrice(s, g.id, q)}'),
              ),
              OutlinedButton(
                onPressed: lot == null
                    ? null
                    : () => widget.c.act(
                        (st) => sell(st, g.id, q.clamp(1, lot.qty)),
                      ),
                child: Text(
                  lot == null
                      ? S.sell
                      : '${S.sell} ${sellTotalPrice(s, g.id, q.clamp(1, lot.qty))}',
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () =>
                  widget.c.act((st) => buy(st, g.id, q, credit: true)),
              child: const Text('${S.buyCredit} (+10%، سداد خلال 14 يوماً)'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadScreen extends StatefulWidget {
  const _LoadScreen({required this.c});
  final GameController c;
  @override
  State<_LoadScreen> createState() => _LoadScreenState();
}

class _LoadScreenState extends State<_LoadScreen> {
  int waterQty = 4, foodQty = 3;
  @override
  Widget build(BuildContext context) {
    final s = widget.c.state!;
    final node = nodeById(s.nodeId);
    final goodsSlots = s.usedSlots - s.water - s.food;
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'قافلتك: ${s.camels} جمال · صحة ${s.camelHealth}/100',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Row(
                  children: [
                    _segment(goodsSlots, s.capacity, clay, 'بضاعة $goodsSlots'),
                    _segment(s.water, s.capacity, nile, 'ماء ${s.water}'),
                    _segment(s.food, s.capacity, wheat, 'طعام ${s.food}'),
                    _segment(
                      s.freeSlots,
                      s.capacity,
                      sandDeep,
                      'حر ${s.freeSlots}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'السعة ${s.capacity} خانة: البضاعة والماء والطعام تتنافس عليها. هذا هو قرار «بضاعة أم ماء؟»',
              ),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'مؤن ${node.name}${s.marketDayHere ? ' (أم دورور قربك: مؤن أرخص اليوم)' : ''}: ماء ${supplyPrices(s).water} · طعام ${supplyPrices(s).food} للوحدة',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Row(
                children: [
                  const Text('ماء'),
                  _QtyStepper(
                    qty: waterQty,
                    onChanged: (v) => setState(() => waterQty = v),
                  ),
                  const Text('طعام'),
                  _QtyStepper(
                    qty: foodQty,
                    onChanged: (v) => setState(() => foodQty = v),
                  ),
                ],
              ),
              Row(
                children: [
                  FilledButton(
                    onPressed: () => widget.c.act(
                      (st) => buySupplies(st, waterQty, foodQty),
                    ),
                    child: const Text('جهّز المؤن'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => widget.c.act(
                      (st) => dropSupplies(
                        st,
                        waterQty.clamp(0, s.water),
                        foodQty.clamp(0, s.food),
                      ),
                    ),
                    child: const Text('خفّف الحمولة'),
                  ),
                ],
              ),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'الجمال',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              Text(
                'صحة ${s.camelHealth}/100. الراحة مع الطعام تشفي تدريجياً، ونفاد الصحة يقتل جملاً — وآخر جمل موته نهاية الجولة.',
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  FilledButton(
                    onPressed: () => widget.c.act(buyCamel),
                    child: const Text('اشترِ جملاً ($camelPrice)'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => widget.c.act(treatCamels),
                    child: const Text('عالج الجمال ($treatCost، +40 صحة)'),
                  ),
                ],
              ),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'حمولتك',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              Text(
                'قيمة تصفيتها لو بعتها هنا الآن: ${s.cargoValueHere} جنيهاً (بعد سيولة السوق ورسمه)',
              ),
              if (s.cargo.isEmpty)
                const Text('فارغة. عد إلى السوق واشترِ ما يرخص هنا.'),
              for (final e in s.cargo.entries)
                Text(
                  '${goodById(e.key).name}: ${e.value.qty} وحدة (شراء ${e.value.avgCost}، هنا ${s.price(s.nodeId, e.key)})',
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _segment(int slots, int capacity, Color color, String label) {
    if (slots <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: slots,
      child: Container(
        height: 34,
        color: color,
        alignment: Alignment.center,
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _MapScreen extends StatelessWidget {
  const _MapScreen({required this.c});
  final GameController c;
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'أنت في ${nodeById(s.nodeId).name} · ${seasonName(s.day)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'أم دورور اليوم: ${umDororStopAt(s.day).name} · غداً: ${umDororStopAt(s.day + 1).name} · بعده: ${umDororStopAt(s.day + 2).name}',
              ),
              const Text(
                'خريطة تخطيطية لا بمقياس رسم — النيل والبحر الأحمر للاهتداء فقط.',
                style: TextStyle(fontSize: 12.5, color: nile),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 260,
                child: CustomPaint(
                  painter: _MapPainter(s),
                  size: Size.infinite,
                ),
              ),
            ],
          ),
        ),
        for (final r in routesFrom(s.nodeId)) _routeCard(s, r),
      ],
    );
  }

  Widget _routeCard(GameState s, RouteDef r) {
    final dest = nodeById(r.other(s.nodeId));
    final fast = variantOf(r, true, summer: s.summer);
    final safe = variantOf(r, false, summer: s.summer);
    int waterTotal(
      ({int days, int waterPerDay, int waterTotal, int eventBonus}) v,
    ) => v.waterTotal;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'إلى ${dest.name} — ${r.terrain}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (r.fee > 0) Text('رسم عبور: ${r.fee} جنيهاً'),
          Text(
            'ماؤك الحالي ${s.water} وطعامك ${s.food}، وخاناتك الحرة ${s.freeSlots}.',
          ),
          const SizedBox(height: 6),
          if (r.waterPerDay == 0)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => c.act((st) => startTravel(st, r.id, false)),
                child: const Text('اعبر الجسر (يوم واحد، بلا ماء طريق)'),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => c.act((st) => startTravel(st, r.id, true)),
                    child: Text(
                      'سريع عطشان\n${fast.days} أيام · ماء الطريق ${waterTotal(fast)} · أحداث أكثر',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        c.act((st) => startTravel(st, r.id, false)),
                    child: Text(
                      'آمن بطيء\n${safe.days} أيام · ماء الطريق ${waterTotal(safe)} · أحداث أقل',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.s);
  final GameState s;
  @override
  void paint(Canvas canvas, Size size) {
    Offset pos(NodeDef n) =>
        Offset(n.x / 1000 * size.width, n.y / 1000 * size.height);
    // البحر الأحمر شرقاً
    final seaPaint = Paint()..color = nile.withValues(alpha: .18);
    final sea = Path()
      ..moveTo(size.width * .86, 0)
      ..quadraticBezierTo(
        size.width * .94,
        size.height * .3,
        size.width * .99,
        size.height * .55,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(sea, seaPaint);
    // النيل: أبيض من كوستي، أزرق من الجنوب الشرقي، يلتقيان عند الخرطوم شمالاً
    final nilePaint = Paint()
      ..color = nile.withValues(alpha: .75)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    Offset at(double x, double y) =>
        Offset(x / 1000 * size.width, y / 1000 * size.height);
    canvas.drawPath(
      Path()
        ..moveTo(at(545, 1000).dx, at(545, 1000).dy)
        ..quadraticBezierTo(
          at(560, 700).dx,
          at(560, 700).dy,
          at(565, 410).dx,
          at(565, 410).dy,
        )
        ..quadraticBezierTo(
          at(575, 220).dx,
          at(575, 220).dy,
          at(600, 0).dx,
          at(600, 0).dy,
        ),
      nilePaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(at(900, 1000).dx, at(900, 1000).dy)
        ..quadraticBezierTo(
          at(740, 650).dx,
          at(740, 650).dy,
          at(565, 410).dx,
          at(565, 410).dy,
        ),
      nilePaint,
    );
    // سهم الشمال
    final north = TextPainter(
      text: const TextSpan(
        text: '↑ شمال',
        style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: ink),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    north.paint(canvas, const Offset(4, 2));
    final routePaint = Paint()
      ..color = clay.withValues(alpha: .55)
      ..strokeWidth = 2.5;
    for (final r in routes) {
      canvas.drawLine(pos(nodeById(r.a)), pos(nodeById(r.b)), routePaint);
    }
    for (final n in nodes) {
      final p = pos(n);
      final here = n.id == s.nodeId;
      final market = umDororAt(s.day) == n.id;
      canvas.drawCircle(
        p,
        here ? 13 : 10,
        Paint()..color = here ? nile : (market ? wheat : clay),
      );
      canvas.drawCircle(
        p,
        here ? 13 : 10,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: market ? '${n.name} ★' : n.name,
          style: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13,
            color: ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, p + Offset(-tp.width / 2, 14));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.s.nodeId != s.nodeId || old.s.day != s.day;
}

class _LedgerScreen extends StatelessWidget {
  const _LedgerScreen({required this.c});
  final GameController c;
  String _word(int t) => t < 20
      ? 'غريب'
      : t < 45
      ? 'معروف'
      : t < 70
      ? 'موثوق'
      : 'صاحب دار';
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ثقة التجار بك',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const Text(
                'الثقة 20+ تفتح الشراء بالآجل (حدك = ثقتك × 10)، وتكبر بالوفاء في الموعد وبقيمة صفقاتك بسقف يومي. الدين المتأخر يغلق الآجل في كل الأسواق ويآكل الثقة كل يوم حتى يُسدَّد عند تجار مدينته.',
              ),
              for (final n in nodes) ...[
                Row(
                  children: [
                    SizedBox(width: 90, child: Text(n.name)),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: (s.trust[n.id] ?? 0) / 100,
                        color: savanna,
                        backgroundColor: sandDeep,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${s.trust[n.id]} · ${_word(s.trust[n.id] ?? 0)}'),
                  ],
                ),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'الديون',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              if (s.debts.isEmpty)
                const Text('دفترك نظيف. الشراء بالآجل يضاعف قدرتك إن وفيت.'),
              for (final d in s.debts)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${d.amount} جنيهاً لتجار ${nodeById(d.nodeId).name} · الاستحقاق يوم ${d.dueDay}${d.overdue ? ' · متأخر!' : ''}',
                        style: TextStyle(color: d.overdue ? brick : ink),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => c.act((st) => repayDebt(st, d.id)),
                      child: const Text('سدّد الآن'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        _card(child: const Text(S.offlineNote)),
      ],
    );
  }
}

class _NewsScreen extends StatelessWidget {
  const _NewsScreen({required this.c});
  final GameController c;
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    return ListView(
      children: [
        _card(
          child: const Text(
            'سعر مدينتك دقيق. أسعار غيرها أخبار تتقادم: كلما قدم الخبر اتسع نطاق الشك. خبر الدلّال الطازج بـ8 جنيهات.',
          ),
        ),
        for (final n in nodes) _nodeNews(s, n),
      ],
    );
  }

  Widget _nodeNews(GameState s, NodeDef n) {
    final here = n.id == s.nodeId;
    final news = s.news[n.id];
    final age = news == null ? null : s.day - news.day;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  n.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Chip(
                label: Text(
                  here
                      ? 'أنت هنا: سعر دقيق'
                      : age == null
                      ? 'لا خبر'
                      : age == 0
                      ? 'خبر اليوم'
                      : 'خبر منذ $age يوم${age >= 7 ? ' · قديم' : ''}',
                ),
                backgroundColor: sand,
              ),
            ],
          ),
          if (here || news != null)
            for (final g in goods)
              Builder(
                builder: (_) {
                  final p = here ? s.price(n.id, g.id) : news!.prices[g.id]!;
                  final spread = here ? 0 : (5 + age! * 5).clamp(5, 45);
                  final range = spread == 0
                      ? '$p'
                      : '${p * (100 - spread) ~/ 100}–${p * (100 + spread) ~/ 100}';
                  return Text('${g.name}: $range جنيهاً');
                },
              ),
          if (!here)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.campaign),
                label: const Text('اشترِ خبراً طازجاً (8 جنيهات)'),
                onPressed: () => c.act((st) => buyNews(st, n.id)),
              ),
            ),
        ],
      ),
    );
  }
}

class _TravelScreen extends StatelessWidget {
  const _TravelScreen({required this.c});
  final GameController c;
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    final r = routeById(s.routeId!);
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'في الطريق إلى ${nodeById(s.destId!).name} — ${r.terrain}',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${s.fastVariant ? 'الطريق السريع العطشان' : 'الطريق الآمن البطيء'} · بقي ${s.daysLeft} أيام · ماء ${s.water} · طعام ${s.food} · صحة الجمال ${s.camelHealth}',
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.directions_walk),
                  label: const Text(S.travelDay),
                  onPressed: () => c.act(travelStep),
                ),
              ),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'سجل الرحلة',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final line in s.log.reversed.take(8)) Text(line),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventScreen extends StatelessWidget {
  const _EventScreen({required this.c});
  final GameController c;
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    final ev = events.firstWhere((e) => e.id == s.pendingEventId);
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ev.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(ev.body, style: const TextStyle(fontSize: 16)),
            ],
          ),
        ),
        for (final (choice, isA) in [(ev.a, true), (ev.b, false)])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: isA ? clay : nile,
                padding: const EdgeInsets.all(16),
              ),
              onPressed: () => c.act((st) => resolveEvent(st, isA)),
              child: Column(
                children: [
                  Text(choice.label, style: const TextStyle(fontSize: 18)),
                  Text(
                    choice.costText,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

void _showReference(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: sand,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        builder: (_, scroll) => ListView(
          controller: scroll,
          children: [
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مرجع العالم',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const Text(
                    'عالم سوداني تجاري متخيَّل مستوحى من السودان الحقيقي، لا محاكاة ولا ادعاء حقبة بعينها. الأسماء والأدوار والمفردات من الواقع، وكل الأرقام أرقام لعبة للتوازن.',
                  ),
                ],
              ),
            ),
            for (final (title, body) in const [
              (
                'المدن',
                'الأبيض سوق الصمغ والكركديه في كردفان، القضارف عاصمة السمسم والذرة، كوستي ميناء النيل الأبيض، أم درمان أكبر سوق مفتوح، الخرطوم توأمها عبر الجسر، وبورتسودان بوابة التصدير والواردات. الخريطة تخطيطية لا بمقياس، ومدن كبرى أخرى (كسلا، ود مدني، عطبرة، الفاشر…) خارج نموذج المدن الست هذا.',
              ),
              (
                'أم دورور',
                'أسواق ريفية أسبوعية موثقة في كردفان ودارفور، لكل بلدة يومها، تغذي الأسواق المركزية بالمحاصيل. في اللعبة تكييف موسوم: سبع بلدات ريفية قرب مدن الإنتاج، طلبها يرفع أسعار المحاصيل شراءً وبيعاً بكمية محدودة.',
              ),
              (
                'السلع والمواسم',
                'صمغ وكركديه من كردفان، سمسم وذرة من القضارف، سكر وبن واردات عبر الميناء بكمية محددة تتجدد مع السفن. موسما اللعبة (شتاء حصاد وصيف وهبوب) تبسيط موسوم: السودان الحقيقي يعرف الخريف والفيضان أيضاً.',
              ),
              (
                'الطريق',
                'هبوب وحفير وتبلدي وجبنة ودلّال مفردات وظواهر سودانية حقيقية، موزعة في اللعبة على مناطقها تقريباً. الماء والطعام والبضاعة تتنافس على خانات الجمال، والجمال تمرض وتُشفى وتموت.',
              ),
              (
                'الثقة والآجل',
                'تجارة الآجل ودفتر الثقة واقعيان في روحهما؛ أرقام الثقة وحدود الائتمان ومهلة السداد أرقام لعبة.',
              ),
            ])
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(body),
                  ],
                ),
              ),
            _card(child: const Text(S.offlineNote)),
          ],
        ),
      ),
    ),
  );
}

class _FinishedScreen extends StatelessWidget {
  const _FinishedScreen({required this.c});
  final GameController c;
  @override
  Widget build(BuildContext context) {
    final s = c.state!;
    return ListView(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.goalReached ? 'حققت الهدف!' : 'انتهت الجولة',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'صافي قيمتك ${s.netWorth} جنيهاً (هدف $goalMoney) · مال ${s.money} · بضاعة بقيمة تصفيتها ${s.cargoValueHere} · ديون ${s.debtTotal}',
              ),
              Text(
                'إجمالي ربح البيع عن سعر الشراء: ${s.totalProfit} جنيهاً · جمال باقية: ${s.camels}',
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => c.newRun(),
                  child: const Text(S.newRun),
                ),
              ),
            ],
          ),
        ),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'سجل الجولة',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final line in s.log.reversed.take(15)) Text(line),
            ],
          ),
        ),
      ],
    );
  }
}

/// محتوى النموذج الأول: 6 عقد، 6 سلع، موسمان، 20 حدثاً.
/// كل الأرقام أرقام لعبة للتوازن (انظر GDD §2.1-5)، لا أسعار تاريخية.
/// عالم سوداني تجاري متخيَّل مستوحى من السودان الحقيقي، لا محاكاة لحقبة.
/// الأسماء والأدوار مستوحاة من database.md؛ جدول أم دورور تكييف موسوم.
library;

class NodeDef {
  const NodeDef(
    this.id,
    this.name,
    this.role,
    this.x,
    this.y,
    this.liquidity,
    this.waterPrice,
    this.foodPrice,
  );
  final String id, name, role;
  final int x, y; // إحداثيات خريطة تخطيطية 0..1000
  final int liquidity; // عمق سوق تقريبي (وحدات)
  final int waterPrice, foodPrice;
}

class GoodDef {
  const GoodDef(
    this.id,
    this.name,
    this.base,
    this.weight,
    this.spoilPermille,
    this.factor,
    this.winterPermille,
    this.summerPermille,
  );
  final String id, name;
  final int base; // سعر أساس (جنيه لعبة)
  final int weight; // خانات حمولة للوحدة
  final int spoilPermille; // تلف يومي بالألف
  final Map<String, int> factor; // عامل سعر لكل عقدة بالألف
  final int winterPermille, summerPermille;
}

class RouteDef {
  const RouteDef(
    this.id,
    this.a,
    this.b,
    this.days,
    this.waterPerDay,
    this.terrain,
    this.fee,
  );
  final String id, a, b, terrain;
  final int days, waterPerDay, fee;
  String other(String node) => node == a ? b : a;
}

class EventChoice {
  const EventChoice(
    this.label,
    this.costText, {
    this.money = 0,
    this.water = 0,
    this.food = 0,
    this.delay = 0,
    this.spoilPermille = 0,
    this.trust = 0,
    this.health = 0,
  });
  final String label, costText;
  final int money, water, food, delay, spoilPermille, trust, health;
}

class EventDef {
  const EventDef(
    this.id,
    this.title,
    this.body,
    this.a,
    this.b, {
    this.summerOnly = false,
    this.dryOnly = false,
    this.ruralOnly = false,
  });
  final String id, title, body;
  final EventChoice a, b;
  final bool summerOnly, dryOnly;
  // ruralOnly: سافانا/وسط وغرب فقط — لا يظهر على طرق الميناء الصحراوية.
  final bool ruralOnly;
}

const nodes = <NodeDef>[
  NodeDef(
    'el_obeid',
    'الأبيض',
    'سوق الصمغ والكركديه في كردفان',
    200,
    520,
    42,
    2,
    3,
  ),
  NodeDef(
    'kosti',
    'كوستي',
    'ميناء النيل الأبيض وبوابة الغرب',
    545,
    620,
    36,
    1,
    3,
  ),
  NodeDef(
    'omdurman',
    'أم درمان',
    'أكبر سوق مفتوح: طلب شعبي عالٍ وسيولة واسعة',
    505,
    385,
    72,
    1,
    2,
  ),
  NodeDef(
    'khartoum',
    'الخرطوم',
    'واردات أرخص وطلب أهدأ من أم درمان',
    565,
    410,
    60,
    1,
    3,
  ),
  NodeDef('gadarif', 'القضارف', 'عاصمة السمسم والذرة', 760, 470, 46, 2, 2),
  NodeDef(
    'port_sudan',
    'بورتسودان',
    'الميناء: تصدير وواردات قليلة محددة بكمية',
    905,
    180,
    66,
    3,
    4,
  ),
];

NodeDef nodeById(String id) => nodes.firstWhere((n) => n.id == id);

const goods = <GoodDef>[
  GoodDef(
    'gum',
    'صمغ عربي',
    60,
    1,
    1,
    {
      'el_obeid': 700,
      'kosti': 900,
      'omdurman': 1150,
      'khartoum': 1050,
      'gadarif': 1000,
      'port_sudan': 1600,
    },
    900,
    1150,
  ),
  GoodDef(
    'hibiscus',
    'كركديه',
    45,
    1,
    3,
    {
      'el_obeid': 650,
      'kosti': 900,
      'omdurman': 1200,
      'khartoum': 1080,
      'gadarif': 1050,
      'port_sudan': 1550,
    },
    950,
    1100,
  ),
  GoodDef(
    'sesame',
    'سمسم',
    40,
    2,
    4,
    {
      'el_obeid': 900,
      'kosti': 1000,
      'omdurman': 1200,
      'khartoum': 1100,
      'gadarif': 650,
      'port_sudan': 1500,
    },
    900,
    1120,
  ),
  GoodDef(
    'sorghum',
    'ذرة',
    18,
    2,
    5,
    {
      'el_obeid': 1300,
      'kosti': 950,
      'omdurman': 1150,
      'khartoum': 1050,
      'gadarif': 600,
      'port_sudan': 1150,
    },
    850,
    1200,
  ),
  GoodDef(
    'sugar',
    'سكر',
    50,
    1,
    2,
    {
      'el_obeid': 1600,
      'kosti': 1100,
      'omdurman': 1250,
      'khartoum': 1100,
      'gadarif': 1450,
      'port_sudan': 700,
    },
    1050,
    1000,
  ),
  GoodDef(
    'coffee',
    'بن',
    80,
    1,
    2,
    {
      'el_obeid': 1700,
      'kosti': 1450,
      'omdurman': 1300,
      'khartoum': 1150,
      'gadarif': 1150,
      'port_sudan': 750,
    },
    1000,
    1050,
  ),
];

GoodDef goodById(String id) => goods.firstWhere((g) => g.id == id);

const routes = <RouteDef>[
  RouteDef('obeid_kosti', 'el_obeid', 'kosti', 3, 2, 'سافانا وحفير موسمي', 0),
  RouteDef(
    'obeid_khartoum',
    'el_obeid',
    'khartoum',
    5,
    3,
    'مباشر: أقصر مسافة وأشد عطشاً',
    0,
  ),
  RouteDef('kosti_omdurman', 'kosti', 'omdurman', 3, 1, 'ضفة النيل الأبيض', 0),
  RouteDef(
    'omdurman_khartoum',
    'omdurman',
    'khartoum',
    1,
    0,
    'جسر النيل بين المدينتين التوأم',
    3,
  ),
  RouteDef('khartoum_gadarif', 'khartoum', 'gadarif', 4, 2, 'سهول طينية', 0),
  RouteDef(
    'gadarif_port',
    'gadarif',
    'port_sudan',
    5,
    2,
    'سهول الشرق ثم تلال البحر الأحمر، بمحطات ماء',
    10,
  ),
  RouteDef(
    'khartoum_port',
    'khartoum',
    'port_sudan',
    6,
    2,
    'صحراء البحر الأحمر بمحطات ماء متباعدة',
    10,
  ),
];

RouteDef routeById(String id) => routes.firstWhere((r) => r.id == id);
List<RouteDef> routesFrom(String node) =>
    routes.where((r) => r.a == node || r.b == node).toList();

/// أم دورور: أسواق ريفية أسبوعية (موثقة في كردفان ودارفور) تغذي المدن.
/// تكييف لعبة موسوم: سبع بلدات ريفية، لكل بلدة يومها الواحد في الأسبوع،
/// وتُزار من أقرب مدينة في النموذج. لا أم دورور في العاصمة ولا الميناء.
class UmDororStop {
  const UmDororStop(this.name, this.nodeId);
  final String name; // بلدة ريفية (وصف تكييفي، لا اسم بلدة حقيقية بعينها)
  final String nodeId; // أقرب مدينة في النموذج
}

const umDororCycle = <UmDororStop>[
  UmDororStop('بلدة ريفية قرب كوستي', 'kosti'),
  UmDororStop('بلدة ريفية قرب القضارف', 'gadarif'),
  UmDororStop('بلدة ريفية قرب الأبيض', 'el_obeid'),
  UmDororStop('بلدة على ضفة النيل الأبيض', 'kosti'),
  UmDororStop('بلدة ريفية شرق القضارف', 'gadarif'),
  UmDororStop('بلدة ريفية غرب الأبيض', 'el_obeid'),
  UmDororStop('بلدة ريفية جنوب الأبيض', 'el_obeid'),
];
UmDororStop umDororStopAt(int day) => umDororCycle[day % umDororCycle.length];
String umDororAt(int day) => umDororStopAt(day).nodeId;

/// سلع ريفية يشتد طلب أم دورور عليها (محاصيل، لا واردات الميناء).
const umDororGoods = {'gum', 'hibiscus', 'sesame', 'sorghum'};

const seasonLength = 45; // موسمان × 45 يوماً = جولة 90 يوماً
bool isSummer(int day) => day >= seasonLength;
String seasonName(int day) => isSummer(day) ? 'صيف وهبوب' : 'شتاء الحصاد';

const events = <EventDef>[
  EventDef(
    'haboob',
    'هبوب في الأفق',
    'غبار كثيف يقترب، رأيته من العقدة الماضية كما حذّرك الدلّال.',
    EventChoice(
      'انتظر يوماً حتى يهدأ',
      '−1 طعام، +1 يوم تأخير',
      food: -1,
      delay: 1,
    ),
    EventChoice(
      'واصل وسط الغبار',
      'خطر تلف جزء من الحمولة المكشوفة',
      spoilPermille: 70,
    ),
    summerOnly: true,
  ),
  EventDef(
    'crowded_well',
    'بئر مزدحمة',
    'قافلة كبيرة سبقتك إلى البئر، والدور طويل.',
    EventChoice('انتظر دورك', '+1 يوم، −1 طعام', food: -1, delay: 1),
    EventChoice(
      'ادفع أولوية سقي',
      '−25 جنيهاً، تملأ ماءك',
      money: -25,
      water: 4,
    ),
    dryOnly: true,
  ),
  EventDef(
    'salty_well',
    'ماء مالح',
    'ماء البئر مائل للملوحة، الجمال تتردد.',
    EventChoice(
      'اسقِ بحذر',
      '+3 ماء، تلف بسيط محتمل',
      water: 3,
      spoilPermille: 20,
    ),
    EventChoice('تجاوز لبئر أبعد', '−2 ماء من قربك', water: -2),
    dryOnly: true,
  ),
  EventDef(
    'passing_caravan',
    'قافلة عابرة',
    'قافلة تعرض ماءً وطعاماً بثمن مرتفع، أو خبر أسعار طازجاً.',
    EventChoice(
      'اشترِ مؤناً غالية',
      '−30 جنيهاً، +4 ماء +2 طعام',
      money: -30,
      water: 4,
      food: 2,
    ),
    EventChoice(
      'تبادل الأخبار والضيافة',
      'ثقة +3، −1 طعام',
      food: -1,
      trust: 3,
    ),
  ),
  EventDef(
    'special_request',
    'طلب خاص',
    'تاجر في محطة الطريق يريد بضاعة بسرعة ويدفع فوق السوق.',
    EventChoice(
      'بِع له جزءاً الآن',
      '+45 جنيهاً، تلف/نقص حمولة بسيط',
      money: 45,
      spoilPermille: 60,
    ),
    EventChoice('احتفظ لحمولتك للسوق', 'لا أثر فوري'),
  ),
  EventDef(
    'camel_lame',
    'جمل يعرج',
    'أحد الجمال يبطئ القافلة، يحتاج راحة وعلاجاً بسيطاً.',
    EventChoice(
      'ارح يوماً وعالجه',
      '+1 يوم، −1 طعام −10 جنيهات، صحة جمال +20',
      food: -1,
      delay: 1,
      money: -10,
      health: 20,
    ),
    EventChoice(
      'خفف الحمل وواصل ببطء',
      '+1 يوم تأخير، صحة جمال −5',
      delay: 1,
      health: -5,
    ),
  ),
  EventDef(
    'mud',
    'وحل الطريق',
    'مطر حديث جعل المقطع الطيني زلقاً ثقيلاً.',
    EventChoice('التف من مرتفع أطول', '+1 يوم، −1 ماء', delay: 1, water: -1),
    EventChoice('اعبر الوحل مباشرة', 'تلف رطوبة في الحمولة', spoilPermille: 80),
    summerOnly: true,
    ruralOnly: true,
  ),
  EventDef(
    'wadi_flood',
    'سيل وادٍ',
    'وادٍ يهدر أمامك بعد مطر بعيد.',
    EventChoice('انتظر انحسار الماء', '+1 يوم، −1 طعام', delay: 1, food: -1),
    EventChoice('اعبر من مخاضة ضحلة', 'خطر بلل الحمولة', spoilPermille: 90),
    summerOnly: true,
  ),
  EventDef(
    'heat_wave',
    'موجة حر',
    'شمس قاسية وسراب على الطريق.',
    EventChoice(
      'سافر فجراً وارتح ظهراً',
      '+1 يوم، ماء أقل استهلاكاً',
      delay: 1,
      water: 1,
    ),
    EventChoice('واصل في الحر', '−3 ماء إضافي', water: -3),
    summerOnly: true,
  ),
  EventDef(
    'toll',
    'رسم عبور',
    'بوابة محطة تطلب رسم عبور معلناً.',
    EventChoice('ادفع الرسم', '−20 جنيهاً', money: -20),
    EventChoice('فاوض بسمعتك', 'ثقة −4 إن أصررت، بلا دفع', trust: -4),
  ),
  EventDef(
    'vet_check',
    'فحص بيطري',
    'بيطري المحطة يفحص الجمال قبل المتابعة.',
    EventChoice(
      'ادفع وافحص رسمياً',
      '−15 جنيهاً، ثقة +2، صحة جمال +15',
      money: -15,
      trust: 2,
      health: 15,
    ),
    EventChoice('انتظر دوراً أرخص', '+1 يوم', delay: 1),
  ),
  EventDef(
    'tea_stop',
    'جبنة وشاي',
    'ست شاي وأهل محطة يدعونك لجبنة وشاي، والحديث أخبار سوق.',
    EventChoice('اجلس واشرب', '−8 جنيهات، ثقة +4', money: -8, trust: 4),
    EventChoice('اعتذر وواصل', 'لا أثر، لكن فاتك الخبر'),
  ),
  EventDef(
    'lost_marks',
    'علامات غامضة',
    'أكوام الحجارة الاهتدائية تفرعت، والطريق غير واضح.',
    EventChoice('ارجع لآخر علامة مؤكدة', '+1 يوم، −1 ماء', delay: 1, water: -1),
    EventChoice('تابع حدسك', 'خطر تأخير وتلف', delay: 1, spoilPermille: 30),
    dryOnly: true,
  ),
  EventDef(
    'hafir',
    'حفير ممتلئ',
    'حفير مطر على جانب الطريق، ماؤه صافٍ اليوم.',
    EventChoice(
      'املأ كل القرب',
      '+6 ماء، −5 جنيهات لأهل البلدة',
      water: 6,
      money: -5,
      trust: 2,
    ),
    EventChoice('اشرب وامضِ', '+2 ماء', water: 2),
    summerOnly: true,
    ruralOnly: true,
  ),
  EventDef(
    'baobab',
    'تبلدي البلدة',
    'أهل بلدة يعرضون ماء تبلدي مخزوناً للجفاف بثمن.',
    EventChoice(
      'اشترِ ماء التبلدي',
      '−18 جنيهاً، +5 ماء',
      money: -18,
      water: 5,
    ),
    EventChoice('اكتفِ بما معك', 'لا أثر فوري'),
    dryOnly: true,
    ruralOnly: true,
  ),
  EventDef(
    'market_rumor',
    'خبر سوق عاجل',
    'مسافر يؤكد أن طلباً مفاجئاً رفع أسعار وجهتك، خبره منذ يوم.',
    EventChoice(
      'أسرع نحو الوجهة',
      '−2 ماء، تصل أبكر بيوم',
      water: -2,
      delay: -1,
    ),
    EventChoice('امضِ بإيقاعك', 'لا أثر فوري'),
  ),
  EventDef(
    'ship_arrival',
    'سفينة في الميناء',
    'خبر وصول سفينة بضائع: واردات الميناء قد ترخص قريباً.',
    EventChoice(
      'خطط لشراء الواردات',
      'ثقة +2، وكمية واردات الميناء تتجدد',
      trust: 2,
    ),
    EventChoice('تجاهل الخبر', 'لا أثر فوري'),
  ),
  EventDef(
    'broken_strap',
    'حزام مقطوع',
    'انقطع حزام تحميل وسقطت أحمال على الرمل.',
    EventChoice('أصلح واعد التحميل', '−12 جنيهاً، لا تلف', money: -12),
    EventChoice('اربط بما تيسر', 'تلف جزء من الحمولة', spoilPermille: 50),
  ),
  EventDef(
    'village_need',
    'بلدة محتاجة',
    'بلدة صغيرة تطلب ذرة وماء، وتعد بثقة وخبر وسقي مجاني.',
    EventChoice(
      'ساعد بما تستطيع',
      '−1 طعام −2 ماء، ثقة +8',
      food: -1,
      water: -2,
      trust: 8,
    ),
    EventChoice('اعتذر، حمولتك للسوق', 'ثقة −2', trust: -2),
  ),
  EventDef(
    'night_camp',
    'مخيم ليلي جيد',
    'مخيم رعي آمن بماء وعشب، ليلة راحة كاملة ممكنة.',
    EventChoice(
      'بتّ وارتح',
      '−1 طعام، +3 ماء، ثقة +1، صحة جمال +8',
      food: -1,
      water: 3,
      trust: 1,
      health: 8,
    ),
    EventChoice('واصل ليلاً', 'تصل أبكر، −2 ماء', delay: -1, water: -2),
  ),
];

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'printer_stub.dart' if (dart.library.html) 'printer_web.dart' as printer;

// ======== الألوان ========
const kDark = Color(0xFF111827);
const kDark2 = Color(0xFF1F2937);
const kGreen = Color(0xFF0CA678);
const kGreenDark = Color(0xFF087F5B);
const kTeal = Color(0xFF0D9488);
const kOrange = Color(0xFFF08C00);
const kOrangeDark = Color(0xFFE67700);
const kRed = Color(0xFFE03131);
const kPurple = Color(0xFF7048E8);
const kPurpleLight = Color(0xFF9775FA);
const kBg = Color(0xFFE9EEF5);
const kBorder = Color(0xFFCBD5E1);
const kTextGrey = Color(0xFF495057);
const kKey = 'smart_pos_data_v8';
const kSyncUrlKey = 'smart_pos_sync_url';

String money(int v) {
  final s = v.abs().toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}$b';
}

int? parseIntSmart(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  String t = s.trim();
  for (int i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], i.toString());
  }
  return int.tryParse(t);
}

String fmtDate(DateTime d) {
  const days = ['السبت','الأحد','الإثنين','الثلاثاء','الأربعاء','الخميس','الجمعة'];
  const months = ['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
  return '${days[(d.weekday + 1) % 7]}، ${d.day} ${months[d.month - 1]} ${d.year}';
}

String fmtTime(DateTime d) {
  final h = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
  final m = d.minute.toString().padLeft(2, '0');
  final s = d.second.toString().padLeft(2, '0');
  return '$h:$m:$s ${d.hour >= 12 ? "م" : "ص"}';
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'فريده للحدايد والدهانات',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          scaffoldBackgroundColor: kBg,
          primaryColor: kDark,
          dividerColor: kBorder,
          useMaterial3: true,
          fontFamily: 'Tahoma',
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: kBorder, width: 1.2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: kBorder, width: 1.2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: kTeal, width: 1.6),
            ),
            labelStyle: const TextStyle(color: kTextGrey, fontWeight: FontWeight.w600),
          ),
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            contentTextStyle: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: Colors.white),
          ),
        ),
        builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const PosPage(),
      );
}

class Clock extends StatefulWidget {
  const Clock({super.key});
  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  DateTime now = DateTime.now();
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }
  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.white.withOpacity(0.18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(fmtDate(now), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
            Text(fmtTime(now), style: const TextStyle(color: Color(0xFFB0F0E8), fontSize: 11, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class PosPage extends StatefulWidget {
  const PosPage({super.key});
  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  int nav = 0;
  bool loaded = false;
  bool showCart = false;
  String cat = 'الكل';
  String search = '';
  final searchCtrl = TextEditingController();
  String customer = 'زبون نقدي (بدون حساب)';
  int discount = 0;
  int cash = 600;
  int counter = 1001;
  String storeName = 'فريده للحدايد والدهانات';
  String storePhone = '01206144675 - 01095941134';
  String storeAddr = 'الفاخورة سنديون قلوب القليوبيه';

  // متغيرات المزامنة
  String syncUrl = '';
  Timer? _syncTimer;
  bool _syncing = false;
  String _lastSyncHash = '';

  List<Map<String, dynamic>> products = [
    {'n': 'بستلة GLC سوبر دايتون 3030 مط (14 لتر)', 'p': 600, 'c': 520, 's': 6, 'u': 'بستلة', 'cat': 'دهانات وبويات'},
    {'n': 'جالون GLC سوبر دايتون 3030 مط (3.5 لتر)', 'p': 185, 'c': 160, 's': 0, 'u': 'جالون', 'cat': 'دهانات وبويات'},
    {'n': 'بستلة GLC أكر يليك 7070 نصف لمعة (14 لتر)', 'p': 540, 'c': 470, 's': 0, 'u': 'بستلة', 'cat': 'دهانات وبويات'},
    {'n': 'جالون GLC أكر يليك 7070 نصف لمعة (3.5 لتر)', 'p': 165, 'c': 140, 's': 0, 'u': 'جالون', 'cat': 'دهانات وبويات'},
    {'n': 'بستلة GLC سيلر مائي أساس جوانط (14 لتر)', 'p': 420, 'c': 360, 's': 0, 'u': 'بستلة', 'cat': 'دهانات وبويات'},
    {'n': 'جالون GLC سيلر مائي أساس جوانط (3.5 لتر)', 'p': 130, 'c': 110, 's': 0, 'u': 'جالون', 'cat': 'دهانات وبويات'},
    {'n': 'جالون ورنيش مائي شفاف ديكوري لامع للأحجار', 'p': 210, 'c': 180, 's': 0, 'u': 'جالون', 'cat': 'لاكيهات ودهانات زيتية'},
    {'n': 'لاكيه أبيض لامع سوبر GLC (جالون 3 لتر)', 'p': 195, 'c': 165, 's': 0, 'u': 'جالون', 'cat': 'لاكيهات ودهانات زيتية'},
    {'n': 'صبغة أخشاب زيتية مركزة (أزو / ماهوجني / عسلي)', 'p': 55, 'c': 42, 's': 4, 'u': 'كجم', 'cat': 'لاكيهات ودهانات زيتية'},
    {'n': 'صبغة أخشاب مائية حصي جوز بني 1 كجم', 'p': 60, 'c': 48, 's': 0, 'u': 'كجم', 'cat': 'لاكيهات ودهانات زيتية'},
    {'n': 'سكارة معجون حوائط دايتون بودرة 15 كجم', 'p': 80, 'c': 65, 's': 3, 'u': 'شيكارة', 'cat': 'أقفال وكوالين ومفصلات'},
    {'n': 'كوالين أمان 3 مفاتيح', 'p': 150, 'c': 120, 's': 12, 'u': 'قطعة', 'cat': 'أقفال وكوالين ومفصلات'},
    {'n': 'مفصلة نحاس 4 بوصة', 'p': 25, 'c': 18, 's': 40, 'u': 'زوج', 'cat': 'أقفال وكوالين ومفصلات'},
    {'n': 'مسامير خشابي 2 بوصة', 'p': 30, 'c': 24, 's': 25, 'u': 'كيلو', 'cat': 'حدايد ومسامير ومنتجات'},
    {'n': 'رول دهان صوف 9 بوصة', 'p': 45, 'c': 35, 's': 15, 'u': 'قطعة', 'cat': 'عدد وأدوات'},
    {'n': 'فرشة دهان 4 بوصة', 'p': 20, 'c': 14, 's': 18, 'u': 'قطعة', 'cat': 'عدد وأدوات'},
  ];
  List<Map<String, dynamic>> cart = [];
  List<Map<String, dynamic>> invoices = [];
  List<Map<String, dynamic>> customers = [
    {'n': 'زبون نقدي (بدون حساب)', 'ph': '', 'd': 0},
    {'n': 'مهندس أحمد', 'ph': '01000000001', 'd': 0},
    {'n': 'مقاول محمد', 'ph': '01000000002', 'd': 0},
  ];
  List<Map<String, dynamic>> expenses = [];
  List<Map<String, dynamic>> purchases = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      syncUrl = p.getString(kSyncUrlKey) ?? '';
      final raw = p.getString(kKey);
      if (raw != null && raw.isNotEmpty) {
        final d = jsonDecode(raw) as Map<String, dynamic>;
        products = List<Map<String, dynamic>>.from((d['products'] ?? []).map((e) => Map<String, dynamic>.from(e)));
        invoices = List<Map<String, dynamic>>.from((d['invoices'] ?? []).map((e) => Map<String, dynamic>.from(e)));
        customers = List<Map<String, dynamic>>.from((d['customers'] ?? customers).map((e) => Map<String, dynamic>.from(e)));
        expenses = List<Map<String, dynamic>>.from((d['expenses'] ?? []).map((e) => Map<String, dynamic>.from(e)));
        purchases = List<Map<String, dynamic>>.from((d['purchases'] ?? []).map((e) => Map<String, dynamic>.from(e)));
        cash = (d['cash'] ?? 600) as int;
        counter = (d['counter'] ?? 1001) as int;
        storeName = (d['storeName'] ?? storeName).toString();
        storePhone = (d['storePhone'] ?? storePhone).toString();
        storeAddr = (d['storeAddr'] ?? storeAddr).toString();
      }
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
    _startSync();
  }

  void _startSync() {
    _syncTimer?.cancel();
    if (syncUrl.trim().isEmpty) return;
    _pullFromCloud();
    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pullFromCloud());
  }

  String _payloadJson() => jsonEncode({
        'products': products,
        'invoices': invoices,
        'customers': customers,
        'expenses': expenses,
        'purchases': purchases,
        'cash': cash,
        'counter': counter,
        'storeName': storeName,
        'storePhone': storePhone,
        'storeAddr': storeAddr,
      });

  String _cleanUrl() {
    var u = syncUrl.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    return u;
  }

  Future<void> _pullFromCloud() async {
    if (syncUrl.trim().isEmpty || _syncing) return;
    _syncing = true;
    try {
      final res = await http
          .get(Uri.parse('${_cleanUrl()}/smart_pos_data.json'))
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200 && res.body != 'null' && res.body.isNotEmpty) {
        final d = jsonDecode(res.body) as Map<String, dynamic>;
        final incomingHash = jsonEncode(d);
        if (incomingHash != _lastSyncHash) {
          _lastSyncHash = incomingHash;
          products = List<Map<String, dynamic>>.from((d['products'] ?? []).map((e) => Map<String, dynamic>.from(e)));
          invoices = List<Map<String, dynamic>>.from((d['invoices'] ?? []).map((e) => Map<String, dynamic>.from(e)));
          customers = List<Map<String, dynamic>>.from((d['customers'] ?? customers).map((e) => Map<String, dynamic>.from(e)));
          expenses = List<Map<String, dynamic>>.from((d['expenses'] ?? []).map((e) => Map<String, dynamic>.from(e)));
          purchases = List<Map<String, dynamic>>.from((d['purchases'] ?? []).map((e) => Map<String, dynamic>.from(e)));
          cash = (d['cash'] ?? cash) as int;
          counter = (d['counter'] ?? counter) as int;
          storeName = (d['storeName'] ?? storeName).toString();
          storePhone = (d['storePhone'] ?? storePhone).toString();
          storeAddr = (d['storeAddr'] ?? storeAddr).toString();
          if (mounted) setState(() {});
        }
      }
    } catch (_) {}
    _syncing = false;
  }

  Future<void> _pushToCloud() async {
    if (syncUrl.trim().isEmpty) return;
    try {
      final payload = _payloadJson();
      _lastSyncHash = jsonEncode(jsonDecode(payload));
      await http
          .put(
            Uri.parse('${_cleanUrl()}/smart_pos_data.json'),
            headers: {'Content-Type': 'application/json'},
            body: payload,
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    final payload = _payloadJson();
    final ok = await p.setString(kKey, payload);
    if (!ok) throw Exception('فشل الحفظ');
    await _pushToCloud();
    await p.reload();
    final check = p.getString(kKey);
    if (check == null || check.isEmpty) throw Exception('لم يتم تأكيد الحفظ');
  }

  void snack(String m, {bool err = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      backgroundColor: err ? kRed : kGreenDark,
    ));
  }

  int get lowStock => products.where((e) => (e['s'] as int) <= 5).length;
  int get wholesale => products.fold<int>(0, (a, e) => a + (e['s'] as int) * (e['c'] as int));
  int get retail => products.fold<int>(0, (a, e) => a + (e['s'] as int) * (e['p'] as int));
  int get subTotal => cart.fold<int>(0, (a, e) => a + (e['p'] as int) * (e['q'] as int));
  int get finalTotal {
    final v = subTotal - discount;
    return v < 0 ? 0 : v;
  }

  void addToCart(Map<String, dynamic> pr) {
    if ((pr['s'] as int) <= 0) {
      snack('الكمية غير متوفرة في المخزون!', err: true);
      return;
    }
    setState(() {
      final i = cart.indexWhere((e) => e['n'] == pr['n']);
      if (i >= 0) {
        if ((cart[i]['q'] as int) < (pr['s'] as int)) {
          cart[i]['q'] = (cart[i]['q'] as int) + 1;
        }
      } else {
        cart.add({'n': pr['n'], 'p': pr['p'], 'c': pr['c'], 'q': 1});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const Scaffold(body: Center(child: CircularProgressIndicator(color: kTeal)));
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _navBar(),
            Expanded(
              child: nav == 0
                  ? _posBody()
                  : nav == 1
                      ? _inventory()
                      : nav == 2
                          ? _clients()
                          : nav == 3
                              ? _reports()
                              : nav == 4
                                  ? _purchases()
                                  : nav == 5
                                      ? _expenses()
                                      : _settings(),
            ),
          ],
        ),
      ),
    );
  }

  // ======== الهيدر (مع طلب الملاحظة 5) ========
  Widget _header() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B1220), Color(0xFF1E3A5F)],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [kGreen, kTeal]),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: kGreen.withOpacity(0.25),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: kGreen.withOpacity(0.7)),
                          ),
                          child: Text(
                            'الأصناف: ${products.length}',
                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$storeAddr • $storePhone',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Clock(),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _stat('بضاعة جملة', '${money(wholesale)} ج.م', kPurpleLight),
              _stat('بضاعة قطاعي', '${money(retail)} ج.م', kOrange),
              _stat('كاش الدرج', '${money(cash)} ج.م', const Color(0xFF4DD4C4)),
              _stat('نواقص المخزن', '$lowStock صنف', lowStock > 0 ? const Color(0xFFFFA94D) : kGreen),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String t, String v, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: c.withOpacity(0.18),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.withOpacity(0.85), width: 1.2),
          ),
          child: Column(
            children: [
              Text(
                t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(v, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        ),
      );

  // ======== شريط التنقل ========
  Widget _navBar() {
    final tabs = [
      [0, 'نقطة البيع (الكاشير)', Icons.shopping_cart],
      [1, 'المخزون والمنتجات', Icons.inventory_2],
      [2, 'العملاء والديون', Icons.people],
      [4, 'الموردين والمشتريات', Icons.local_shipping],
      [5, 'المصروفات والخزينة', Icons.request_quote],
      [3, 'الأرباح والتقارير', Icons.bar_chart],
      [6, 'إعدادات', Icons.settings],
    ];
    return Container(
      color: kDark,
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: tabs.map((t) {
          final active = nav == t[0];
          return InkWell(
            onTap: () => setState(() {
              nav = t[0] as int;
              showCart = false;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
              decoration: BoxDecoration(
                color: active ? kGreen : const Color(0xFF243447),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: active ? kGreen : const Color(0xFF334B63), width: 1),
              ),
              child: Row(
                children: [
                  Icon(t[2] as IconData, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Text(t[1] as String,
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 13)),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _posBody() => LayoutBuilder(builder: (c, con) {
        final mobile = con.maxWidth < 900;
        if (mobile) {
          if (showCart) return _cartPanel(true);
          return Column(
            children: [
              Expanded(child: _productsArea(con.maxWidth, true)),
              _mobileBar(),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: _productsArea(con.maxWidth - 370, false)),
            Container(
              width: 370,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(right: BorderSide(color: kBorder, width: 1.2)),
              ),
              child: _cartPanel(false),
            ),
          ],
        );
      });

  Widget _mobileBar() => Container(
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: kBorder, width: 1.2)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text('الإجمالي: ${money(finalTotal)} ج.م',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: kTeal)),
            ),
            ElevatedButton.icon(
              onPressed: () => setState(() => showCart = true),
              icon: const Icon(Icons.shopping_basket),
              label: const Text('السلة والدفع', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              style: ElevatedButton.styleFrom(
                backgroundColor: kTeal,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
              ),
            ),
          ],
        ),
      );

  // ======== منطقة المنتجات (تم إصلاح البحث - الملاحظة 3) ========
  Widget _productsArea(double w, bool mobile) {
    final cols = w >= 1550 ? 7 : w >= 1300 ? 6 : w >= 1050 ? 5 : w >= 780 ? 4 : w >= 540 ? 3 : 2;
    final list = products
        .where((p) => (cat == 'الكل' || p['cat'] == cat) && (search.isEmpty || p['n'].toString().contains(search)))
        .toList();
    final narrow = w < 560;

    Widget searchField = TextField(
      controller: searchCtrl,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kDark),
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: 'ابحث عن صنف...',
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13, fontWeight: FontWeight.w600),
        prefixIcon: const Icon(Icons.search, color: kTeal, size: 22),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kTeal, width: 1.4),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kTeal, width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kTeal, width: 2),
        ),
      ),
      onChanged: (v) => setState(() => search = v.trim()),
      onSubmitted: (v) {
        final m = products.where((p) => p['n'].toString().contains(v.trim())).toList();
        if (m.isNotEmpty) {
          addToCart(m.first);
          searchCtrl.clear();
          setState(() => search = '');
        } else {
          snack('لم يتم العثور على صنف مطابق', err: true);
        }
      },
    );

    return Container(
      color: kBg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: narrow
                ? Column(
                    children: [
                      searchField,
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _addProductDialog(),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('إضافة صنف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kGreen,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 42),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _prevInvoices,
                              icon: const Icon(Icons.receipt_long, size: 18),
                              label: const Text('الفواتير السابقة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kDark2,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 42),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () => _addProductDialog(),
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('إضافة صنف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kGreen,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton.icon(
                        onPressed: _prevInvoices,
                        icon: const Icon(Icons.receipt_long, size: 20),
                        label: const Text('الفواتير السابقة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kDark2,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
          ),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: kBorder, width: 1.2)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                _chip('الكل'),
                _chip('دهانات وبويات'),
                _chip('لاكيهات ودهانات زيتية'),
                _chip('حدايد ومسامير ومنتجات'),
                _chip('أقفال وكوالين ومفصلات'),
                _chip('عدد وأدوات'),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.15,
              ),
              itemCount: list.length,
              itemBuilder: (c, i) => _productCard(list[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> p) {
    final st = p['s'] as int;
    final low = st <= 5;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => addToCart(p),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: low
                ? const [Color(0xFFFFF5F5), Color(0xFFFFE3E3)]
                : const [Colors.white, Color(0xFFEFF6FF)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          border: Border.all(
            color: low ? kRed.withOpacity(0.7) : const Color(0xFFB8D4E8),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: (low ? kRed : Colors.blueGrey).withOpacity(0.15),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF334B63),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(p['u'].toString(),
                        style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: low ? kRed : kGreenDark,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('متبقي $st',
                        style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  p['n'].toString(),
                  maxLines: 2,
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kDark, height: 1.25),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${money(p['p'] as int)} ج.م',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: kTeal)),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: kGreen.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.add_shopping_cart, size: 16, color: kGreenDark),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String t) {
    final active = cat == t;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => cat = t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: active ? kGreen : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: active ? kGreenDark : kBorder, width: 1.2),
          ),
          child: Text(
            '$t (${products.where((e) => t == "الكل" || e['cat'] == t).length})',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : kDark,
            ),
          ),
        ),
      ),
    );
  }

  // ======== السلة ========
  Widget _cartPanel(bool mobile) => Container(
        color: Colors.white,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                border: Border(bottom: BorderSide(color: kBorder, width: 1.2)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (mobile)
                    IconButton(
                      onPressed: () => setState(() => showCart = false),
                      icon: const Icon(Icons.arrow_back, color: kDark),
                    ),
                  const Text('سلة المبيعات والفاتورة',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: kDark)),
                  const Icon(Icons.shopping_basket, color: kTeal),
                ],
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.person_outline, size: 20, color: kTextGrey),
              title: Text('العميل: $customer',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: kDark)),
              trailing: const Icon(Icons.arrow_drop_down, size: 20, color: kTextGrey),
              onTap: _pickCustomer,
            ),
            const Divider(height: 1, thickness: 1.2, color: kBorder),
            Expanded(
              child: cart.isEmpty
                  ? const Center(
                      child: Text('السلة فارغة حالياً',
                          style: TextStyle(color: kTextGrey, fontSize: 14, fontWeight: FontWeight.w600)),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(8),
                      itemCount: cart.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, thickness: 1, color: kBorder),
                      itemBuilder: (c, i) {
                        final it = cart[i];
                        final lineTotal = (it['p'] as int) * (it['q'] as int);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(it['n'].toString(),
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: kDark)),
                                  ),
                                  InkWell(
                                    onTap: () => setState(() => cart.removeAt(i)),
                                    child: const Icon(Icons.delete_outline, color: kRed, size: 20),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      InkWell(
                                        onTap: () => setState(() => it['q'] = (it['q'] as int) + 1),
                                        child: const Icon(Icons.add_circle, color: kGreenDark, size: 22),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        child: Text('${it['q']}',
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: kDark)),
                                      ),
                                      InkWell(
                                        onTap: () => setState(() {
                                          if ((it['q'] as int) > 1) {
                                            it['q'] = (it['q'] as int) - 1;
                                          } else {
                                            cart.removeAt(i);
                                          }
                                        }),
                                        child: const Icon(Icons.remove_circle, color: kRed, size: 22),
                                      ),
                                    ],
                                  ),
                                  Text('${money(lineTotal)} ج.م',
                                      style: const TextStyle(fontWeight: FontWeight.w900, color: kTeal, fontSize: 14)),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                border: Border(top: BorderSide(color: kBorder, width: 1.2)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('المجموع الفرعي:', style: TextStyle(fontSize: 13, color: kTextGrey, fontWeight: FontWeight.w600)),
                      Text('${money(subTotal)} ج.م', style: const TextStyle(fontWeight: FontWeight.bold, color: kDark)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('خصم على الفاتورة:', style: TextStyle(fontSize: 13, color: kTextGrey, fontWeight: FontWeight.w600)),
                      InkWell(
                        onTap: _discountDialog,
                        child: Text(discount > 0 ? '-${money(discount)} ج.م' : '0 ج.م',
                            style: const TextStyle(color: kRed, fontWeight: FontWeight.w800, fontSize: 13)),
                      ),
                    ],
                  ),
                  const Divider(height: 14, thickness: 1.2, color: kBorder),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الإجمالي النهائي:',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: kDark)),
                      Text('${money(finalTotal)} ج.م',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: kTeal)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: cart.isEmpty ? null : _paymentDialog,
                      icon: const Icon(Icons.check_circle, size: 20),
                      label: Text('إتمام البيع والدفع ${money(finalTotal)} ج.م',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  void _discountDialog() {
    final c = TextEditingController(text: discount.toString());
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('خصم على الفاتورة', style: TextStyle(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'قيمة الخصم (ج.م)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () {
              setState(() => discount = parseIntSmart(c.text) ?? 0);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: kTeal),
            child: const Text('تطبيق', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _pickCustomer() {
    final n = TextEditingController();
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('اختيار العميل', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 320,
          height: 300,
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  itemCount: customers.length,
                  itemBuilder: (_, i) => ListTile(
                    leading: const Icon(Icons.person, color: kTeal),
                    title: Text(customers[i]['n'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(customers[i]['ph'].toString()),
                    onTap: () {
                      setState(() => customer = customers[i]['n']);
                      Navigator.pop(c);
                    },
                  ),
                ),
              ),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: n,
                      decoration: const InputDecoration(hintText: 'اسم عميل جديد'),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle, color: kGreen, size: 28),
                    onPressed: () async {
                      if (n.text.trim().isNotEmpty) {
                        setState(() {
                          customers.add({'n': n.text.trim(), 'ph': '', 'd': 0});
                          customer = n.text.trim();
                        });
                        try {
                          await _save();
                        } catch (_) {}
                        if (mounted) Navigator.pop(c);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ======== إضافة/تعديل صنف ========
  void _addProductDialog([int? idx]) {
    final old = idx != null ? products[idx] : null;
    final n = TextEditingController(text: old == null ? '' : old['n'].toString());
    final pr = TextEditingController(text: old == null ? '' : old['p'].toString());
    final co = TextEditingController(text: old == null ? '' : old['c'].toString());
    final st = TextEditingController(text: old == null ? '' : old['s'].toString());
    final un = TextEditingController(text: old == null ? 'بستلة' : old['u'].toString());
    String ccat = old == null ? 'دهانات وبويات' : old['cat'].toString();
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(idx == null ? 'إضافة صنف جديد' : 'تعديل الصنف',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: kDark)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: n, decoration: const InputDecoration(labelText: 'اسم الصنف')),
                const SizedBox(height: 8),
                TextField(controller: pr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر البيع')),
                const SizedBox(height: 8),
                TextField(controller: co, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر التكلفة')),
                const SizedBox(height: 8),
                TextField(controller: st, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية')),
                const SizedBox(height: 8),
                TextField(controller: un, decoration: const InputDecoration(labelText: 'الوحدة')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: ccat,
                  decoration: const InputDecoration(labelText: 'القسم'),
                  items: ['دهانات وبويات', 'لاكيهات ودهانات زيتية', 'حدايد ومسامير ومنتجات', 'أقفال وكوالين ومفصلات', 'عدد وأدوات']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => setD(() => ccat = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء', style: TextStyle(fontSize: 14))),
            ElevatedButton(
              onPressed: () async {
                final name = n.text.trim();
                if (name.isEmpty) return snack('اكتب اسم الصنف', err: true);
                final price = parseIntSmart(pr.text) ?? 0;
                final cost = parseIntSmart(co.text) ?? (price * 8 ~/ 10);
                final stock = parseIntSmart(st.text) ?? 0;
                final unit = un.text.trim().isEmpty ? 'قطعة' : un.text.trim();
                final item = {'n': name, 'p': price, 'c': cost, 's': stock, 'u': unit, 'cat': ccat};
                try {
                  setState(() {
                    if (idx == null) {
                      products.add(item);
                      cat = 'الكل';
                      search = '';
                      searchCtrl.clear();
                    } else {
                      products[idx] = item;
                    }
                  });
                  await _save();
                  if (mounted) {
                    Navigator.pop(c);
                    snack('تم حفظ الصنف (عدد الأصناف: ${products.length})');
                  }
                } catch (e) {
                  snack('فشل الحفظ: $e', err: true);
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: kGreen),
              child: const Text('حفظ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
  
  // ======== الفواتير السابقة (تم إصلاح التقطيع - الملاحظة 2) ========
  void _prevInvoices() {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('الفواتير السابقة (${invoices.length})',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 500,
          height: 400,
          child: invoices.isEmpty
              ? const Center(child: Text('لا توجد فواتير'))
              : ListView.separated(
                  itemCount: invoices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final inv = invoices[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.receipt_long, color: kTeal, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${inv['number']} - ${inv['customer']}',
                                  softWrap: true,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: kDark),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${inv['date']}  •  ${inv['method']}',
                            softWrap: true,
                            style: const TextStyle(fontSize: 12, color: kTextGrey, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${money(inv['total'] as int)} ج.م',
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: kTeal),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.print, color: kDark),
                                    onPressed: () => _printInvoice(inv),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Navigator.pop(c);
                                      _receiptModal(inv);
                                    },
                                    child: const Text('عرض', style: TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  void _paymentDialog() {
    String method = 'نقداً (كاش)';
    final paidCtrl = TextEditingController(text: finalTotal.toString());
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) {
          final paid = parseIntSmart(paidCtrl.text) ?? 0;
          final rem = paid - finalTotal;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: const Text('إتمام البيع والدفع', style: TextStyle(fontWeight: FontWeight.w900)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('المطلوب: ${money(finalTotal)} ج.م',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: kTeal)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: ['نقداً (كاش)', 'فيزا / شبكة', 'آجل']
                      .map((m) => ChoiceChip(
                            label: Text(m, style: const TextStyle(fontWeight: FontWeight.w700)),
                            selected: method == m,
                            selectedColor: kTeal,
                            labelStyle: TextStyle(color: method == m ? Colors.white : kDark, fontWeight: FontWeight.bold),
                            onSelected: (_) => setD(() => method = m),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: paidCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'المبلغ المدفوع'),
                  onChanged: (_) => setD(() {}),
                ),
                const SizedBox(height: 8),
                Text(rem >= 0 ? 'الباقي: ${money(rem)} ج.م' : 'آجل: ${money(-rem)} ج.م',
                    style: TextStyle(color: rem >= 0 ? Colors.blue.shade800 : kRed, fontWeight: FontWeight.w900, fontSize: 14)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(c);
                  await _completeSale(method, paid);
                },
                style: ElevatedButton.styleFrom(backgroundColor: kGreen),
                child: const Text('تأكيد وإصدار الفاتورة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _completeSale(String method, int paid) async {
    final saleTotal = finalTotal;
    int costTotal = 0;
    for (final it in cart) {
      final i = products.indexWhere((p) => p['n'] == it['n']);
      if (i >= 0) products[i]['s'] = ((products[i]['s'] as int) - (it['q'] as int)).clamp(0, 999999);
      costTotal += (it['c'] as int) * (it['q'] as int);
    }
    if (method == 'نقداً (كاش)') cash += saleTotal;
    if (method == 'آجل') {
      final ci = customers.indexWhere((e) => e['n'] == customer);
      if (ci >= 0) customers[ci]['d'] = (customers[ci]['d'] as int) + saleTotal;
    }
    final inv = {
      'number': 'INV-$counter',
      'date': DateTime.now().toString().substring(0, 16),
      'customer': customer,
      'items': cart.map((e) => {'n': e['n'], 'p': e['p'], 'c': e['c'], 'q': e['q']}).toList(),
      'total': saleTotal,
      'costTotal': costTotal,
      'paid': paid,
      'method': method,
    };
    invoices.insert(0, inv);
    counter++;
    setState(() {
      cart.clear();
      discount = 0;
      showCart = false;
    });
    try {
      await _save();
    } catch (_) {}
    if (mounted) _receiptModal(inv);
  }

  void _receiptModal(Map<String, dynamic> inv) {
    final items = inv['items'] as List;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('فاتورة ${inv['number']}', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('العميل: ${inv['customer']} | الدفع: ${inv['method']}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Divider(color: kBorder, thickness: 1.2),
              ...items.map((it) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text('${it['n']} × ${it['q']}', style: const TextStyle(fontSize: 13))),
                        Text('${money((it['p'] as int) * (it['q'] as int))} ج.م', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  )),
              const Divider(color: kBorder, thickness: 1.2),
              Text('الإجمالي: ${money(inv['total'] as int)} ج.م',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: kTeal)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إغلاق')),
          ElevatedButton.icon(
            onPressed: () => _printInvoice(inv),
            icon: const Icon(Icons.print),
            label: const Text('طباعة'),
            style: ElevatedButton.styleFrom(backgroundColor: kGreen),
          ),
        ],
      ),
    );
  }

  void _printInvoice(Map<String, dynamic> inv) {
    final html =
        '<html dir="rtl"><body><h3>$storeName</h3><p>${inv['number']} - ${inv['date']}</p><p>${inv['customer']} - ${inv['method']}</p><hr><p>الإجمالي: ${money(inv['total'] as int)} ج.م</p></body></html>';
    printer.printHtmlDoc(html);
    snack(kIsWeb ? 'تم تجهيز الفاتورة للطباعة' : 'الطباعة متاحة على المتصفح/الكمبيوتر');
  }

  // ======== شاشة المخزون والمنتجات (تم إصلاح التقطيع - الملاحظة 1) ========
  Widget _inventory() => Container(
        color: kBg,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Row(
              children: [
                Text('المخزون (${products.length})',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kDark)),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: () => _addProductDialog(),
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('إضافة صنف', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kGreen,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...products.asMap().entries.map((entry) {
              final i = entry.key;
              final p = entry.value;
              final st = p['s'] as int;
              final low = st <= 5;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: low ? kRed.withOpacity(0.5) : kBorder, width: 1.2),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 6,
                        offset: const Offset(0, 2)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (low ? kRed : kGreen).withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.inventory_2, color: low ? kRed : kGreenDark, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p['n'].toString(),
                                softWrap: true,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: kDark,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${p['cat']}  •  الوحدة: ${p['u']}  •  التكلفة: ${money(p['c'] as int)} ج.م',
                                softWrap: true,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, color: kTextGrey),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1, color: kBorder),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'المخزون: $st    |    السعر: ${money(p['p'] as int)} ج.م',
                            softWrap: true,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: low ? kRed : kDark,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit, color: kTeal, size: 22),
                              onPressed: () => _addProductDialog(i),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline, color: kRed, size: 22),
                              onPressed: () async {
                                setState(() => products.removeAt(i));
                                try {
                                  await _save();
                                } catch (_) {}
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      );

  Widget _clients() => Container(
        color: kBg,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: customers
              .map((cu) => Card(
                    elevation: 1,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(cu['n'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                      trailing: Text('عليه: ${money(cu['d'] as int)} ج.م',
                          style: TextStyle(
                              color: (cu['d'] as int) > 0 ? kRed : kGreenDark,
                              fontWeight: FontWeight.w900)),
                    ),
                  ))
              .toList(),
        ),
      );

  // ======== الموردين والمشتريات (تم تفعيلها - الملاحظة 4) ========
  Widget _purchases() {
    return Container(
      color: kBg,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              const Text('الموردين والمشتريات',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kDark)),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _addPurchaseDialog,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('شراء / إضافة بضاعة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (purchases.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 80),
              child: Center(
                child: Text('لا توجد مشتريات مسجلة بعد',
                    style: TextStyle(color: kTextGrey, fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            )
          else
            ...purchases.map((pur) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE0F2FE),
                      child: Icon(Icons.local_shipping, color: kTeal),
                    ),
                    title: Text(pur['product'].toString(),
                        softWrap: true,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    subtitle: Text(
                      'المورد: ${pur['supplier']}  •  الكمية: ${pur['qty']}  •  ${pur['date']}',
                      softWrap: true,
                      style: const TextStyle(fontSize: 12.5, color: kTextGrey),
                    ),
                    trailing: Text('${money(pur['total'] as int)} ج.م',
                        style: const TextStyle(fontWeight: FontWeight.w900, color: kRed, fontSize: 14)),
                  ),
                )),
        ],
      ),
    );
  }

  void _addPurchaseDialog() {
    final sup = TextEditingController();
    final qty = TextEditingController(text: '1');
    final unitCost = TextEditingController();
    String selectedProduct = products.isNotEmpty ? products.first['n'].toString() : '';

    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('إضافة مشتريات / بضاعة جديدة', style: TextStyle(fontWeight: FontWeight.w900)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: sup,
                  decoration: const InputDecoration(labelText: 'اسم المورد'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selectedProduct,
                  decoration: const InputDecoration(labelText: 'اختر الصنف المشترى'),
                  items: products
                      .map((p) => DropdownMenuItem(
                            value: p['n'].toString(),
                            child: Text(p['n'].toString(), overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setD(() => selectedProduct = v!),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: qty,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الكمية المشتراة'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: unitCost,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'سعر التكلفة للوحدة'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final supplier = sup.text.trim().isEmpty ? 'مورد عام' : sup.text.trim();
                final q = parseIntSmart(qty.text) ?? 1;
                final cost = parseIntSmart(unitCost.text) ?? 0;
                if (q <= 0) return snack('أدخل كمية صحيحة', err: true);
                final total = q * cost;
                final nowStr = DateTime.now().toString().substring(0, 16);

                setState(() {
                  purchases.insert(0, {
                    'supplier': supplier,
                    'product': selectedProduct,
                    'qty': q,
                    'unitCost': cost,
                    'total': total,
                    'date': nowStr,
                  });
                  final idx = products.indexWhere((e) => e['n'].toString() == selectedProduct);
                  if (idx >= 0) {
                    products[idx]['s'] = (products[idx]['s'] as int) + q;
                    if (cost > 0) products[idx]['c'] = cost;
                  }
                  if (total > 0) {
                    cash = (cash - total).clamp(0, 999999999);
                  }
                });
                try {
                  await _save();
                } catch (_) {}
                if (mounted) {
                  Navigator.pop(c);
                  snack('تم تسجيل المشتريات وتحديث المخزون');
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: kGreen),
              child: const Text('حفظ المشتريات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _expenses() => Container(
        color: kBg,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            ElevatedButton.icon(
              onPressed: () {
                final d = TextEditingController();
                final a = TextEditingController();
                showDialog(
                  context: context,
                  builder: (c) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    title: const Text('إضافة مصروف', style: TextStyle(fontWeight: FontWeight.w900)),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: d, decoration: const InputDecoration(labelText: 'البيان')),
                        const SizedBox(height: 8),
                        TextField(
                            controller: a,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'المبلغ')),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
                      ElevatedButton(
                        onPressed: () async {
                          final val = parseIntSmart(a.text) ?? 0;
                          if (val > 0) {
                            setState(() {
                              expenses.insert(0, {
                                'desc': d.text,
                                'amount': val,
                                'date': DateTime.now().toString().substring(0, 16)
                              });
                              cash = (cash - val).clamp(0, 999999999);
                            });
                            try {
                              await _save();
                            } catch (_) {}
                          }
                          if (mounted) Navigator.pop(c);
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: kGreen),
                        child: const Text('حفظ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('إضافة مصروف', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(backgroundColor: kRed, foregroundColor: Colors.white),
            ),
            const SizedBox(height: 10),
            ...expenses.map((e) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.money_off, color: kRed),
                    title: Text(e['desc'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(e['date'].toString()),
                    trailing: Text('${money(e['amount'] as int)} ج.م',
                        style: const TextStyle(color: kRed, fontWeight: FontWeight.w900)),
                  ),
                )),
          ],
        ),
      );

  Widget _reports() => Container(
        color: kBg,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _reportRow('بضاعة جملة', '${money(wholesale)} ج.م', kPurple),
            _reportRow('بضاعة قطاعي', '${money(retail)} ج.م', kOrange),
            _reportRow('كاش الدرج', '${money(cash)} ج.م', kTeal),
            _reportRow('عدد الفواتير', '${invoices.length}', kDark),
          ],
        ),
      );

  Widget _reportRow(String t, String v, Color c) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kDark)),
              Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: c)),
            ],
          ),
        ),
      );

  Widget _settings() {
    final n = TextEditingController(text: storeName);
    final ph = TextEditingController(text: storePhone);
    final ad = TextEditingController(text: storeAddr);
    final su = TextEditingController(text: syncUrl);
    return Container(
      color: kBg,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text('إعدادات المحل والمزامنة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kDark)),
          const SizedBox(height: 10),
          TextField(controller: n, decoration: const InputDecoration(labelText: 'اسم المحل')),
          const SizedBox(height: 8),
          TextField(controller: ph, decoration: const InputDecoration(labelText: 'التليفون')),
          const SizedBox(height: 8),
          TextField(controller: ad, decoration: const InputDecoration(labelText: 'العنوان')),
          const SizedBox(height: 14),
          const Text('المزامنة اللحظية بين الأجهزة (Firebase Realtime DB URL):',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kDark)),
          const SizedBox(height: 6),
          TextField(
            controller: su,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              hintText: 'https://your-project.firebaseio.com',
              helperText: 'ضع نفس الرابط على موبايل صاحب المحل والمحاسب',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              setState(() {
                storeName = n.text.trim();
                storePhone = ph.text.trim();
                storeAddr = ad.text.trim();
                syncUrl = su.text.trim();
              });
              final pref = await SharedPreferences.getInstance();
              await pref.setString(kSyncUrlKey, syncUrl);
              try {
                await _save();
              } catch (_) {}
              _startSync();
              snack('تم حفظ الإعدادات وتفعيل المزامنة');
            },
            icon: const Icon(Icons.save),
            label: const Text('حفظ الإعدادات', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: kGreen,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
            ),
          ),
        ],
      ),
    );
  }
}
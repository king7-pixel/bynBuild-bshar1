
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const green = Color(0xFF123D32);
const deepGreen = Color(0xFF092A23);
const gold = Color(0xFFC9A45C);
const paper = Color(0xFFFFF9EA);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BsharQuranApp());
}

class BsharQuranApp extends StatelessWidget {
  const BsharQuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'القرآن الكريم',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF2EBDD),
        colorScheme: ColorScheme.fromSeed(seedColor: green),
      ),
      home: const QuranReader(),
    );
  }
}

class QuranReader extends StatefulWidget {
  const QuranReader({super.key});

  @override
  State<QuranReader> createState() => _QuranReaderState();
}

class _QuranReaderState extends State<QuranReader> {
  final PageController _pages = PageController();
  final Map<int, List<dynamic>> _cache = {};
  int _page = 1;
  int _savedPage = 0;
  bool _loading = true;
  String? _error;
  double _fontSize = 25;
  List<dynamic> _surahs = [];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final last = (prefs.getInt('lastPage') ?? 1).clamp(1, 604);
    final saved = (prefs.getInt('savedPage') ?? 0).clamp(0, 604);
    if (!mounted) return;
    setState(() {
      _page = last;
      _savedPage = saved;
    });
    await _loadPage(last);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pages.hasClients) _pages.jumpToPage(last - 1);
    });
    _loadSurahs();
  }

  Future<void> _loadSurahs() async {
    try {
      final response = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => _surahs = body['data'] as List<dynamic>);
    } catch (_) {
      // Surah list is optional; page reading remains available.
    }
  }

  Future<void> _loadPage(int number) async {
    final target = number.clamp(1, 604);
    if (_cache.containsKey(target)) {
      if (!mounted) return;
      setState(() {
        _page = target;
        _loading = false;
        _error = null;
      });
      await _saveLastPage();
      return;
    }
    setState(() {
      _page = target;
      _loading = true;
      _error = null;
    });
    try {
      final response = await http
          .get(Uri.parse(
              'https://api.alquran.cloud/v1/page/$target/quran-uthmani'))
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        throw Exception('Server error');
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as Map<String, dynamic>;
      final ayahs = data['ayahs'] as List<dynamic>;
      if (ayahs.isEmpty) throw Exception('Empty page');
      _cache[target] = ayahs;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
      await _saveLastPage();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل الصفحة. تحقق من الإنترنت ثم اضغط إعادة المحاولة.';
      });
    }
  }

  Future<void> _saveLastPage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastPage', _page);
  }

  Future<void> _toggleBookmark() async {
    final next = _savedPage == _page ? 0 : _page;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('savedPage', next);
    if (!mounted) return;
    setState(() => _savedPage = next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(next == 0 ? 'تم حذف العلامة المرجعية' : 'تم حفظ موضع القراءة'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _goToPage(int value) async {
    final target = value.clamp(1, 604);
    if (_pages.hasClients) {
      await _pages.animateToPage(
        target - 1,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    }
    await _loadPage(target);
  }

  String _surahName(List<dynamic> ayahs) {
    if (ayahs.isEmpty) return '';
    final names = <String>{};
    for (final ayah in ayahs) {
      names.add(ayah['surah']['name'] as String? ?? '');
    }
    return names.join(' • ');
  }

  void _showSurahPicker() {
    if (_surahs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('قائمة السور لم تُحمّل بعد، تحقق من الإنترنت.')),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * .78,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('اختر السورة',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: _surahs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final s = _surahs[index] as Map<String, dynamic>;
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          child: Text('${s['number']}'),
                        ),
                        title: Text(s['name'] as String,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${s['englishName']} • ${s['numberOfAyahs']} آية'),
                        onTap: () {
                          Navigator.pop(context);
                          _openSurah(s);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openSurah(Map<String, dynamic> surah) async {
    try {
      final number = surah['number'] as int;
      final response = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah/$number'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception();
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final firstAyah = (data['ayahs'] as List).first as Map<String, dynamic>;
      await _goToPage(firstAyah['page'] as int);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح السورة. تحقق من الاتصال.')),
      );
    }
  }

  void _showPageJump() {
    final controller = TextEditingController(text: '$_page');
    showDialog<void>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الانتقال إلى صفحة'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              hintText: 'من 1 إلى 604',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(controller.text);
                Navigator.pop(context);
                if (value != null && value >= 1 && value <= 604) {
                  _goToPage(value);
                } else {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(content: Text('أدخل رقم صفحة صحيحاً من 1 إلى 604')),
                  );
                }
              },
              child: const Text('انتقال'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentAyahs = _cache[_page] ?? const <dynamic>[];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: deepGreen,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: const Column(
            children: [
              Text('القرآن الكريم',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Text('تطوير وبرمجة BSHAR',
                  style: TextStyle(fontSize: 11, color: gold)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'السور',
              onPressed: _showSurahPicker,
              icon: const Icon(Icons.menu_book_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: green,
              child: Row(
                children: [
                  const Icon(Icons.auto_stories, color: gold, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      currentAyahs.isEmpty ? 'مصحف المدينة • 604 صفحة' : _surahName(currentAyahs),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text('$_page / 604',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: green),
                          SizedBox(height: 14),
                          Text('جارٍ تجهيز صفحة المصحف...'),
                        ],
                      ),
                    )
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.wifi_off_rounded, size: 48, color: green),
                                const SizedBox(height: 12),
                                Text(_error!, textAlign: TextAlign.center),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  onPressed: () => _loadPage(_page),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : PageView.builder(
                          controller: _pages,
                          itemCount: 604,
                          onPageChanged: (index) => _loadPage(index + 1),
                          itemBuilder: (context, index) {
                            final pageNumber = index + 1;
                            final ayahs = _cache[pageNumber];
                            if (ayahs == null) {
                              if (pageNumber == _page) {
                                return const Center(child: CircularProgressIndicator());
                              }
                              return Center(
                                child: TextButton(
                                  onPressed: () => _loadPage(pageNumber),
                                  child: const Text('اضغط لتحميل الصفحة'),
                                ),
                              );
                            }
                            return _QuranPage(
                              page: pageNumber,
                              ayahs: ayahs,
                              fontSize: _fontSize,
                            );
                          },
                        ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8)],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'الصفحة السابقة',
                      onPressed: _page > 1 ? () => _goToPage(_page - 1) : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Expanded(
                      child: Slider(
                        value: _page.toDouble(),
                        min: 1,
                        max: 604,
                        divisions: 603,
                        activeColor: green,
                        onChanged: (value) => _goToPage(value.round()),
                      ),
                    ),
                    IconButton(
                      tooltip: 'الصفحة التالية',
                      onPressed: _page < 604 ? () => _goToPage(_page + 1) : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'حفظ موضع القراءة',
                      onPressed: _toggleBookmark,
                      icon: Icon(
                        _savedPage == _page ? Icons.bookmark : Icons.bookmark_border,
                        color: _savedPage == _page ? gold : green,
                      ),
                    ),
                    PopupMenuButton<double>(
                      tooltip: 'حجم الخط',
                      icon: const Icon(Icons.text_fields, color: green),
                      onSelected: (value) => setState(() => _fontSize = value),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 21, child: Text('خط صغير')),
                        PopupMenuItem(value: 25, child: Text('خط متوسط')),
                        PopupMenuItem(value: 29, child: Text('خط كبير')),
                        PopupMenuItem(value: 33, child: Text('خط أكبر')),
                      ],
                    ),
                    IconButton(
                      tooltip: 'رقم الصفحة',
                      onPressed: _showPageJump,
                      icon: const Icon(Icons.find_in_page_outlined, color: green),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuranPage extends StatelessWidget {
  final int page;
  final List<dynamic> ayahs;
  final double fontSize;

  const _QuranPage({
    required this.page,
    required this.ayahs,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final firstSurah = ayahs.first['surah'] as Map<String, dynamic>;
    final surahNumber = firstSurah['number'] as int;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 12),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withValues(alpha: .8), width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x18000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: gold.withValues(alpha: .7)),
              ),
            ),
            child: Text(
              firstSurah['name'] as String,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: green,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Text.rich(
                TextSpan(
                  children: [
                    for (final ayah in ayahs) ...[
                      TextSpan(
                        text: '${ayah['text']} ',
                        style: TextStyle(
                          fontSize: fontSize,
                          height: 2.05,
                          color: const Color(0xFF25221C),
                          fontFamily: 'serif',
                        ),
                      ),
                      TextSpan(
                        text: '۞${_arabicNumber(ayah['numberInSurah'] as int)} ',
                        style: TextStyle(
                          fontSize: fontSize * .75,
                          height: 2.0,
                          color: green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Divider(color: gold.withValues(alpha: .8))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '﴿ ${_arabicNumber(page)} ﴾',
                  style: const TextStyle(color: green, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(child: Divider(color: gold.withValues(alpha: .8))),
            ],
          ),
        ],
      ),
    );
  }

  String _arabicNumber(int number) {
    const digits = '٠١٢٣٤٥٦٧٨٩';
    return number.toString().split('').map((c) => digits[int.parse(c)]).join();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'twin_view.dart';

String get defaultApiBaseUrl {
  const configured = String.fromEnvironment('NEUROTWIN_API_URL');
  if (configured.isNotEmpty) return configured;
  if (kIsWeb && Uri.base.hasAuthority) return Uri.base.origin;
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

void main() => runApp(const NeuroTwinApp());

class NeuroTwinApp extends StatelessWidget {
  const NeuroTwinApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryTeal = Color(0xFF0F766E);
    const deepTeal = Color(0xFF0B6E68);
    const accentSky = Color(0xFF0284C7);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'NeuroTwin v2 – التوأم الرقمي للتأهيل',
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'NotoSansArabic',
        fontFamilyFallback: const ['NotoSans'],
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryTeal,
          primary: deepTeal,
          secondary: accentSky,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFF3F6F9),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE2E8F0), width: 1.1),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD5DCE4)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFD5DCE4)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: deepTeal, width: 1.8),
          ),
        ),
      ),
      home: const NeuroTwinDashboard(),
    );
  }
}

class NeuroTwinDashboard extends StatefulWidget {
  const NeuroTwinDashboard({super.key});

  @override
  State<NeuroTwinDashboard> createState() => _NeuroTwinDashboardState();
}

class _NeuroTwinDashboardState extends State<NeuroTwinDashboard>
    with SingleTickerProviderStateMixin {
  final patientController = TextEditingController(
    text: 'DEMO-${math.Random.secure().nextInt(1 << 30).toRadixString(36)}',
  );
  final nameController = TextEditingController();
  final keyController = TextEditingController();
  final twinCardKey = GlobalKey();
  int _historyRequest = 0;
  String? historyError;
  late final TextEditingController apiController;
  final picker = ImagePicker();

  bool consent = false;
  bool busy = false;
  bool connected = false;
  bool isErrorStatus = false;
  String exerciseId = 'arm_raise';
  XFile? video;
  int? videoSizeBytes;

  List<Map<String, dynamic>> exercises = [];
  List<Map<String, dynamic>> history = [];
  Map<String, dynamic>? result;
  String status = 'جارٍ التحقق من اتصال الخادم…';

  // 3D Digital Twin Controls
  double yaw = 0.25;
  double pitch = 0.08;
  bool isPlaying3D = true;
  bool showPatientReplay = false;
  double manualProgress = 0.0;
  late final AnimationController _avatarAnim;

  String get baseUrl =>
      apiController.text.trim().replaceAll(RegExp(r'/+$'), '');

  static const List<Map<String, dynamic>> _fallbackExercises = [
    {
      'id': 'arm_raise',
      'name': 'رفع الذراع الجانبي',
      'target_reps': 5,
      'duration': '30–60 ثانية',
      'description':
          'ارفع ذراعك ببطء جانبيًا إلى مستوى الكتف أو أعلى ثم أعدها باسترخاء.',
      'steps': [
        'قف أو اجلس باستقامة مع إظهار الذراع والجذع كاملاً.',
        'ارفع الذراع جانبيًا بهدوء لمدة ثانيتين حتى مستوى الكتف.',
        'أنزل الذراع بتحكم وكرر التمرين بالوتيرة نفسها.',
      ],
    },
    {
      'id': 'shoulder_flexion',
      'name': 'رفع الذراع للأمام',
      'target_reps': 5,
      'duration': '30–60 ثانية',
      'description': 'ارفع الذراع ممدودة للأمام ببطء لتعزيز مرونة مفصل الكتف.',
      'steps': [
        'ابدأ والذراع مسترخية بجانب الجسم.',
        'ارفع الذراع مستقيمة للأمام بمحاذاة الصدر.',
        'أعد الذراع ببطء إلى وضع البداية.',
      ],
    },
    {
      'id': 'elbow_flexion',
      'name': 'ثني وبسط المرفق',
      'target_reps': 6,
      'duration': '30–45 ثانية',
      'description':
          'ثني الساعد للأعلى ثم فرده كاملاً لتحسين التحكم الحركي وتقليل التيبس.',
      'steps': [
        'ثبّت الكوع بالقرب من الجذع.',
        'اثنِ الساعد للأعلى باتجاه الكتف ثم فرده بهدوء.',
        'حافظ على سرعة منتظمة دون تأرجح.',
      ],
    },
  ];

  @override
  void initState() {
    super.initState();
    apiController = TextEditingController(text: defaultApiBaseUrl);
    _avatarAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    if (!kIsWeb) _avatarAnim.repeat(reverse: true);

    loadExercises();
  }

  @override
  void dispose() {
    _avatarAnim.dispose();
    patientController.dispose();
    nameController.dispose();
    keyController.dispose();
    apiController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get availableExercises =>
      exercises.isNotEmpty ? exercises : _fallbackExercises;

  Map<String, dynamic> get selectedExercise {
    for (final item in availableExercises) {
      if (item['id']?.toString() == exerciseId) return item;
    }
    return availableExercises.first;
  }

  List<String> _extractSteps(Map<String, dynamic> ex) {
    final s = ex['steps'];
    if (s is List && s.isNotEmpty) return s.map((e) => e.toString()).toList();
    final ins = ex['instructions']?.toString().trim();
    if (ins != null && ins.isNotEmpty) return [ins];
    final desc = ex['description']?.toString().trim();
    if (desc != null && desc.isNotEmpty) return [desc];
    return const ['أظهر الجذع والذراع كاملين بإضاءة واضحة.'];
  }

  Map<String, dynamic>? get videoMotion {
    final motion = result?['motion'];
    return motion is Map<String, dynamic> &&
            ['observed_video', 'synthetic_video'].contains(motion['source'])
        ? motion
        : null;
  }

  bool get isSyntheticResult => videoMotion?['source'] == 'synthetic_video';

  static final _profileId = RegExp(r'^[A-Za-z0-9_-]{3,64}$');
  static final _accessKey = RegExp(r'^[A-Za-z0-9_-]{43,90}$');

  Map<String, String> _auth(String key) => {'Authorization': 'Bearer $key'};

  void _clearProfileData() {
    _historyRequest++;
    result = null;
    history = [];
    historyError = null;
    showPatientReplay = false;
  }

  Future<void> loadExercises() async {
    final server = baseUrl;
    try {
      final r = await http
          .get(Uri.parse('$server/exercises'))
          .timeout(const Duration(seconds: 6));
      if (!mounted || server != baseUrl) return;
      if (r.statusCode == 200) {
        final decoded = jsonDecode(r.body);
        if (decoded is List) {
          setState(() {
            exercises = decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            connected = true;
            isErrorStatus = false;
            status = 'الخادم متصل وجاهز لتحليل الفيديو.';
          });
          return;
        }
      }
      setState(() {
        connected = false;
        isErrorStatus = true;
        status = 'استجاب الخادم برمز (${r.statusCode}).';
      });
    } catch (_) {
      if (!mounted || server != baseUrl) return;
      setState(() {
        connected = false;
        isErrorStatus = true;
        status = 'تعذر الاتصال بالخادم ($baseUrl). تأكد من تشغيل uvicorn.';
      });
    }
  }

  Future<void> loadHistory() async {
    final pid = patientController.text.trim(), key = keyController.text.trim();
    final server = baseUrl;
    final request = ++_historyRequest;
    if (!_profileId.hasMatch(pid) || !_accessKey.hasMatch(key)) return;
    try {
      final response = await http
          .get(Uri.parse('$server/patients/$pid/sessions'), headers: _auth(key))
          .timeout(const Duration(seconds: 8));
      if (!mounted || request != _historyRequest) return;
      if (response.statusCode != 200) {
        throw Exception(_extractError(response.body));
      }
      final data = jsonDecode(response.body) as List;
      setState(() {
        history = data.cast<Map<String, dynamic>>();
        historyError = null;
      });
    } catch (error) {
      if (!mounted || request != _historyRequest) return;
      setState(() {
        history = [];
        historyError = error is TimeoutException
            ? 'انتهت مهلة تحميل السجل.'
            : 'تعذر تحميل السجل. تحقق من مفتاح هذا الملف والاتصال.';
      });
    }
  }

  Future<void> pickVideo(ImageSource source) async {
    try {
      final picked = await picker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 1),
      );
      if (picked == null) return;
      final bytes = await picked.length();
      if (bytes < 1024 ||
          bytes > 80 * 1024 * 1024 ||
          !RegExp(
            r"\.(mp4|mov|avi)$",
            caseSensitive: false,
          ).hasMatch(picked.name)) {
        throw const FormatException(
          'اختر MP4 أو MOV أو AVI بحجم بين 1 كيلوبايت و80 ميبيبايت.',
        );
      }
      if (!mounted) return;
      setState(() {
        video = picked;
        videoSizeBytes = bytes;
        isErrorStatus = false;
        status =
            'تم تجهيز الفيديو (${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB) وجاهز للتحليل.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        video = null;
        videoSizeBytes = null;
        isErrorStatus = true;
        status = error is FormatException
            ? error.message
            : 'تعذر قراءة ملف الفيديو المختار.';
      });
    }
  }

  Future<void> analyze() async {
    final selected = video;
    final size = videoSizeBytes;
    final pid = patientController.text.trim();
    final server = baseUrl, exercise = exerciseId;
    final enteredKey = keyController.text.trim();
    String? validation;
    if (!consent) {
      validation = 'يرجى تأكيد الموافقة على معالجة الفيديو أولًا.';
    } else if (selected == null || size == null) {
      validation = 'اختر فيديو صالحًا للتمرين.';
    } else if (!_profileId.hasMatch(pid)) {
      validation = 'استخدم معرّفًا من 3 إلى 64 رمزًا إنجليزيًا أو رقمًا.';
    } else if (enteredKey.isNotEmpty && !_accessKey.hasMatch(enteredKey)) {
      validation = 'تحقق من صيغة مفتاح الوصول.';
    }
    if (validation != null) {
      setState(() {
        isErrorStatus = true;
        status = validation!;
      });
      return;
    }
    final random = math.Random.secure();
    final key = enteredKey.isNotEmpty
        ? enteredKey
        : base64Url
              .encode(List.generate(32, (_) => random.nextInt(256)))
              .replaceAll('=', '');
    setState(() {
      busy = true;
      result = null;
      showPatientReplay = false;
      isErrorStatus = false;
      status = 'جارٍ استخراج نقاط الجسم وحساب المؤشرات…';
    });
    final client = http.Client();
    try {
      final response = await client
          .post(
            Uri.parse('$server/patients'),
            headers: {..._auth(key), 'Content-Type': 'application/json'},
            body: jsonEncode({
              'patient_id': pid,
              if (nameController.text.trim().isNotEmpty)
                'display_name': nameController.text.trim(),
              'consent': true,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode >= 300) {
        throw Exception(_extractError(response.body));
      }
      if (!mounted) return;
      keyController.text = key;

      final request =
          http.MultipartRequest('POST', Uri.parse('$server/analyze'))
            ..headers.addAll(_auth(key))
            ..fields.addAll({
              'patient_id': pid,
              'exercise_id': exercise,
              'consent': 'true',
            })
            ..files.add(
              http.MultipartFile(
                'video',
                selected!.openRead(),
                size!,
                filename: selected.name,
              ),
            );
      final resultResponse = await client
          .send(request)
          .timeout(const Duration(minutes: 2));
      final body = await resultResponse.stream.bytesToString().timeout(
        const Duration(seconds: 10),
      );
      if (resultResponse.statusCode >= 300) {
        throw Exception(_extractError(body));
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        result = data;
        connected = true;
        isErrorStatus = false;
        showPatientReplay = videoMotion != null;
        status =
            'حُفظت مؤشرات الجلسة. يمكنك مراجعة الحركة المرصودة والرسم الزمني.';
      });
      await loadHistory();
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status = 'انتهت مهلة الاستجابة. حدّث السجل للتحقق من حالة الجلسة.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  String _extractError(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is Map && data['detail'] is String) {
        return data['detail'] as String;
      }
    } catch (_) {}
    return 'تعذر إكمال الطلب. تحقق من البيانات والاتصال بالخادم.';
  }

  void runInstantDemo() {
    setState(() => showPatientReplay = false);
    _scrollToViewer();
  }

  void _scrollToViewer() {
    final context = twinCardKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  Future<void> analyzeDemoVideo() async {
    if (busy) return;
    final server = baseUrl;
    setState(() {
      busy = true;
      result = null;
      showPatientReplay = false;
      isErrorStatus = false;
      status = 'جارٍ تحليل فيديو اصطناعي عبر MediaPipe…';
    });
    final client = http.Client();
    try {
      final response = await client
          .post(Uri.parse('$server/demo/analyze'))
          .timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (response.statusCode != 200) {
        throw Exception(_extractError(response.body));
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      setState(() {
        result = data;
        showPatientReplay = true;
        status = 'اكتمل تحليل الفيديو الاصطناعي. بقيت نتائجه خارج سجل الجلسات.';
      });
      _scrollToViewer();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status = error is TimeoutException
            ? 'استغرق تحليل المقطع التجريبي وقتًا طويلًا.'
            : error.toString().replaceFirst('Exception: ', '');
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(status)));
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  void _togglePlay3D() {
    setState(() {
      isPlaying3D = !isPlaying3D;
      if (isPlaying3D) {
        _avatarAnim.repeat(reverse: true);
      } else {
        manualProgress = _avatarAnim.value;
        _avatarAnim.stop();
      }
    });
  }

  Future<void> shareTherapistReport() async {
    final pid = patientController.text.trim(), key = keyController.text.trim();
    final server = baseUrl;
    if (!consent || !_profileId.hasMatch(pid) || !_accessKey.hasMatch(key)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('فعّل الموافقة وأدخل مفتاح الملف لعرض التقرير.'),
        ),
      );
      return;
    }
    String reportText;
    try {
      final response = await http
          .get(
            Uri.parse('$server/patients/$pid/therapist-report'),
            headers: _auth(key),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw Exception(_extractError(response.body));
      }
      reportText =
          (jsonDecode(response.body) as Map<String, dynamic>)['shareable_text']
              as String;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر عرض التقرير. تحقق من المفتاح والاتصال.'),
        ),
      );
      return;
    }
    if (!mounted ||
        pid != patientController.text.trim() ||
        key != keyController.text.trim() ||
        server != baseUrl ||
        !consent) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تقرير متابعة الأخصائي'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(child: SelectableText(reportText)),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: reportText));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('تم نسخ التقرير.')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('نسخ التقرير'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  void _openServerDialog() {
    var draftUrl = baseUrl;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('إعداد اتصال الخادم (API)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'في نسخة العرض، يستخدم التطبيق عنوان الصفحة نفسها.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: draftUrl,
              onChanged: (value) => draftUrl = value.trim(),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'عنوان الخادم'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final uri = Uri.tryParse(draftUrl);
              if (uri == null ||
                  !['http', 'https'].contains(uri.scheme) ||
                  uri.host.isEmpty ||
                  uri.userInfo.isNotEmpty ||
                  (uri.path.isNotEmpty && uri.path != '/') ||
                  uri.hasQuery ||
                  uri.hasFragment) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('أدخل عنوان HTTP أو HTTPS للخادم.'),
                  ),
                );
                return;
              }
              Navigator.pop(ctx);
              if (uri.origin == baseUrl) return;
              setState(() {
                apiController.text = uri.origin;
                keyController.clear();
                _clearProfileData();
              });
              loadExercises();
            },
            child: const Text('حفظ واتصال'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _buildNavbar(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 980;
                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 32 : 16,
                    vertical: 20,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1240),
                      child: Column(
                        children: [
                          _buildHeroBanner(isWide),
                          const SizedBox(height: 20),
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    children: [
                                      _buildInputCard(),
                                      const SizedBox(height: 16),
                                      _buildExerciseCard(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 6,
                                  child: Column(
                                    children: [
                                      _build3DAvatarTwinCard(),
                                      const SizedBox(height: 16),
                                      _buildResultsPanel(),
                                      const SizedBox(height: 16),
                                      _buildHistoryCard(),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else
                            Column(
                              children: [
                                _buildInputCard(),
                                const SizedBox(height: 16),
                                _buildExerciseCard(),
                                const SizedBox(height: 16),
                                _build3DAvatarTwinCard(),
                                const SizedBox(height: 16),
                                _buildResultsPanel(),
                                const SizedBox(height: 16),
                                _buildHistoryCard(),
                              ],
                            ),
                          const SizedBox(height: 20),
                          const Text(
                            'منصة NeuroTwin v2 • شِراع 2026 (الأسبوع التنفيذي) • فريق Zerox',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavbar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 680;
              return SizedBox(
                width: constraints.maxWidth,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 10,
                  spacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: const Color(0xFF12665F),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.view_in_ar_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'NeuroTwin',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                  height: 1.12,
                                ),
                              ),
                              if (!compact)
                                const Text(
                                  'رفيق الحركة · فريق Zerox',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        InkWell(
                          onTap: loadExercises,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: connected
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: connected
                                    ? const Color(0xFFA7F3D0)
                                    : const Color(0xFFFDE68A),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 9,
                                  color: connected
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  connected ? 'API متصل' : 'إعادة الاتصال',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: connected
                                        ? const Color(0xFF065F46)
                                        : const Color(0xFF92400E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (compact)
                          IconButton(
                            tooltip: 'تقرير الأخصائي',
                            onPressed: shareTherapistReport,
                            icon: const Icon(
                              Icons.assignment_outlined,
                              size: 20,
                            ),
                          )
                        else
                          FilledButton.tonalIcon(
                            onPressed: shareTherapistReport,
                            icon: const Icon(
                              Icons.assignment_outlined,
                              size: 18,
                            ),
                            label: const Text('تقرير الأخصائي'),
                          ),
                        IconButton(
                          tooltip: 'إعدادات الخادم',
                          onPressed: busy ? null : _openServerDialog,
                          icon: const Icon(Icons.tune_rounded),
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

  Widget _buildHeroBanner(bool isWide) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isWide ? 22 : 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F3D3E), Color(0xFF0B6E68)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B6E68).withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 14,
        spacing: 16,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'متابعة الحركة بين جلسات التأهيل',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'حلّل فيديو التمرين باستخدام MediaPipe Pose، وراجع المؤشرات مع عرض تقريبي لحركة الذراعين. يُحذف الفيديو بعد المعالجة.',
                  style: TextStyle(
                    color: Color(0xFFCCFBF1),
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : analyzeDemoVideo,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFA6F2DF),
                  foregroundColor: const Color(0xFF133A36),
                ),
                icon: const Icon(Icons.smart_display_outlined, size: 19),
                label: Text(busy ? 'التحليل جارٍ…' : 'حلّل فيديو اصطناعيًا'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : runInstantDemo,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('شاهد تمرينًا توضيحيًا'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.person_pin_rounded, color: Color(0xFF0B6E68)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'الملف التجريبي والموافقة',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: patientController,
                    textDirection: TextDirection.ltr,
                    enabled: !busy,
                    onChanged: (_) => setState(() {
                      keyController.clear();
                      _clearProfileData();
                    }),
                    decoration: const InputDecoration(
                      labelText: 'معرّف المريض',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: nameController,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'اسم تجريبي اختياري',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyController,
              enabled: !busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(_clearProfileData),
              onSubmitted: (_) => loadHistory(),
              decoration: InputDecoration(
                labelText: 'مفتاح الوصول للملف',
                helperText:
                    'يُنشأ عند تسجيل ملف جديد. احتفظ به لاستعادة السجل.',
                helperMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: 'نسخ مفتاح الوصول',
                  onPressed: keyController.text.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: keyController.text),
                          );
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'تم نسخ مفتاح الملف. احتفظ به بسرية.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: consent
                    ? const Color(0xFFF0FDFA)
                    : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: consent
                      ? const Color(0xFF99F6E4)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: CheckboxListTile(
                value: consent,
                activeColor: const Color(0xFF0B6E68),
                onChanged: busy
                    ? null
                    : (v) => setState(() => consent = v ?? false),
                title: const Text(
                  'أوافق على معالجة فيديو التمرين وحفظ المؤشرات. يُحذف الفيديو بعد التحليل.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseCard() {
    final ex = selectedExercise;
    final steps = _extractSteps(ex);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.fitness_center_rounded, color: Color(0xFF0B6E68)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'التمرين والفيديو',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: availableExercises.map((e) {
                final id = e['id']?.toString() ?? 'arm_raise';
                final isSel = exerciseId == id;
                return ChoiceChip(
                  label: Text('${e['name']} (هدف: ${e['target_reps']})'),
                  selected: isSel,
                  selectedColor: const Color(0xFFCCFBF1),
                  labelStyle: TextStyle(
                    fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                    color: isSel
                        ? const Color(0xFF0B6E68)
                        : const Color(0xFF334155),
                  ),
                  onSelected: busy
                      ? null
                      : (_) {
                          setState(() {
                            exerciseId = id;
                            showPatientReplay = false;
                            if (!kIsWeb && isPlaying3D) {
                              _avatarAnim.repeat(reverse: true);
                            }
                          });
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: steps
                    .asMap()
                    .entries
                    .map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '${entry.key + 1}. ${entry.value}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF334155),
                            height: 1.4,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: busy ? null : () => pickVideo(ImageSource.gallery),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: video != null
                      ? const Color(0xFFF0FDF4)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: video != null
                        ? const Color(0xFF22C55E)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      video != null
                          ? Icons.check_circle_rounded
                          : Icons.cloud_upload_outlined,
                      size: 34,
                      color: video != null
                          ? const Color(0xFF16A34A)
                          : const Color(0xFF64748B),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      video != null
                          ? 'تم تجهيز الفيديو: ${video!.name}'
                          : 'اضغط لاختيار فيديو التمرين (MP4 / MOV / AVI)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : analyze,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0B6E68),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.analytics_rounded),
                label: Text(
                  busy ? 'جارٍ المعالجة ثلاثية الأبعاد...' : 'بدء تحليل الحركة',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: isErrorStatus
                    ? const Color(0xFFFEF2F2)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isErrorStatus
                      ? const Color(0xFFFECACA)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Text(
                status,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isErrorStatus
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _build3DAvatarTwinCard() {
    if (!kIsWeb) {
      return KeyedSubtree(
        key: twinCardKey,
        child: _buildNativeExercisePreview(),
      );
    }
    final motion = videoMotion;
    final showObserved = showPatientReplay && motion != null;
    final server = Uri.tryParse(baseUrl);
    final validServer =
        server != null &&
        server.hasAuthority &&
        ['http', 'https'].contains(server.scheme);
    return Card(
      key: twinCardKey,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (motion != null)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('التمرين التوضيحي'),
                    selected: !showObserved,
                    onSelected: (_) =>
                        setState(() => showPatientReplay = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(
                      isSyntheticResult
                          ? 'رصد الفيديو الاصطناعي'
                          : 'حركة الفيديو المرصودة',
                    ),
                    selected: showObserved,
                    onSelected: (_) => setState(() => showPatientReplay = true),
                  ),
                ],
              ),
            ),
          if (validServer)
            SizedBox(
              height: showObserved ? 575 : 425,
              child: TwinView(
                key: ValueKey(server.origin),
                uri: server.replace(
                  path: '/twin/',
                  queryParameters: {'embedded': '1'},
                ),
                payload: jsonEncode({
                  'type': 'neurotwin-motion',
                  'exercise': showObserved
                      ? result!['exercise_id']
                      : exerciseId,
                  if (showObserved) 'motion': motion,
                  if (showObserved) 'angles': result?['angle_series'],
                }),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('أدخل عنوان الخادم لتشغيل عارض الحركة.'),
            ),
        ],
      ),
    );
  }

  Widget _buildNativeExercisePreview() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.view_in_ar_rounded, color: Color(0xFF0B6E68)),
                    SizedBox(width: 8),
                    Text(
                      'معاينة التمرين',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'إعادة ضبط زاوية الكاميرا',
                      onPressed: () => setState(() {
                        yaw = 0.25;
                        pitch = 0.08;
                      }),
                      icon: const Icon(Icons.cameraswitch_outlined, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  yaw += details.delta.dx * 0.014;
                  pitch = (pitch - details.delta.dy * 0.014).clamp(-0.7, 0.7);
                });
              },
              child: Container(
                height: 260,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const RadialGradient(
                    colors: [Color(0xFF1E293B), Color(0xFF0B1120)],
                    radius: 0.95,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: AnimatedBuilder(
                  animation: _avatarAnim,
                  builder: (context, _) {
                    final progress = isPlaying3D
                        ? _avatarAnim.value
                        : manualProgress;
                    final currentAngle = 25.0 + progress * 95.0;

                    return CustomPaint(
                      painter: Skeleton3DPainter(
                        yaw: yaw,
                        pitch: pitch,
                        armAngleDeg: currentAngle,
                        exerciseType: exerciseId,
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: 10,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'حركة توضيحية • اسحب للتدوير',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 10,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(
                                    0xFF14B8A6,
                                  ).withValues(alpha: 0.5),
                                ),
                              ),
                              child: Text(
                                'الزاوية التوضيحية: ${currentAngle.toStringAsFixed(1)}°',
                                style: const TextStyle(
                                  color: Color(0xFF5EEAD4),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedBuilder(
              animation: _avatarAnim,
              builder: (context, _) {
                final val = isPlaying3D ? _avatarAnim.value : manualProgress;
                return Row(
                  children: [
                    IconButton.filledTonal(
                      onPressed: _togglePlay3D,
                      icon: Icon(
                        isPlaying3D
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        value: val.clamp(0.0, 1.0),
                        activeColor: const Color(0xFF0B6E68),
                        onChanged: (v) {
                          setState(() {
                            isPlaying3D = false;
                            manualProgress = v;
                            _avatarAnim.stop();
                            _avatarAnim.value = v;
                          });
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsPanel() {
    if (result == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            busy
                ? 'جارٍ تحليل الجلسة…'
                : 'تظهر مؤشرات الجلسة هنا بعد تحليل فيديو صالح.',
          ),
        ),
      );
    }
    final reps = result!['repetitions'] ?? 0;
    final target = result!['target_reps'] ?? 5;
    final rom = result!['range_of_motion'];
    final pace = result!['avg_rep_seconds'];
    final side = result!['side'] == 'left' ? 'اليسرى' : 'اليمنى';
    final coverage = ((result!['coverage'] as num? ?? 0) * 100).round();
    final comp = result!['comparison'] is Map
        ? result!['comparison']['summary']?.toString() ?? ''
        : '';
    final quality = result!['data_quality']?.toString() ?? 'good';
    final isGood = quality == 'good';

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF99F6E4), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF0B6E68),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isSyntheticResult
                          ? 'نتائج فيديو اصطناعي'
                          : 'نتائج التحليل: ${result!['exercise_name'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isGood
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isGood ? 'جودة التتبع: كافية' : 'جودة التتبع: محدودة',
                    style: TextStyle(
                      color: isGood
                          ? const Color(0xFF065F46)
                          : const Color(0xFF92400E),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _kpiTile(
                    'التكرارات',
                    '$reps / $target',
                    Icons.repeat_rounded,
                    const Color(0xFF0B6E68),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiTile(
                    'مدى الحركة',
                    rom == null ? '—' : '$rom°',
                    Icons.architecture_rounded,
                    const Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiTile(
                    'الإيقاع',
                    pace == null ? '—' : '$pace ث',
                    Icons.timer_rounded,
                    const Color(0xFF7C3AED),
                  ),
                ),
              ],
            ),
            if (isSyntheticResult) ...[
              const SizedBox(height: 10),
              const Text(
                'حُلّل فيديو مولّد بالمجسم. تُعرض النتائج مؤقتًا خارج السجل.',
              ),
            ],
            if (comp.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Text(
                  comp,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF0369A1),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              result!['feedback']?.toString() ?? '',
              style: const TextStyle(fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 6),
            Text(
              'الذراع $side • تغطية الرصد $coverage٪ • تقدير زاوية من منظور الكاميرا',
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiTile(String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            val,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard() {
    final reference = history
        .where(
          (s) =>
              s['exercise_id'] == exerciseId &&
              s['data_quality'] == 'good' &&
              s['analysis_version'] != null,
        )
        .firstOrNull;
    final romPoints = history
        .where(
          (s) =>
              reference != null &&
              s['exercise_id'] == exerciseId &&
              s['data_quality'] == 'good' &&
              s['side'] == reference['side'] &&
              s['analysis_version'] == reference['analysis_version'] &&
              s['range_of_motion'] is num,
        )
        .map((s) => (s['range_of_motion'] as num).toDouble())
        .toList()
        .reversed
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.history_rounded, color: Color(0xFF0B6E68)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'سجل الجلسات',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث السجل',
                  onPressed: loadHistory,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ],
            ),
            if (romPoints.length >= 2) ...[
              Text(
                'مدى الحركة للتمرين المحدد والذراع نفسها',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Container(
                height: 95,
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: CustomPaint(painter: RomTrendPainter(romPoints)),
              ),
            ],
            const SizedBox(height: 10),
            if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  historyError ??
                      'ستظهر الجلسات بعد التحليل. أدخل مفتاح الملف لتحديث سجل سابق.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                  ),
                ),
              )
            else
              ...history
                  .take(5)
                  .map(
                    (s) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        radius: 15,
                        backgroundColor: Color(0xFFE0F2FE),
                        child: Icon(
                          Icons.accessibility_rounded,
                          size: 16,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      title: Text(
                        '${s['exercise_name'] ?? s['exercise_id']}: ${s['repetitions']} تكرارات (مدى ${s['range_of_motion'] ?? '—'}°)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        'الرصد: ${s['data_quality'] == 'good' ? 'كافٍ' : 'محدود'} • ${s['created_at']?.toString().split("T").first ?? ""}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class Skeleton3DPainter extends CustomPainter {
  final double yaw;
  final double pitch;
  final double armAngleDeg;
  final String exerciseType;
  final Map<String, dynamic>? recordedFrame;

  Skeleton3DPainter({
    required this.yaw,
    required this.pitch,
    required this.armAngleDeg,
    required this.exerciseType,
    this.recordedFrame,
  });

  List<double> _pt(String key, List<double> fallback) {
    final val = recordedFrame?[key];
    if (val is List && val.length >= 3) {
      return [
        (val[0] as num).toDouble(),
        (val[1] as num).toDouble(),
        (val[2] as num).toDouble(),
      ];
    }
    return fallback;
  }

  void _drawCapsule(
    Canvas canvas,
    Offset p1,
    Offset p2,
    double r1,
    double r2,
    Color baseColor,
    Color highlightColor,
    Color glowColor,
  ) {
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1.0) return;

    final nx = -dy / len;
    final ny = dx / len;

    final path = Path()
      ..moveTo(p1.dx + nx * r1, p1.dy + ny * r1)
      ..lineTo(p2.dx + nx * r2, p2.dy + ny * r2)
      ..arcToPoint(
        Offset(p2.dx - nx * r2, p2.dy - ny * r2),
        radius: Radius.circular(r2),
        clockwise: true,
      )
      ..lineTo(p1.dx - nx * r1, p1.dy - ny * r1)
      ..arcToPoint(
        Offset(p1.dx + nx * r1, p1.dy + ny * r1),
        radius: Radius.circular(r1),
        clockwise: true,
      )
      ..close();

    // Subtle outer holographic glow
    canvas.drawPath(
      path,
      Paint()
        ..color = glowColor.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // 3D cylindrical lighting gradient across limb width
    final bounds = path.getBounds();
    final shader = LinearGradient(
      begin: Alignment(-nx, -ny),
      end: Alignment(nx, ny),
      colors: [highlightColor, baseColor, baseColor.withValues(alpha: 0.55)],
      stops: const [0.0, 0.45, 1.0],
    ).createShader(bounds);

    canvas.drawPath(path, Paint()..shader = shader);

    // Crisp rim highlight
    canvas.drawPath(
      path,
      Paint()
        ..color = highlightColor.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  void _drawSphere(
    Canvas canvas,
    Offset center,
    double radius,
    Color coreColor,
    Color highlightColor,
  ) {
    if (radius < 1.0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final shader = RadialGradient(
      center: const Alignment(-0.35, -0.35),
      radius: 0.9,
      colors: [highlightColor, coreColor, coreColor.withValues(alpha: 0.65)],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(rect);

    canvas.drawCircle(
      center,
      radius + 3,
      Paint()
        ..color = coreColor.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(center, radius, Paint()..shader = shader);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 - 4;
    final scale = size.height * 0.74;

    late List<double> head, neck, pelvis;
    late List<double> lShoulder, rShoulder, lElbow, rElbow, lWrist, rWrist;
    late List<double> lHip, rHip, lKnee, rKnee, lAnkle, rAnkle;

    if (recordedFrame != null) {
      final rawLS = _pt('l_shoulder', [0.41, 0.30, 0.0]);
      final rawRS = _pt('r_shoulder', [0.59, 0.30, 0.0]);
      final rawLH = _pt('l_hip', [0.44, 0.58, 0.0]);
      final rawRH = _pt('r_hip', [0.56, 0.58, 0.0]);

      final centerX = (rawLS[0] + rawRS[0] + rawLH[0] + rawRH[0]) / 4.0;
      final centerY = (rawLS[1] + rawRS[1] + rawLH[1] + rawRH[1]) / 4.0;
      final centerZ = (rawLS[2] + rawRS[2] + rawLH[2] + rawRH[2]) / 4.0;
      final torsoH = ((rawLH[1] + rawRH[1]) / 2 - (rawLS[1] + rawRS[1]) / 2)
          .abs()
          .clamp(0.15, 0.6);
      final norm = 0.42 / torsoH;

      List<double> n(String key, List<double> fb) {
        final p = _pt(key, fb);
        return [
          (p[0] - centerX) * norm,
          (p[1] - centerY) * norm - 0.08,
          (p[2] - centerZ) * norm * 0.75,
        ];
      }

      head = n('head', [0.5, 0.17, 0]);
      lShoulder = n('l_shoulder', rawLS);
      rShoulder = n('r_shoulder', rawRS);
      lElbow = n('l_elbow', [0.39, 0.43, 0]);
      rElbow = n('r_elbow', [0.61, 0.43, 0]);
      lWrist = n('l_wrist', [0.38, 0.56, 0]);
      rWrist = n('r_wrist', [0.62, 0.56, 0]);
      lHip = n('l_hip', rawLH);
      rHip = n('r_hip', rawRH);

      neck = [
        (lShoulder[0] + rShoulder[0]) / 2,
        (lShoulder[1] + rShoulder[1]) / 2 - 0.04,
        (lShoulder[2] + rShoulder[2]) / 2,
      ];
      pelvis = [
        (lHip[0] + rHip[0]) / 2,
        (lHip[1] + rHip[1]) / 2,
        (lHip[2] + rHip[2]) / 2,
      ];
      lKnee = [lHip[0] - 0.01, lHip[1] + 0.22, lHip[2] + 0.02];
      rKnee = [rHip[0] + 0.01, rHip[1] + 0.22, rHip[2] + 0.02];
      lAnkle = [lHip[0] - 0.02, lHip[1] + 0.43, lHip[2]];
      rAnkle = [rHip[0] + 0.02, rHip[1] + 0.43, rHip[2]];
    } else {
      head = [0.0, -0.45, 0.0];
      neck = [0.0, -0.32, 0.0];
      pelvis = [0.0, 0.11, 0.0];
      lShoulder = [-0.17, -0.27, 0.0];
      rShoulder = [0.17, -0.27, 0.0];
      lHip = [-0.10, 0.12, 0.0];
      rHip = [0.10, 0.12, 0.0];
      lKnee = [-0.11, 0.34, 0.02];
      rKnee = [0.11, 0.34, 0.02];
      lAnkle = [-0.12, 0.55, 0.0];
      rAnkle = [0.12, 0.55, 0.0];
      lElbow = [-0.20, -0.06, 0.01];
      lWrist = [-0.22, 0.15, 0.03];

      final rad = armAngleDeg * math.pi / 180.0;
      if (exerciseType == 'elbow_flexion') {
        rElbow = [0.20, -0.06, 0.01];
        final flexRad = (180.0 - armAngleDeg) * math.pi / 180.0;
        rWrist = [
          0.20 + 0.18 * math.sin(flexRad),
          -0.06 - 0.18 * math.cos(flexRad),
          0.07,
        ];
      } else if (exerciseType == 'shoulder_flexion') {
        rElbow = [0.17, -0.27 + 0.20 * math.cos(rad), -0.20 * math.sin(rad)];
        rWrist = [0.17, -0.27 + 0.40 * math.cos(rad), -0.40 * math.sin(rad)];
      } else {
        rElbow = [
          0.17 + 0.20 * math.sin(rad),
          -0.27 + 0.20 * math.cos(rad),
          0.0,
        ];
        rWrist = [
          0.17 + 0.40 * math.sin(rad),
          -0.27 + 0.40 * math.cos(rad),
          0.0,
        ];
      }
    }

    ({Offset pos, double depth, double z}) project(List<double> p) {
      final x = p[0], y = p[1], z = p[2];
      final cosY = math.cos(yaw), sinY = math.sin(yaw);
      final x1 = x * cosY + z * sinY;
      final z1 = -x * sinY + z * cosY;

      final cosP = math.cos(pitch), sinP = math.sin(pitch);
      final y2 = y * cosP - z1 * sinP;
      final z2 = y * sinP + z1 * cosP;

      const fov = 2.3;
      final factor = fov / (fov + z2).clamp(0.6, 5.0);
      return (
        pos: Offset(cx + x1 * scale * factor, cy + y2 * scale * factor),
        depth: factor,
        z: z2,
      );
    }

    final floorY = math.max(project(lAnkle).pos.dy, project(rAnkle).pos.dy) > 0
        ? math.max(lAnkle[1], rAnkle[1]) + 0.02
        : 0.56;

    // 1. 3D Perspective Floor Grid + Holographic Pedestal Rings
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1.0;
    for (var i = -4; i <= 4; i++) {
      canvas.drawLine(
        project([i * 0.14, floorY, -0.55]).pos,
        project([i * 0.14, floorY, 0.55]).pos,
        gridPaint,
      );
      canvas.drawLine(
        project([-0.56, floorY, i * 0.14]).pos,
        project([0.56, floorY, i * 0.14]).pos,
        gridPaint,
      );
    }

    for (final ringR in [0.32, 0.21]) {
      final ringPath = Path();
      for (var s = 0; s <= 36; s++) {
        final a = (s / 36) * 2 * math.pi;
        final pt = project([
          ringR * math.cos(a),
          floorY,
          ringR * math.sin(a),
        ]).pos;
        if (s == 0) {
          ringPath.moveTo(pt.dx, pt.dy);
        } else {
          ringPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        ringPath,
        Paint()
          ..color = const Color(
            0xFF14B8A6,
          ).withValues(alpha: ringR > 0.25 ? 0.30 : 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringR > 0.25 ? 1.2 : 1.8,
      );
    }

    // 2. Motion Trajectory Arc (shows path of active arm)
    if (recordedFrame == null) {
      final trail = Path();
      const steps = 20;
      for (var i = 0; i <= steps; i++) {
        final a = (15.0 + (i / steps) * 115.0) * math.pi / 180.0;
        late List<double> wp;
        if (exerciseType == 'elbow_flexion') {
          final f = (180.0 - (15.0 + (i / steps) * 115.0)) * math.pi / 180.0;
          wp = [0.20 + 0.18 * math.sin(f), -0.06 - 0.18 * math.cos(f), 0.07];
        } else if (exerciseType == 'shoulder_flexion') {
          wp = [0.17, -0.27 + 0.40 * math.cos(a), -0.40 * math.sin(a)];
        } else {
          wp = [0.17 + 0.40 * math.sin(a), -0.27 + 0.40 * math.cos(a), 0.0];
        }
        final pt = project(wp).pos;
        if (i == 0) {
          trail.moveTo(pt.dx, pt.dy);
        } else {
          trail.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        trail,
        Paint()
          ..color = const Color(0xFF2DD4BF).withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Z-Sorted 3D Renderables (Painter's Algorithm)
    final drawQueue = <({double z, VoidCallback draw})>[];

    // Torso Volumetric Mesh
    final pLS = project(lShoulder);
    final pRS = project(rShoulder);
    final pLH = project(lHip);
    final pRH = project(rHip);
    final torsoZ = (pLS.z + pRS.z + pLH.z + pRH.z) / 4.0;
    drawQueue.add((
      z: torsoZ,
      draw: () {
        final torsoPath = Path()
          ..moveTo(pLS.pos.dx, pLS.pos.dy)
          ..lineTo(pRS.pos.dx, pRS.pos.dy)
          ..lineTo(pRH.pos.dx, pRH.pos.dy)
          ..lineTo(pLH.pos.dx, pLH.pos.dy)
          ..close();

        final bounds = torsoPath.getBounds();
        final shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF38BDF8), Color(0xFF0284C7), Color(0xFF0F4C81)],
        ).createShader(bounds);

        canvas.drawPath(
          torsoPath,
          Paint()
            ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawPath(torsoPath, Paint()..shader = shader);
        canvas.drawPath(
          torsoPath,
          Paint()
            ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );

        // Holographic spine line
        final pNeck = project(neck).pos;
        final pPelvis = project(pelvis).pos;
        canvas.drawLine(
          pNeck,
          pPelvis,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.35)
            ..strokeWidth = 1.5,
        );
      },
    ));

    void addLimb(
      List<double> a,
      List<double> b,
      double r1,
      double r2,
      bool isActive,
    ) {
      final pa = project(a);
      final pb = project(b);
      final avgZ = (pa.z + pb.z) / 2.0;
      drawQueue.add((
        z: avgZ,
        draw: () {
          _drawCapsule(
            canvas,
            pa.pos,
            pb.pos,
            r1 * pa.depth,
            r2 * pb.depth,
            isActive ? const Color(0xFF0D9488) : const Color(0xFF0284C7),
            isActive ? const Color(0xFF5EEAD4) : const Color(0xFF7DD3FC),
            isActive ? const Color(0xFF14B8A6) : const Color(0xFF38BDF8),
          );
        },
      ));
    }

    void addJoint(List<double> j, double r, bool isActive) {
      final pj = project(j);
      drawQueue.add((
        z: pj.z - 0.01, // draw slightly in front of connected bones
        draw: () {
          _drawSphere(
            canvas,
            pj.pos,
            r * pj.depth,
            isActive ? const Color(0xFFD97706) : const Color(0xFF0EA5E9),
            isActive ? const Color(0xFFFDE68A) : Colors.white,
          );
        },
      ));
    }

    // Neck & Head
    addLimb(neck, head, 6.0, 5.5, false);
    final pHead = project(head);
    drawQueue.add((
      z: pHead.z - 0.02,
      draw: () {
        _drawSphere(
          canvas,
          pHead.pos,
          15.5 * pHead.depth,
          const Color(0xFF0284C7),
          const Color(0xFFE0F2FE),
        );
      },
    ));

    // Left Arm (Passive)
    addLimb(lShoulder, lElbow, 7.5, 6.2, false);
    addLimb(lElbow, lWrist, 6.0, 4.8, false);
    addJoint(lShoulder, 7.5, false);
    addJoint(lElbow, 6.2, false);
    addJoint(lWrist, 5.2, false);

    // Right Arm (Active Rehab Limb)
    addLimb(rShoulder, rElbow, 8.2, 6.8, true);
    addLimb(rElbow, rWrist, 6.6, 5.2, true);
    addJoint(rShoulder, 8.8, true);
    addJoint(rElbow, 7.2, true);
    addJoint(rWrist, 6.2, true);

    // Legs
    addLimb(lHip, lKnee, 9.0, 7.2, false);
    addLimb(lKnee, lAnkle, 7.0, 5.0, false);
    addJoint(lKnee, 6.8, false);
    addJoint(lAnkle, 5.2, false);

    addLimb(rHip, rKnee, 9.0, 7.2, false);
    addLimb(rKnee, rAnkle, 7.0, 5.0, false);
    addJoint(rKnee, 6.8, false);
    addJoint(rAnkle, 5.2, false);

    // Sort back-to-front (largest Z drawn first)
    drawQueue.sort((a, b) => b.z.compareTo(a.z));
    for (final item in drawQueue) {
      item.draw();
    }

    // 4. Crisp Glowing ROM Protractor Arc at Active Joint
    final centerJoint = exerciseType == 'elbow_flexion' ? rElbow : rShoulder;
    final refEnd = exerciseType == 'elbow_flexion' ? rShoulder : rHip;
    final movEnd = exerciseType == 'elbow_flexion' ? rWrist : rElbow;

    final cPos = project(centerJoint).pos;
    final rPos = project(refEnd).pos;
    final mPos = project(movEnd).pos;

    final a1 = math.atan2(rPos.dy - cPos.dy, rPos.dx - cPos.dx);
    final a2 = math.atan2(mPos.dy - cPos.dy, mPos.dx - cPos.dx);
    double sweep = a2 - a1;
    if (sweep > math.pi) sweep -= 2 * math.pi;
    if (sweep < -math.pi) sweep += 2 * math.pi;

    canvas.drawArc(
      Rect.fromCircle(center: cPos, radius: 36),
      a1,
      sweep,
      true,
      Paint()..color = const Color(0xFF14B8A6).withValues(alpha: 0.25),
    );
    canvas.drawArc(
      Rect.fromCircle(center: cPos, radius: 36),
      a1,
      sweep,
      false,
      Paint()
        ..color = const Color(0xFF5EEAD4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant Skeleton3DPainter oldDelegate) => true;
}

class RomTrendPainter extends CustomPainter {
  final List<double> points;
  RomTrendPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final minV = points.reduce(math.min) - 10;
    final maxV = points.reduce(math.max) + 10;
    final range = (maxV - minV).clamp(10.0, 300.0);

    final path = Path();
    final coords = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = 14 + (i / (points.length - 1)) * (size.width - 28);
      final y =
          size.height - 14 - ((points[i] - minV) / range) * (size.height - 28);
      coords.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke,
    );

    for (final c in coords) {
      canvas.drawCircle(c, 4.5, Paint()..color = const Color(0xFF0B6E68));
      canvas.drawCircle(c, 2.2, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant RomTrendPainter oldDelegate) => true;
}

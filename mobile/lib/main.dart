import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Uses 10.0.2.2:8080 only on Android Emulator; 127.0.0.1:8080 on Web & Desktop.
String get defaultApiBaseUrl {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8080';
  }
  return 'http://127.0.0.1:8080';
}

void main() => runApp(const NeuroTwinApp());

class NeuroTwinApp extends StatelessWidget {
  const NeuroTwinApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryTeal = Color(0xFF0D9488);
    const deepTeal = Color(0xFF0B6E68);
    const accentSky = Color(0xFF0284C7);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'NeuroTwin – رفيق الحركة',
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryTeal,
          primary: deepTeal,
          secondary: accentSky,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7F9),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE5EAF0), width: 1),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
  final patientController = TextEditingController(text: 'P001');
  final nameController = TextEditingController(text: 'أحمد (65 عامًا)');
  late final TextEditingController apiController;
  final picker = ImagePicker();

  bool consent = true;
  bool busy = false;
  bool connected = false;
  bool isErrorStatus = false;
  String exerciseId = 'arm_raise';
  XFile? video;
  int? videoSizeBytes;

  List<Map<String, dynamic>> exercises = [];
  List<Map<String, dynamic>> history = [];
  Map<String, dynamic>? result;
  String status = 'جارٍ التحقق من اتصال الخادم...';

  late final AnimationController _pulseController;

  String get baseUrl =>
      apiController.text.trim().replaceAll(RegExp(r'/+$'), '');

  static const List<Map<String, dynamic>> _fallbackExercises = [
    {
      'id': 'arm_raise',
      'name': 'رفع الذراع الجانبي',
      'target_reps': 5,
      'duration': '30–60 ثانية',
      'description':
          'ارفع ذراعك ببطء إلى أعلى مستوى الكتف أو فوقه ثم أعدها بهدوء إلى جانب الجسم.',
      'steps': [
        'قف أو اجلس باستقامة أمام الكاميرا مع إظهار الجذع والذراع كاملين.',
        'ارفع الذراع ببطء للأعلى لمدة ثانيتين حتى تتجاوز مستوى الكتف.',
        'أنزل الذراع بهدوء إلى وضع البداية وكرّر الحركة بانتظام.',
      ],
    },
    {
      'id': 'shoulder_flexion',
      'name': 'رفع الذراع للأمام',
      'target_reps': 5,
      'duration': '30–60 ثانية',
      'description':
          'حركة رفع الذراع للأمام بمدى مريح لتعزيز مرونة الكتف والتحكم الحركي.',
      'steps': [
        'ابدأ والذراع ممدودة بجانب الجسم باسترخاء.',
        'ارفع الذراع مستقيمة للأمام ببطء دون إجهاد الكتف.',
        'أعد الذراع للأسفل بتحكم كامل قبل بدء التكرار التالي.',
      ],
    },
  ];

  @override
  void initState() {
    super.initState();
    apiController = TextEditingController(text: defaultApiBaseUrl);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    loadExercises();
    loadHistory();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    patientController.dispose();
    nameController.dispose();
    apiController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get availableExercises =>
      exercises.isNotEmpty ? exercises : _fallbackExercises;

  Map<String, dynamic> get selectedExercise {
    for (final item in availableExercises) {
      if (item['id']?.toString() == exerciseId) {
        return item;
      }
    }
    return availableExercises.first;
  }

  List<String> _extractSteps(Map<String, dynamic> ex) {
    final rawSteps = ex['steps'];
    if (rawSteps is List && rawSteps.isNotEmpty) {
      return rawSteps.map((e) => e.toString()).toList();
    }
    final instructions = ex['instructions']?.toString().trim();
    if (instructions != null && instructions.isNotEmpty) {
      return [instructions];
    }
    final description = ex['description']?.toString().trim();
    if (description != null && description.isNotEmpty) {
      return [description];
    }
    return const [
      'ضع الكاميرا بمستوى ثابت يظهر فيه الجذع والذراع كاملين ونفّذ الحركة ببطء.'
    ];
  }

  Future<void> loadExercises() async {
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/exercises'))
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;

      if (r.statusCode == 200) {
        final decoded = jsonDecode(r.body);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          setState(() {
            exercises = parsed;
            if (parsed.isNotEmpty &&
                !parsed.any((e) => e['id']?.toString() == exerciseId)) {
              exerciseId = parsed.first['id']?.toString() ?? 'arm_raise';
            }
            connected = true;
            isErrorStatus = false;
            status = 'الخادم متصل وجاهز لتحليل الجلسة.';
          });
          return;
        }
      }
      setState(() {
        connected = false;
        isErrorStatus = true;
        status = 'استجاب الخادم بحالة غير متوقعة (${r.statusCode}).';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        connected = false;
        isErrorStatus = true;
        status = 'انتهت مهلة الاتصال بالخادم ($baseUrl).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        connected = false;
        isErrorStatus = true;
        status = 'تعذر الاتصال بالخادم ($baseUrl). تأكد من تشغيل uvicorn.';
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
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        video = picked;
        videoSizeBytes = bytes.length;
        isErrorStatus = false;
        status = 'تم تجهيز الفيديو (${_formatBytes(bytes.length)}) بنجاح.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status = 'تعذر قراءة ملف الفيديو المختار.';
      });
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> analyze() async {
    if (!consent) {
      setState(() {
        isErrorStatus = true;
        status = 'يرجى تفعيل الموافقة على معالجة الفيديو أولًا.';
      });
      return;
    }
    if (video == null) {
      setState(() {
        isErrorStatus = true;
        status = 'يرجى اختيار مقطع فيديو التمرين أولًا.';
      });
      return;
    }
    final pid = patientController.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{3,64}$').hasMatch(pid)) {
      setState(() {
        isErrorStatus = true;
        status = 'معرّف المريض يجب أن يكون بين 3 و64 حرفًا إنجليزيًا أو رقمًا.';
      });
      return;
    }

    setState(() {
      busy = true;
      result = null;
      isErrorStatus = false;
      status = 'جارٍ استخراج نقاط الجسم وتحليل الحركة...';
    });

    try {
      final patientResp = await http
          .post(
            Uri.parse('$baseUrl/patients'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'patient_id': pid,
              'display_name': nameController.text.trim(),
              'consent': true,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (patientResp.statusCode >= 300) {
        throw Exception(_extractError(patientResp.body));
      }

      final videoBytes = await video!.readAsBytes();
      final fileName =
          video!.name.isNotEmpty ? video!.name : 'exercise_demo.mp4';

      final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/analyze'));
      req.fields.addAll({
        'patient_id': pid,
        'exercise_id': exerciseId,
        'consent': 'true',
      });
      req.files.add(
        http.MultipartFile.fromBytes(
          'video',
          videoBytes,
          filename: fileName,
        ),
      );

      final streamed = await req.send().timeout(const Duration(minutes: 2));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode >= 300) {
        throw Exception(_extractError(body));
      }

      final parsed = jsonDecode(body);
      if (parsed is! Map) {
        throw Exception('استجابة غير صالحة من الخادم.');
      }

      if (!mounted) return;
      setState(() {
        result = Map<String, dynamic>.from(parsed);
        connected = true;
        isErrorStatus = false;
        status = 'اكتمل تحليل الجلسة بنجاح وحُفظت المؤشرات في السجل.';
      });
      await loadHistory();
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status = 'استغرق التحليل وقتًا أطول من المعتاد. حاول بفيديو أقصر.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isErrorStatus = true;
        status =
            'تعذر إكمال التحليل: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  String _extractError(String rawBody) {
    try {
      final parsed = jsonDecode(rawBody);
      if (parsed is Map && parsed['detail'] != null) {
        return parsed['detail'].toString();
      }
    } catch (_) {}
    return rawBody.isNotEmpty ? rawBody : 'خطأ غير معروف في الخادم.';
  }

  Future<void> loadHistory() async {
    final pid = patientController.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{3,64}$').hasMatch(pid)) return;
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/patients/$pid/sessions'))
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (r.statusCode == 200) {
        final decoded = jsonDecode(r.body);
        if (decoded is List) {
          setState(() {
            history = decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          });
        }
      }
    } catch (_) {}
  }

  String _buildLocalReportText(String pid) {
    final name = nameController.text.trim().isEmpty
        ? pid
        : '${nameController.text.trim()} ($pid)';
    final buffer = StringBuffer()
      ..writeln('📋 تقرير متابعة تمارين التأهيل المنزلي – NeuroTwin')
      ..writeln('المريض: $name')
      ..writeln('عدد الجلسات المسجلة: ${history.length}')
      ..writeln('────────────────────────────');

    if (result != null) {
      buffer
        ..writeln('آخر جلسة محللة:')
        ..writeln(
            '• التمرين: ${result!['exercise_name'] ?? selectedExercise['name']}')
        ..writeln('• التكرارات: ${result!['repetitions'] ?? 0}')
        ..writeln(
            '• مدى الحركة (ROM): ${result!['range_of_motion'] ?? 'غير متاح'}°')
        ..writeln('• جودة التتبع: ${result!['data_quality'] ?? '—'}')
        ..writeln('');
    }

    if (history.isNotEmpty) {
      buffer.writeln('ملخص أحدث الجلسات:');
      for (final s in history.take(5)) {
        final date = (s['created_at'] ?? '').toString().split('T').first;
        buffer.writeln(
            '- [$date] ${s['exercise_name'] ?? s['exercise_id']}: ${s['repetitions'] ?? 0} تكرارات • مدى ${s['range_of_motion'] ?? '—'}°');
      }
    } else if (result == null) {
      buffer.writeln('لا توجد جلسات مسجلة بعد لهذا المعرّف.');
    }

    buffer
      ..writeln('────────────────────────────')
      ..write('ملاحظة: مؤشرات متابعة مساعدة وليست تشخيصًا طبيًا.');
    return buffer.toString();
  }

  Future<void> shareTherapistReport() async {
    final pid = patientController.text.trim();
    if (pid.isEmpty) return;

    String reportText = '';
    try {
      final r = await http
          .get(Uri.parse('$baseUrl/patients/$pid/therapist-report'))
          .timeout(const Duration(seconds: 6));
      if (r.statusCode == 200) {
        final data = jsonDecode(r.body);
        if (data is Map &&
            data['shareable_text'] != null &&
            data['shareable_text'].toString().trim().isNotEmpty) {
          reportText = data['shareable_text'].toString();
        }
      }
    } catch (_) {}

    if (reportText.isEmpty) {
      reportText = _buildLocalReportText(pid);
    }

    await Clipboard.setData(ClipboardData(text: reportText));
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.medical_information_rounded,
                color: Color(0xFF0B6E68), size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'تقرير متابعة الأخصائي',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle_rounded,
                          color: Color(0xFF059669), size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تم نسخ التقرير تلقائيًا إلى الحافظة لمشاركته مع أخصائي العلاج الطبيعي.',
                          style:
                              TextStyle(fontSize: 13, color: Color(0xFF065F46)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: SelectableText(
                    reportText,
                    style: const TextStyle(fontSize: 13.5, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: reportText));
              if (!ctx.mounted) return;
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('تم نسخ النص مجددًا.')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('نسخ'),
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'إعداد اتصال الخادم (API)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'على متصفح Chrome أو Linux استخدم http://127.0.0.1:8080\nوعلى محاكي Android استخدم http://10.0.2.2:8080',
                style: TextStyle(
                    fontSize: 12.5, color: Color(0xFF64748B), height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: apiController,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'Server Base URL',
                  hintText: 'http://127.0.0.1:8080',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              loadExercises();
              loadHistory();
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
          _buildTopNavbar(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isDesktopWide = constraints.maxWidth >= 980;
                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktopWide ? 32 : 16,
                    vertical: 20,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1220),
                      child: Column(
                        children: [
                          _buildHeroHeader(isDesktopWide),
                          const SizedBox(height: 20),
                          if (isDesktopWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    children: [
                                      _buildPatientCard(),
                                      const SizedBox(height: 16),
                                      _buildExerciseAndUploadCard(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 6,
                                  child: Column(
                                    children: [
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
                                _buildPatientCard(),
                                const SizedBox(height: 16),
                                _buildExerciseAndUploadCard(),
                                const SizedBox(height: 16),
                                _buildResultsPanel(),
                                const SizedBox(height: 16),
                                _buildHistoryCard(),
                              ],
                            ),
                          const SizedBox(height: 20),
                          _buildFooterDisclaimer(),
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

  Widget _buildTopNavbar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE5EAF0))),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 680;
              return Wrap(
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
                          color: const Color(0xFF0B6E68),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.monitor_heart_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'NeuroTwin',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                  letterSpacing: -0.3,
                                ),
                              ),
                              SizedBox(width: 6),
                              Text(
                                'رفيق الحركة',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0B6E68),
                                ),
                              ),
                            ],
                          ),
                          if (!compact)
                            const Text(
                              'منصة متابعة تمارين التأهيل المنزلي • فريق Zerox',
                              style: TextStyle(
                                  fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: loadExercises,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 6),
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
                              FadeTransition(
                                opacity: _pulseController,
                                child: Icon(
                                  Icons.circle,
                                  size: 9,
                                  color: connected
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                connected ? 'API متصل' : 'إعادة الاتصال',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: connected
                                      ? const Color(0xFF065F46)
                                      : const Color(0xFF92400E),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: shareTherapistReport,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          backgroundColor: const Color(0xFFEAF6F5),
                          foregroundColor: const Color(0xFF0B6E68),
                        ),
                        icon:
                            const Icon(Icons.assignment_ind_outlined, size: 18),
                        label: Text(compact ? 'التقرير' : 'تقرير الأخصائي'),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'إعدادات الخادم',
                        onPressed: _openServerDialog,
                        icon: const Icon(Icons.tune_rounded,
                            color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(bool isDesktopWide) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktopWide ? 24 : 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F3D3E), Color(0xFF0B6E68)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B6E68).withValues(alpha: 0.14),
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
            constraints: const BoxConstraints(maxWidth: 660),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'متابعة ذكية لمؤشرات الحركة بين الجلسات العلاجية',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'تحليل فوري لعدد التكرارات ومدى الحركة عبر MediaPipe Pose مع الحفاظ الكامل على الخصوصية وعدم حفظ ملفات الفيديو.',
                  style: TextStyle(
                    color: Color(0xFFCCFBF1),
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _heroBadge(
                  Icons.shield_outlined, 'خصوصية تامة • لا يُحفظ الفيديو'),
              _heroBadge(Icons.bolt_rounded, 'تحليل سريع للمؤشرات'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroBadge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatientCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader(
                '1', 'بيانات الجلسة والموافقة', Icons.person_outline_rounded),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 430;
                if (stacked) {
                  return Column(
                    children: [
                      TextField(
                        controller: patientController,
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => loadHistory(),
                        decoration: const InputDecoration(
                          labelText: 'معرّف المريض التجريبي',
                          prefixIcon: Icon(Icons.badge_outlined, size: 20),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'الاسم التجريبي',
                          prefixIcon: Icon(Icons.person_outline, size: 20),
                        ),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: patientController,
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => loadHistory(),
                        decoration: const InputDecoration(
                          labelText: 'معرّف المريض',
                          prefixIcon: Icon(Icons.badge_outlined, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'الاسم التجريبي',
                          prefixIcon: Icon(Icons.person_outline, size: 20),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () => setState(() => consent = !consent),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                child: Row(
                  children: [
                    Checkbox(
                      value: consent,
                      activeColor: const Color(0xFF0B6E68),
                      onChanged: (v) => setState(() => consent = v ?? false),
                    ),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        'أوافق على معالجة فيديو التمرين لاستخراج المؤشرات الحركية فقط (يُحذف الفيديو فورًا بعد التحليل).',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF1E293B)),
                      ),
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

  Widget _buildExerciseAndUploadCard() {
    final ex = selectedExercise;
    final steps = _extractSteps(ex);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stepHeader('2', 'اختيار التمرين ورفع الفيديو',
                Icons.accessibility_new_rounded),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth >= 430
                    ? (constraints.maxWidth - 10) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: availableExercises.map((item) {
                    final id = item['id']?.toString() ?? 'arm_raise';
                    final title = item['name']?.toString() ?? id;
                    final target = item['target_reps'] ?? 5;
                    final duration = item['duration']?.toString();
                    final subtitle = duration != null
                        ? 'الهدف: $target • $duration'
                        : 'الهدف: $target تكرارات';

                    return SizedBox(
                      width: itemWidth,
                      child: _exerciseOptionTile(
                        id: id,
                        title: title,
                        subtitle: subtitle,
                        icon: id == 'shoulder_flexion'
                            ? Icons.directions_walk_rounded
                            : Icons.boy_rounded,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tips_and_updates_outlined,
                          color: Color(0xFF0B6E68), size: 17),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'إرشادات تنفيذ: ${ex['name'] ?? ''}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            color: Color(0xFF0B6E68),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...steps.asMap().entries.map(
                        (entry) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            steps.length > 1
                                ? '${entry.key + 1}. ${entry.value}'
                                : entry.value,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF334155),
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: busy ? null : () => pickVideo(ImageSource.gallery),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                decoration: BoxDecoration(
                  color: video != null
                      ? const Color(0xFFF0F9FF)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: video != null
                        ? const Color(0xFF0284C7)
                        : const Color(0xFFCBD5E1),
                    width: video != null ? 1.6 : 1.2,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          video != null
                              ? Icons.video_file_rounded
                              : Icons.cloud_upload_outlined,
                          size: 32,
                          color: video != null
                              ? const Color(0xFF0284C7)
                              : const Color(0xFF64748B),
                        ),
                        if (video != null && !busy) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'إزالة الفيديو',
                            onPressed: () => setState(() {
                              video = null;
                              videoSizeBytes = null;
                            }),
                            icon: const Icon(Icons.close_rounded,
                                size: 20, color: Color(0xFF64748B)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      video != null
                          ? video!.name
                          : 'اضغط لاختيار فيديو التمرين (MP4 / MOV / AVI)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: video != null
                            ? const Color(0xFF0369A1)
                            : const Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      video != null && videoSizeBytes != null
                          ? 'الحجم: ${_formatBytes(videoSizeBytes!)} • اضغط لتغيير الملف'
                          : 'أظهر الجذع والذراع كاملين بإضاءة واضحة (حتى 80 ميجابايت)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: busy ? null : () => pickVideo(ImageSource.camera),
                  icon: const Icon(Icons.videocam_outlined, size: 18),
                  label: const Text('أو التصوير مباشرة بالكاميرا'),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : analyze,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0B6E68),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 22),
                label: Text(
                  busy ? 'جارٍ تحليل الحركة...' : 'ابدأ تحليل الحركة الآن',
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              child: Row(
                children: [
                  Icon(
                    isErrorStatus
                        ? Icons.error_outline_rounded
                        : Icons.info_outline_rounded,
                    size: 17,
                    color: isErrorStatus
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isErrorStatus
                            ? const Color(0xFF991B1B)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _exerciseOptionTile({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = exerciseId == id;
    return InkWell(
      onTap: () => setState(() => exerciseId = id),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEAF6F5) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? const Color(0xFF0B6E68) : const Color(0xFFE2E8F0),
            width: selected ? 1.8 : 1.1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor:
                  selected ? const Color(0xFF0B6E68) : const Color(0xFFF1F5F9),
              child: Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : const Color(0xFF475569),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: selected
                          ? const Color(0xFF0B6E68)
                          : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                ],
              ),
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
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: Color(0xFFEAF6F5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  size: 36,
                  color: Color(0xFF0B6E68),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'لوحة نتائج الجلسة والمقارنة',
                style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 6),
              const Text(
                'اختر التمرين وارفع مقطع الفيديو ثم اضغط «ابدأ تحليل الحركة الآن» لعرض عدد التكرارات ومدى الحركة والمقارنة الفورية هنا.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13.5, color: Color(0xFF64748B), height: 1.55),
              ),
            ],
          ),
        ),
      );
    }

    final reps = (result!['repetitions'] as num?)?.toInt() ?? 0;
    final target = (result!['target_reps'] as num?)?.toInt() ??
        (selectedExercise['target_reps'] as num?)?.toInt() ??
        5;
    final rom = (result!['range_of_motion'] as num?)?.toDouble();
    final pace = result!['avg_rep_seconds'];
    final quality = result!['data_quality']?.toString() ?? 'limited';
    final isGood = quality == 'good';
    final repProgress = (reps / (target > 0 ? target : 5)).clamp(0.0, 1.0);
    final romProgress = ((rom ?? 0.0) / 160.0).clamp(0.0, 1.0);

    final rawComparison = result!['comparison'];
    String? comparisonSummary;
    if (rawComparison is Map && rawComparison['summary'] != null) {
      comparisonSummary = rawComparison['summary'].toString();
    } else if (rawComparison is String && rawComparison.trim().isNotEmpty) {
      comparisonSummary = rawComparison;
    }

    final exerciseTitle =
        result!['exercise_name']?.toString() ?? selectedExercise['name'] ?? '';
    final feedbackText = result!['feedback']?.toString() ??
        'تم تحليل الفيديو بنجاح. راجع القيم أعلاه.';
    final noticeText = result!['notice']?.toString() ??
        'مؤشرات حركية أولية للمتابعة المنزلية وليست تشخيصًا طبيًا.';
    final validFrames = result!['valid_frames'];

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFA7F3D0), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              spacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_rounded,
                        color: Color(0xFF0B6E68), size: 24),
                    const SizedBox(width: 8),
                    Text(
                      'نتائج التحليل: $exerciseTitle',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: isGood
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isGood ? 'جودة تتبع ممتازة' : 'جودة تتبع محدودة',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isGood
                          ? const Color(0xFF065F46)
                          : const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = constraints.maxWidth >= 500
                    ? (constraints.maxWidth - 24) / 3
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: _metricGaugeCard(
                        title: 'عدد التكرارات',
                        value: '$reps',
                        unit: 'من $target',
                        progress: repProgress,
                        color: const Color(0xFF0B6E68),
                        icon: Icons.repeat_rounded,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: _metricGaugeCard(
                        title: 'مدى الحركة (ROM)',
                        value: rom != null ? '${rom.toStringAsFixed(1)}°' : '—',
                        unit: 'زاوية الكتف',
                        progress: romProgress,
                        color: const Color(0xFF0284C7),
                        icon: Icons.architecture_rounded,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: _metricGaugeCard(
                        title: 'متوسط الإيقاع',
                        value: pace != null ? '${pace}s' : '—',
                        unit: 'لكل تكرار',
                        progress: pace != null ? 0.85 : 0.0,
                        color: const Color(0xFF6366F1),
                        icon: Icons.timer_outlined,
                      ),
                    ),
                  ],
                );
              },
            ),
            if (comparisonSummary != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.compare_arrows_rounded,
                        color: Color(0xFF0284C7), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        comparisonSummary,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0C4A6E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5EAF0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    feedbackText,
                    style: const TextStyle(
                        fontSize: 14, height: 1.5, color: Color(0xFF1E293B)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    validFrames != null
                        ? '$noticeText (إطارات صالحة: $validFrames)'
                        : noticeText,
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricGaugeCard({
    required String title,
    required String value,
    required String unit,
    required double progress,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5EAF0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  unit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_rounded,
                        color: Color(0xFF0B6E68), size: 22),
                    SizedBox(width: 8),
                    Text(
                      'سجل الجلسات السابقة',
                      style: TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: shareTherapistReport,
                      icon: const Icon(Icons.ios_share_rounded, size: 17),
                      label: const Text('مشاركة التقرير'),
                    ),
                    IconButton(
                      tooltip: 'تحديث السجل',
                      onPressed: loadHistory,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (history.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5EAF0)),
                ),
                child: const Text(
                  'لا توجد جلسات محفوظة لهذا المعرّف بعد. ستظهر الجلسات هنا تلقائيًا بعد التحليل.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
              )
            else
              ...history.take(6).map((s) {
                final isGood = s['data_quality'] == 'good';
                final dateStr =
                    (s['created_at'] ?? '').toString().split('T').first;
                return Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5EAF0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: isGood
                              ? const Color(0xFFD1FAE5)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          Icons.fitness_center_rounded,
                          size: 19,
                          color: isGood
                              ? const Color(0xFF065F46)
                              : const Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s['exercise_name'] ?? s['exercise_id'] ?? 'تمرين'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'التكرارات: ${s['repetitions'] ?? 0}  •  مدى الحركة: ${s['range_of_motion'] ?? '—'}°',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            dateStr.isEmpty ? 'الآن' : dateStr,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isGood ? 'ممتازة' : 'محدودة',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: isGood
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _stepHeader(String number, String title, IconData icon) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF0B6E68),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Icon(icon, color: const Color(0xFF0B6E68), size: 21),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildFooterDisclaimer() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Text(
        'تنبيه: هذا نموذج أولي تجريبي لمتابعة تمارين التأهيل المنزلي (فريق Zerox – شراع 2026)، ولا يُعد أداة تشخيص أو قرار علاجي.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
      ),
    );
  }
}

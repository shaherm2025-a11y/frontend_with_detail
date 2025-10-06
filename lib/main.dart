import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;   // ✅ استيراد path مع alias
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:flutter/services.dart';
import 'l10n/app_localizations.dart';
import 'utils/localization_helper.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ================= Database Helper =================

class DatabaseHelper {
  static String appLanguageCode = 'en';
  static Database? _database;
  static Map<int, dynamic> _jsonData = {}; // ✅ للويب فقط

  // ✅ فتح القاعدة في الأنظمة غير الويب
  static Future<Database> getDatabase() async {
    if (kIsWeb) throw Exception("Web uses JSON, not SQLite.");

    if (_database != null) return _database!;
    final dbPath = await databaseFactoryFfi.getDatabasesPath();
    final path = p.join(dbPath, 'plantix_final.db');
    _database = await databaseFactoryFfi.openDatabase(path);
    return _database!;
  }

  // ✅ تحميل بيانات JSON على الويب
  static Future<void> loadJson(String assetPath) async {
    if (!kIsWeb) return;
    final data = await rootBundle.loadString(assetPath);
    final list = json.decode(data) as List<dynamic>;
    _jsonData.clear();
    for (var crop in list) {
      _jsonData[crop['id']] = crop;
    }
    print("✅ JSON Loaded with ${_jsonData.length} crops");
  }

  // ✅ جلب المحاصيل (يدعم كل الأنظمة)
  static Future<List<Map<String, dynamic>>> getCrops() async {
    if (kIsWeb) return getCropsFromJson();
    final db = await getDatabase();
    return await db.query('crops');
  }

  // ✅ المراحل حسب المحصول (يدعم كل الأنظمة)
  static Future<List<Map<String, dynamic>>> getStagesByCrop(int cropId) async {
    if (kIsWeb) return getStagesByCropFromJson(cropId);
    final db = await getDatabase();
    return await db.query('stages', where: 'crop_id = ?', whereArgs: [cropId]);
  }

  // ✅ الأمراض حسب المرحلة والمحصول (يدعم كل الأنظمة)
  static Future<List<Map<String, dynamic>>> getDiseasesByCropAndStage(
      int cropId, int stageId) async {
    if (kIsWeb) return getDiseasesByCropAndStageFromJson(cropId, stageId);
    final db = await getDatabase();
    return await db.query(
      'diseases',
      where: 'crop_id = ? AND stage_id = ?',
      whereArgs: [cropId, stageId],
    );
  }

  // 🌐================== JSON للويب ==================
  static Future<List<Map<String, dynamic>>> getCropsFromJson() async {
    return _jsonData.values.map((c) => {
          'id': c['id'],
          'name': appLanguageCode == 'ar' ? c['name'] : c['name_en'],
          'name_en': c['name_en'],
        }).toList();
  }

  static Future<List<Map<String, dynamic>>> getStagesByCropFromJson(
      int cropId) async {
    final crop = _jsonData[cropId];
    if (crop == null) return [];
    final stages = crop['stages'] as List<dynamic>;
    return stages.map((s) => {
          'id': s['id'],
          'name': appLanguageCode == 'ar' ? s['name'] : s['name_en'],
          'diseases': s['diseases'],
        }).toList();
  }

  static Future<List<Map<String, dynamic>>>
      getDiseasesByCropAndStageFromJson(int cropId, int stageId) async {
    final stages = await getStagesByCropFromJson(cropId);
    final stage =
        stages.firstWhere((s) => s['id'] == stageId, orElse: () => {});
    if (stage.isEmpty) return [];
    final diseases = stage['diseases'] as List<dynamic>;
    return diseases.map((d) => {
          'id': d['id'],
          'name': appLanguageCode == 'ar' ? d['name'] : d['name_en'],
          'default_image': d['default_image'],
          'symptoms': appLanguageCode == 'ar' ? d['symptoms'] : d['symptoms_en'],
          'cause': appLanguageCode == 'ar' ? d['cause'] : d['cause_en'],
          'preventive_measures': (appLanguageCode == 'ar'
                  ? d['preventive_measures']
                  : d['preventive_measures_en'])
              .join(", "),
          'chemical_treatment': appLanguageCode == 'ar'
              ? d['chemical_treatment']
              : d['chemical_treatment_en'],
          'alternative_treatment': appLanguageCode == 'ar'
              ? d['alternative_treatment']
              : d['alternative_treatment_en'],
        }).toList();
  }
}

// ================== Main App ==================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    await DatabaseHelper.loadJson("assets/plant_relational.json");
  } else if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Locale _locale = const Locale('en');

  void _setLocale(Locale locale) {
    setState(() {
      _locale = locale;
      DatabaseHelper.appLanguageCode = locale.languageCode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Plant Diagnosis',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.green, fontFamily: 'Arial'),
      locale: _locale,
      supportedLocales: const [Locale('en', ''), Locale('ar', '')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SplashScreen(onLocaleChange: _setLocale),
    );
  }
}
// شاشة البداية (Splash) = القائمة الرئيسية

class SplashScreen extends StatefulWidget {
  final Function(Locale) onLocaleChange;
  const SplashScreen({required this.onLocaleChange, Key? key}) : super(key: key);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  late AnimationController _buttonsController;
  late List<Animation<Offset>> _slideAnimations;

  @override
  void initState() {
    super.initState();

    // 🎬 شعار التطبيق
    _logoController =
        AnimationController(vsync: this, duration: const Duration(seconds: 2));
    _fadeAnimation =
        CurvedAnimation(parent: _logoController, curve: Curves.easeIn);
    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoController.forward();

    // 🪄 حركة الأزرار
    _buttonsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _slideAnimations = List.generate(5, (index) {
      final start = index * 0.1;
      final end = start + 0.5;
      return Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(
        parent: _buttonsController,
        curve: Interval(start, end, curve: Curves.easeOut),
      ));
    });

    _buttonsController.forward();
  }

  @override
  void dispose() {
    _logoController.dispose();
    _buttonsController.dispose();
    super.dispose();
  }

  Widget _buildAnimatedButton({
    required String text,
    required IconData icon,
    required VoidCallback onPressed,
    required Animation<Offset> animation,
  }) {
    return SlideTransition(
      position: animation,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green[200],
            foregroundColor: Colors.black87,
            minimumSize: const Size(double.infinity, 55),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 2,
          ),
          onPressed: onPressed,
          icon: Icon(icon, size: 22),
          label: Text(
            text,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFE8F5E9), Color(0xFFFFFFFF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 🌿 شعار التطبيق
                    CircleAvatar(
                      radius: 70,
                      backgroundColor: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child:
                            Image.asset("assets/logo.png", fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 30),

                    // 👋 نص الترحيب
                    Text(
                      t.welcomeText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 35),

                    // 🌱 التشخيص
                    _buildAnimatedButton(
                      text: t.diagnosePlant,
                      icon: Icons.search,
                      onPressed: () {
                        Navigator.push(context,
                            MaterialPageRoute(builder: (_) => DiagnosisPage()));
                      },
                      animation: _slideAnimations[0],
                    ),

                    // 🐛 الآفات والأمراض
                    _buildAnimatedButton(
                      text: t.pestsDiseases,
                      icon: Icons.bug_report,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const PestsDiseasesPage()),
                        );
                      },
                      animation: _slideAnimations[1],
                    ),

                    // 📘 التوعية
                    _buildAnimatedButton(
                      text: t.awarenessGuide,
                      icon: Icons.menu_book,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => AwarenessPage()),
                        );
                      },
                      animation: _slideAnimations[2],
                    ),

                    // 👨‍🌾 الخبراء
                    _buildAnimatedButton(
                      text: t.contactExperts,
                      icon: Icons.person,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => ExpertsPage()),
                        );
                      },
                      animation: _slideAnimations[3],
                    ),

                    // 🌍 تغيير اللغة
                    _buildAnimatedButton(
                      text: t.changeLanguage,
                      icon: Icons.language,
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => AlertDialog(
                            title: Text(t.changeLanguage),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  leading: const Icon(Icons.language),
                                  title: const Text('English'),
                                  onTap: () {
                                    widget.onLocaleChange(const Locale('en'));
                                    Navigator.pop(context);
                                  },
                                ),
                                ListTile(
                                  leading: const Icon(Icons.language),
                                  title: const Text('العربية'),
                                  onTap: () {
                                    widget.onLocaleChange(const Locale('ar'));
                                    Navigator.pop(context);
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      animation: _slideAnimations[4],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ================== Diagnosis Page ==================
class DiagnosisPage extends StatefulWidget {
  const DiagnosisPage({Key? key}) : super(key: key);

  @override
  State<DiagnosisPage> createState() => _DiagnosisPageState();
}

class _DiagnosisPageState extends State<DiagnosisPage> {
  File? _imageFile;
  Uint8List? _webImage;
  String? _disease;
  String? _treatment;
  double? _confidence;

  final picker = ImagePicker();
  bool _loading = false;

  // 📌 اختيار صورة
  Future<void> pickImage() async {
    if (kIsWeb) {
      final pickedFile = await picker.pickImage(source: ImageSource.gallery);
      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        setState(() => _webImage = bytes);
        await diagnosePlant(bytes, pickedFile.name);
      }
    } else {
      final pickedFile = await picker.pickImage(source: ImageSource.camera);
      if (pickedFile != null) {
        final file = File(pickedFile.path);
        setState(() => _imageFile = file);
        await diagnosePlant(await file.readAsBytes(), pickedFile.name);
      }
    }
  }

  // 📌 API
  Future<void> diagnosePlant(Uint8List imageBytes, String filename) async {
    final uri = Uri.parse('https://mohashaher-backend-fastapi.hf.space/predict'); // عدّل الرابط
    final request = http.MultipartRequest('POST', uri);

    request.files.add(http.MultipartFile.fromBytes(
      'file',
      imageBytes,
      filename: filename,
    ));

    setState(() => _loading = true);

    try {
      final response = await request.send();
      if (response.statusCode == 200) {
        final respStr = await response.stream.bytesToString();
		print("📌 Status: ${response.statusCode}");
        print("📌 Response: $respStr");
        final data = json.decode(respStr);
        final diseaseId = data['disease_id'] as String?;
        final conf = (data['confidence'] as num?)?.toDouble();
        final diseaseMap = LocalizationHelper.getDiseaseMap(context);
        setState(() {
          _confidence = conf;
          _disease = diseaseId != null ? diseaseMap[diseaseId] : null;
          _treatment = diseaseId != null ? diseaseMap["${diseaseId}_treatment"] : null;
        });
      } else {
        setState(() {
          _disease = "Error: ${response.statusCode}";
          _treatment = null;
          _confidence = null;
        });
      }
    } catch (e, stacktrace) {
      print("❌ Error: $e");
      print("📌 Stacktrace: $stacktrace");
      setState(() {
        _disease = "Error: $e";
        _treatment = null;
        _confidence = null;
      });
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final isWide = MediaQuery.of(context).size.width > 600;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text(loc.diagnosePlant),
        centerTitle: true,
        elevation: 2,
        backgroundColor: Colors.green[700],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // زر اختيار صورة
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green[600],
                    foregroundColor: Colors.white,
                    minimumSize: Size(isWide ? 250 : double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: pickImage,
                  icon: const Icon(Icons.add_a_photo, size: 22),
                  label: Text(
                    loc.selectImage,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                const SizedBox(height: 20),

                // صورة مختارة
                if (_imageFile != null || _webImage != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: _imageFile != null
                        ? Image.file(_imageFile!, height: 220, fit: BoxFit.cover)
                        : Image.memory(_webImage!, height: 220, fit: BoxFit.cover),
                  ),
                const SizedBox(height: 20),

                // تحميل
                if (_loading) const CircularProgressIndicator(color: Colors.green),

                // النتائج
                if (_disease != null && !_loading)
                  Card(
                    color: Colors.green[50],
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("${loc.result}: $_disease",
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: _disease!.toLowerCase().contains("error")
                                      ? Colors.red
                                      : Colors.green[800])),
                          const SizedBox(height: 10),
                          if (_confidence != null)
                            Text(
                              "${(_confidence!).toStringAsFixed(1)}% ${loc.confidence}",
                              style: const TextStyle(color: Colors.black54),
                            ),
                          const SizedBox(height: 10),
                          if (_treatment != null)
                            Text("${loc.treatment}: $_treatment",
                                style: const TextStyle(
                                    fontSize: 16, color: Colors.black87)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ================== Experts Page ==================
class ExpertsPage extends StatelessWidget {
  const ExpertsPage({Key? key}) : super(key: key);
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(t.experts)),
      body: Center(child: Text(t.expertsPlaceholder)),
    );
  }
}
// ================== Pests & Diseases Page ==================



class PestsDiseasesPage extends StatefulWidget {
  const PestsDiseasesPage({Key? key}) : super(key: key);

  @override
  State<PestsDiseasesPage> createState() => _PestsDiseasesPageState();
}

class _PestsDiseasesPageState extends State<PestsDiseasesPage> {
  List<Map<String, dynamic>> crops = [];
  int? selectedCropId;
  List<Map<String, dynamic>> stages = [];
  Map<int, List<Map<String, dynamic>>> stageDiseases = {};

  @override
  void initState() {
    super.initState();
    _loadCrops();
  }

  Future<void> _loadCrops() async {
    final data = kIsWeb
        ? await DatabaseHelper.getCropsFromJson()
        : await DatabaseHelper.getCrops();
    setState(() => crops = data);
  }

  Future<void> _loadStages(int cropId) async {
    final data = kIsWeb
        ? await DatabaseHelper.getStagesByCropFromJson(cropId)
        : await DatabaseHelper.getStagesByCrop(cropId);
    setState(() {
      stages = data;
      stageDiseases.clear();
    });

    for (var stage in data) {
      final diseases = kIsWeb
          ? await DatabaseHelper.getDiseasesByCropAndStageFromJson(
              cropId, stage['id'])
          : await DatabaseHelper.getDiseasesByCropAndStage(cropId, stage['id']);
      setState(() => stageDiseases[stage['id']] = diseases);
    }
  }

  void _openDiseaseDetails(Map<String, dynamic> disease) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DiseaseDetailsPage(disease: disease),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(t.pestsDiseases)),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<int>(
              decoration: InputDecoration(
                labelText: t.selectCrop,
                border: const OutlineInputBorder(),
              ),
              value: selectedCropId,
              items: crops.map((crop) {
                final cropName =
                    Localizations.localeOf(context).languageCode == 'ar'
                        ? crop['name']
                        : crop['name_en'];
                final imageName =
                    crop['name_en']?.toString().toLowerCase() ?? '';

                return DropdownMenuItem<int>(
                  value: crop['id'],
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/plantix_icons/$imageName.jpg',
                        width: 40,
                        height: 40,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.image_not_supported, size: 24),
                      ),
                      const SizedBox(width: 8),
                      Text(cropName),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  selectedCropId = value;
                  if (value != null) _loadStages(value);
                });
              },
            ),
            const SizedBox(height: 20),

            Expanded(
              child: selectedCropId == null
                  ? Center(child: Text(t.selectCropFirst))
                  : ListView.builder(
                      itemCount: stages.length,
                      itemBuilder: (context, i) {
                        final stage = stages[i];
                        final diseases = stageDiseases[stage['id']] ?? [];

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(thickness: 1, color: Colors.grey),
                            Text(
                              stage['name'],
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            const SizedBox(height: 10),
                            diseases.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Text(
                                      t.noDiseasesFound,
                                      style:
                                          const TextStyle(color: Colors.grey),
                                    ),
                                  )
                                : GridView.builder(
  shrinkWrap: true,
  physics: const NeverScrollableScrollPhysics(),
  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 5,
    mainAxisSpacing: 20,
    crossAxisSpacing: 25,
    childAspectRatio: 2,
  ),
  itemCount: diseases.length,
  itemBuilder: (context, j) {
    final disease = diseases[j];
    return GestureDetector(
      onTap: () => _openDiseaseDetails(disease),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/disease_images/${disease['default_image']}',
                width: 80,
                height: 80,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.bug_report, size: 40),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                disease['name'] ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.w500, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  },
),

                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============= صفحة تفاصيل الأمراض =============


class DiseaseDetailsPage extends StatelessWidget {
  final Map<String, dynamic> disease;

  const DiseaseDetailsPage({Key? key, required this.disease}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(disease['name'] ?? 'Disease')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (disease['default_image'] != null)
              Center(
                child: Image.asset(
                  'assets/disease_images/${disease['default_image']}',
                  height: 250,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.image_not_supported, size: 80),
                ),
              ),
            const SizedBox(height: 20),
            _buildSection(t.cause, disease['cause']),
            _buildSection(t.symptoms, disease['symptoms']),
            _buildSection(t.preventiveMeasures, disease['preventive_measures']),
            _buildSection(t.chemicalTreatment, disease['chemical_treatment']),
            _buildSection(
                t.alternativeTreatment, disease['alternative_treatment']),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String? content) {
    if (content == null || content.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(content, style: const TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}

// ============= صفحة التوعية =============
class AwarenessPage extends StatelessWidget {
  const AwarenessPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(t.awarenessGuide)),
      body: const Center(child: Text("صفحة التوعية")),
    );
  }
}


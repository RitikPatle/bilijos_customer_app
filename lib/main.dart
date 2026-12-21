import 'dart:async';
import 'dart:convert';
import 'package:country_code_picker/country_code_picker.dart';
import 'package:customer/app/splash_screen.dart';
import 'package:customer/constant/constant.dart';
import 'package:customer/controllers/global_setting_controller.dart';
import 'package:customer/firebase_options.dart';
import 'package:customer/models/language_model.dart';
import 'package:customer/services/database_helper.dart';
import 'package:customer/services/localization_service.dart';
import 'package:customer/themes/styles.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:customer/utils/dynamic_traslator.dart';
import 'package:customer/utils/fire_store_utils.dart';
import 'package:customer/utils/preferences.dart';
import 'package:customer/utils/translation_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Constant;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize Firebase app depending on environment
  // Initialize the correct Firebase app
  FirebaseApp firebaseApp = await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  if (currentEnv == FirebaseEnv.defaultDb) {
    // Initialize FirestoreUtils with default DB
    FireStoreUtils.instance.init(firebaseApp);
  } else {
    FireStoreUtils.instance.init(firebaseApp, databaseId: 'staging'); // pass databaseId if named DB
  }

  await FirebaseAppCheck.instance.activate(
    webProvider: ReCaptchaV3Provider('recaptcha-v3-site-key'),
    androidProvider: AndroidProvider.playIntegrity,
    appleProvider: AppleProvider.appAttest,
  );

  DatabaseHelper.instance;
  await Preferences.initPref();
  // _initLanguage();
  runApp(
    const MyApp(),
  );
}

// Future<void> _initLanguage() async {
//   final storedLang = Preferences.getString(Preferences.languageCodeKey);

//   if (storedLang.isEmpty) {
//     final defaultLang = LanguageModel(
//       slug: "en",
//       isRtl: false,
//       title: "english",
//     );
//     await Preferences.setString(
//       Preferences.languageCodeKey,
//       jsonEncode(defaultLang.toJson()),
//     );
//   }
//   final language = Constant.getLanguage(); // from SharedPreferences
//   DynamicTranslator.setLanguage(language.slug ?? 'en');

//   /// ✅ Notify ML translator
//   DynamicTranslator.clearCache();
//   TranslationNotifier.notify();
// }

/// Tracks app visits for both signed-in customers and Guest/Skip users.
/// Uses the already-initialized FireStoreUtils database (including staging).
class CustomerVisitorTracker {
  CustomerVisitorTracker._();
  static final CustomerVisitorTracker instance = CustomerVisitorTracker._();

  static const String _visitorIdKey = 'biljos_visitor_id_v1';
  Timer? _heartbeat;
  bool _running = false;
  String? _visitorId;
  String? _uid;
  String _visitorType = 'guest';
  String _displayName = 'Guest';

  Future<void> start() async {
    if (_running) return;
    _running = true;
    _visitorId = Preferences.getString(_visitorIdKey);
    if (_visitorId == null || _visitorId!.isEmpty) {
      _visitorId = const Uuid().v4();
      await Preferences.setString(_visitorIdKey, _visitorId!);
    }
    await _identifyVisitor();
    await _recordVisitIfNeeded();
    await _sendHeartbeat();
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      _sendHeartbeat();
    });
  }

  Future<void> _identifyVisitor() async {
    final authUser = FirebaseAuth.instance.currentUser;
    if (authUser == null) return;
    try {
      final userDoc = await FireStoreUtils.fireStore.collection('users').doc(authUser.uid).get();
      final data = userDoc.data();
      if (userDoc.exists && data != null && data['role'] == 'customer') {
        _uid = authUser.uid;
        _visitorType = 'customer';
        final first = (data['firstName'] ?? '').toString().trim();
        final last = (data['lastName'] ?? '').toString().trim();
        final full = (data['fullName'] ?? '').toString().trim();
        _displayName = ('$first $last').trim();
        if (_displayName.isEmpty) _displayName = full.isEmpty ? 'Customer' : full;
      }
    } catch (e) {
      debugPrint('Visitor identify error: $e');
    }
  }

  Future<void> _recordVisitIfNeeded() async {
    try {
      final now = DateTime.now();
      final dayKey = '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final visitRef = FireStoreUtils.fireStore.collection('customer_visits').doc('${dayKey}_$_visitorId');
      await FireStoreUtils.fireStore.runTransaction((transaction) async {
        final existing = await transaction.get(visitRef);
        if (!existing.exists) {
          transaction.set(visitRef, {
            'visitorId': _visitorId,
            'uid': _uid,
            'visitorType': _visitorType,
            'displayName': _displayName,
            'dayKey': dayKey,
            'visitedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      debugPrint('Visitor visit record error: $e');
    }
  }

  Future<void> _sendHeartbeat() async {
    if (!_running || _visitorId == null) return;
    try {
      await FireStoreUtils.fireStore.collection('customer_presence').doc(_visitorId).set({
        'visitorId': _visitorId,
        'uid': _uid,
        'visitorType': _visitorType,
        'displayName': _displayName,
        'isForeground': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Visitor heartbeat error: $e');
    }
  }

  Future<void> setForeground(bool foreground) async {
    if (!_running || _visitorId == null) return;
    if (foreground) {
      await _identifyVisitor();
      await _recordVisitIfNeeded();
      await _sendHeartbeat();
      _heartbeat ??= Timer.periodic(const Duration(seconds: 30), (_) => _sendHeartbeat());
    } else {
      _heartbeat?.cancel();
      _heartbeat = null;
      try {
        await FireStoreUtils.fireStore.collection('customer_presence').doc(_visitorId).set({
          'isForeground': false,
          'lastSeenAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Visitor offline update error: $e');
      }
    }
  }

  void dispose() {
    _running = false;
    _heartbeat?.cancel();
    _heartbeat = null;
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  DarkThemeProvider themeChangeProvider = DarkThemeProvider();

  @override
  void initState() {
    getCurrentAppTheme();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      CustomerVisitorTracker.instance.start();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Preferences.getString(Preferences.languageCodeKey).toString().isNotEmpty) {
        LanguageModel languageModel = Constant.getLanguage();
        LocalizationService().changeLocale(languageModel.slug.toString());
      } else {
        LanguageModel languageModel = LanguageModel(slug: "en", isRtl: false, title: "English");
        Preferences.setString(Preferences.languageCodeKey, jsonEncode(languageModel.toJson()));
        LocalizationService().changeLocale(languageModel.slug.toString());
      }
    });
    super.initState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    getCurrentAppTheme();
    CustomerVisitorTracker.instance.setForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    CustomerVisitorTracker.instance.dispose();
    super.dispose();
  }

  void getCurrentAppTheme() async {
    themeChangeProvider.darkTheme = await themeChangeProvider.darkThemePreference.getTheme();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        return themeChangeProvider;
      },
      child: Consumer<DarkThemeProvider>(
        builder: (context, value, child) {
          return GetMaterialApp(
            title: 'Biljos Customer',
            debugShowCheckedModeBanner: false,
            theme: Styles.themeData(
                themeChangeProvider.darkTheme == 0
                    ? true
                    : themeChangeProvider.darkTheme == 1
                    ? false
                    : false,
                context),
            localizationsDelegates: const [
              CountryLocalizations.delegate,
            ],
            locale: LocalizationService.locale,
            fallbackLocale: LocalizationService.locale,
            translations: LocalizationService(),
            builder: EasyLoading.init(),
            home: GetBuilder<GlobalSettingController>(
              init: GlobalSettingController(),
              builder: (context) {
                return const SplashScreen();
              },
            ),
          );
        },
      ),
    );
  }
}

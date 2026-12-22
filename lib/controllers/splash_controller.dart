
import 'dart:async';
import 'dart:developer';

import 'package:customer/app/auth_screen/login_screen.dart';
import 'package:customer/app/dash_board_screens/dash_board_screen.dart';
import 'package:customer/app/force_update_screen.dart';
import 'package:customer/app/help_support_screen/help_support_screen.dart';
import 'package:customer/app/location_permission_screen/location_permission_screen.dart';
import 'package:customer/app/maintenance_mode_screen/maintenance_mode_screen.dart';
import 'package:customer/app/on_boarding_screen.dart';
import 'package:customer/constant/constant.dart';
import 'package:customer/models/user_model.dart';
import 'package:customer/utils/fire_store_utils.dart';
import 'package:customer/utils/notification_service.dart';
import 'package:customer/utils/preferences.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show DocumentSnapshot;
import 'package:package_info_plus/package_info_plus.dart';

class SplashController extends GetxController {
  Timer? _splashTimer;

  bool _isRedirecting = false;

  static const String _configCollection = 'app_config';
  static const String _configDocument = 'customer_app';

  static const String _defaultPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.biljos.official.food';

  // Minimum time the splash animation stays visible (the animation itself takes 1.2s).
  static const Duration _minSplashDuration = Duration(seconds: 2);

  // The two startup reads are started as soon as the splash appears, so they run while the splash
  // is showing instead of after it. They are consumed once; a re-check (retry) fetches fresh data.
  Future<DocumentSnapshot<Map<String, dynamic>>>? _prefetchedConfig;
  Future<bool>? _prefetchedMaintenance;

  Future<DocumentSnapshot<Map<String, dynamic>>> _fetchConfig() {
    return FireStoreUtils.fireStore
        .collection(_configCollection)
        .doc(_configDocument)
        .get()
        .timeout(const Duration(seconds: 15));
  }

  @override
  void onInit() {
    super.onInit();

    final config = _fetchConfig();
    config.ignore(); // a failure is handled where the result is awaited, not as an unhandled error
    _prefetchedConfig = config;
    _prefetchedMaintenance = FireStoreUtils.isMaintenanceMode();

    _splashTimer = Timer(
      _minSplashDuration,
      redirectScreen,
    );
  }

  @override
  void onClose() {
    _splashTimer?.cancel();
    super.onClose();
  }

  // FORCE UPDATE CHECK
  Future<bool> checkForceUpdate() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();

      final int currentBuild =
          int.tryParse(packageInfo.buildNumber) ?? 0;

      final prefetched = _prefetchedConfig;
      _prefetchedConfig = null;
      final configSnapshot = await (prefetched ?? _fetchConfig());

      // If configuration document does not exist,
      // allow normal app startup.
      if (!configSnapshot.exists) {
        return false;
      }

      final data = configSnapshot.data();

      if (data == null) {
        return false;
      }

      final bool forceUpdateEnabled =
          data['forceUpdateEnabled'] == true;

      final int minimumRequiredBuild =
          int.tryParse(
            data['minimumRequiredBuild']?.toString() ?? '0',
          ) ??
              0;

      final String latestVersion =
      (data['latestVersion'] ?? '').toString();

      final String updateMessage =
      (data['updateMessage'] ??
          'A new version of Biljos is available. Please update to continue.')
          .toString();

      final String playStoreUrl =
      (data['playStoreUrl'] ?? _defaultPlayStoreUrl).toString();

      final bool updateRequired =
          forceUpdateEnabled &&
              minimumRequiredBuild > 0 &&
              currentBuild < minimumRequiredBuild;

      if (updateRequired) {
        Get.offAll(
              () => ForceUpdateScreen(
            latestVersion: latestVersion,
            updateMessage: updateMessage,
            playStoreUrl: playStoreUrl,
            onRecheck: redirectScreen,
          ),
        );

        return true;
      }

      return false;
    } catch (e, stackTrace) {
      log(
        'Force update check failed: $e',
        stackTrace: stackTrace,
      );

      // If update configuration cannot be verified,
      // show retry screen instead of entering the app.
      Get.offAll(
            () => ForceUpdateScreen(
          latestVersion: '',
          updateMessage: '',
          playStoreUrl: _defaultPlayStoreUrl,
          configError: true,
          onRecheck: redirectScreen,
        ),
      );

      return true;
    }
  }

  // MAIN APP REDIRECTION
  Future<void> redirectScreen() async {
    if (_isRedirecting) return;

    _isRedirecting = true;

    try {
      // Step 1: Check force update before everything else.
      final bool updateBlocked = await checkForceUpdate();

      if (updateBlocked) {
        _prefetchedMaintenance = null; // a later re-check must read fresh data
        return;
      }

      // Step 2: Existing maintenance mode check.
      final prefetchedMaintenance = _prefetchedMaintenance;
      _prefetchedMaintenance = null;
      if (await (prefetchedMaintenance ?? FireStoreUtils.isMaintenanceMode()) == true) {
        Get.offAll(() => MaintenanceModeScreen());
        return;
      }

      // Step 3: Existing notification and onboarding logic.
      if (Preferences.getBoolean(
        Preferences.isClickOnNotification,
      ) !=
          true) {
        if (Preferences.getBoolean(
          Preferences.isFinishOnBoardingKey,
        ) ==
            false) {
          Get.offAll(const OnBoardingScreen());
        } else {
          bool isLogin = await FireStoreUtils.isLogin();

          if (isLogin == true) {
            await FireStoreUtils
                .getUserProfile(FireStoreUtils.getCurrentUid())
                .then((value) async {
              if (value != null) {
                UserModel userModel = value;

                log(userModel.toJson().toString());

                if (userModel.role == Constant.userRoleCustomer) {
                  if (userModel.active == true) {
                    userModel.fcmToken =
                    await NotificationService.getToken();

                    await FireStoreUtils.updateUser(userModel);

                    RemoteMessage? initialMessage =
                    await FirebaseMessaging.instance.getInitialMessage();

                    if (initialMessage != null &&
                        initialMessage.data['type'] != null) {
                      // Existing notification routing.
                    } else if (userModel.shippingAddress != null &&
                        userModel.shippingAddress!.isNotEmpty) {
                      if (userModel.shippingAddress!
                          .where((element) => element.isDefault == true)
                          .isNotEmpty) {
                        Constant.selectedLocation = userModel
                            .shippingAddress!
                            .where((element) => element.isDefault == true)
                            .single;
                      } else {
                        Constant.selectedLocation =
                            userModel.shippingAddress!.first;
                      }

                      Get.offAll(const DashBoardScreen());
                    } else {
                      Get.offAll(const LocationPermissionScreen());
                    }
                  } else {
                    await FirebaseAuth.instance.signOut();
                    Get.offAll(const LoginScreen());
                  }
                } else {
                  await FirebaseAuth.instance.signOut();
                  Get.offAll(const LoginScreen());
                }
              } else {
                Get.offAll(const LoginScreen());
              }
            });
          } else {
            await FirebaseAuth.instance.signOut();
            Get.offAll(const LoginScreen());
          }
        }
      } else {
        Get.to(
          HelpSupportScreen(
            isNavigateViaNotification: true,
          ),
        );
      }
    } catch (e, stackTrace) {
      log(
        'Splash redirect failed: $e',
        stackTrace: stackTrace,
      );

      Get.offAll(const LoginScreen());
    } finally {
      _isRedirecting = false;
    }
  }
}

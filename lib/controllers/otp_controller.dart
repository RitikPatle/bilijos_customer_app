import 'dart:async';

import 'package:customer/constant/show_toast_dialog.dart';
import 'package:customer/services/two_factor_otp_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

class OtpController extends GetxController {
  Rx<PinInputController> otpController = PinInputController().obs;

  RxString countryCode = "".obs;
  RxString countryISOCode = "".obs;
  RxString phoneNumber = "".obs;
  RxString verificationId = "".obs;
  RxInt resendToken = 0.obs;
  RxBool isLoading = true.obs;

  /// true when this OTP session was started through 2factor.in (Cloud Function).
  bool useTwoFactor = false;

  /// Set by [verifyAndSignIn] on the 2factor.in path (server knows if the account is new).
  bool? serverIsNewUser;

  // ---- "Send Again" protection (stops accidental/abusive repeat SMS) ----
  /// TEMPORARY: false = no cap on the number of resends (the 30s countdown is always active).
  static const bool resendLimitsEnabled = false;
  static const int resendCooldownSeconds = 30;
  static const int maxResends = 3;

  /// Seconds left before "Send Again" works again. 0 = ready.
  RxInt resendCooldown = 0.obs;
  int _resendCount = 0;
  bool _isSending = false;
  Timer? _cooldownTimer;

  @override
  void onInit() {
    getArgument();
    // An OTP was just sent from the previous screen, so "Send Again" starts on cooldown.
    _startCooldown();
    super.onInit();
  }

  @override
  void onClose() {
    _cooldownTimer?.cancel();
    super.onClose();
  }

  /// Starts the 30 → 0 countdown. Called only after an OTP was actually sent. The remaining time is
  /// derived from an end time, so it stays correct if the app was in the background.
  void _startCooldown() {
    if (isClosed) return; // a late callback must not start a timer after the screen is gone
    _cooldownTimer?.cancel();
    final endsAt = DateTime.now().add(const Duration(seconds: resendCooldownSeconds));
    resendCooldown.value = resendCooldownSeconds;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = (endsAt.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      if (left <= 0) {
        resendCooldown.value = 0;
        t.cancel();
      } else {
        resendCooldown.value = left;
      }
    });
  }

  getArgument() async {
    dynamic argumentData = Get.arguments;
    if (argumentData != null) {
      countryCode.value = argumentData['countryCode'];
      countryISOCode.value = argumentData['countryISOCode'];
      phoneNumber.value = argumentData['phoneNumber'];
      verificationId.value = argumentData['verificationId'];
      useTwoFactor = argumentData['useTwoFactor'] == true;
    }
    isLoading.value = false;
    update();
  }

  /// Checks the code and signs in to Firebase. Returns the same UserCredential type as before,
  /// so the caller's existing logic is unchanged.
  Future<UserCredential> verifyAndSignIn() async {
    final code = otpController.value.text;
    if (useTwoFactor) {
      final result = await TwoFactorOtpService.verifyOtp(sessionId: verificationId.value, otp: code);
      serverIsNewUser = result.isNewUser;
      return FirebaseAuth.instance.signInWithCustomToken(result.token);
    }
    serverIsNewUser = null;
    final credential = PhoneAuthProvider.credential(verificationId: verificationId.value, smsCode: code);
    return FirebaseAuth.instance.signInWithCredential(credential);
  }

  /// "Send Again". Ignored while a send is running, during the cooldown, or after [maxResends].
  Future<bool> sendOTP() async {
    if (_isSending || resendCooldown.value > 0) return false;
    if (resendLimitsEnabled && _resendCount >= maxResends) {
      ShowToastDialog.showToast("Maximum resend limit reached. Please go back and try again later.");
      return false;
    }
    _isSending = true;
    _resendCount++;
    try {
      return await _sendOTPNow();
    } finally {
      _isSending = false;
    }
  }

  Future<bool> _sendOTPNow() async {
    if (useTwoFactor) {
      try {
        verificationId.value = await TwoFactorOtpService.sendOtp(countryCode.value + phoneNumber.value);
        ShowToastDialog.showToast("OTP sent");
        _startCooldown();
        return true;
      } on TwoFactorOtpException catch (e) {
        ShowToastDialog.showToast(e.message);
      } catch (_) {
        ShowToastDialog.showToast("Something went wrong. Please try again.");
      }
      return false;
    }
    // verifyPhoneNumber returns before its callbacks run, so wait for the outcome. That keeps the
    // in-flight guard closed until the OTP is sent or fails, and the countdown starts only on success.
    final done = Completer<bool>();
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: countryCode.value + phoneNumber.value,
      verificationCompleted: (PhoneAuthCredential credential) {
        if (!done.isCompleted) done.complete(true);
      },
      verificationFailed: (FirebaseAuthException e) {
        ShowToastDialog.showToast(e.code == 'invalid-phone-number' ? "invalid_phone_number" : (e.message ?? "Could not send OTP. Please try again."));
        if (!done.isCompleted) done.complete(false);
      },
      codeSent: (String verificationId0, int? resendToken0) async {
        verificationId.value = verificationId0;
        resendToken.value = resendToken0 ?? resendToken.value;
        ShowToastDialog.showToast("OTP sent");
        _startCooldown();
        if (!done.isCompleted) done.complete(true);
      },
      timeout: const Duration(seconds: 25),
      forceResendingToken: resendToken.value,
      codeAutoRetrievalTimeout: (String verificationId0) {
        verificationId0 = verificationId.value;
        if (!done.isCompleted) done.complete(false);
      },
    );
    return done.future.timeout(const Duration(seconds: 40), onTimeout: () => false);
  }
}

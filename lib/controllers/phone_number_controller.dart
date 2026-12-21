import 'package:customer/app/auth_screen/otp_screen.dart';
import 'package:customer/constant/constant.dart';
import 'package:customer/constant/show_toast_dialog.dart';
import 'package:customer/services/two_factor_otp_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:get/get.dart';

class PhoneNumberController extends GetxController {
  Rx<TextEditingController> phoneNUmberEditingController = TextEditingController().obs;
  Rx<TextEditingController> countryCodeEditingController = TextEditingController(text: Constant.defaultCountryCode).obs;
  Rx<TextEditingController> countryISOCodeEditingController = TextEditingController(text: Constant.defaultCountryCode).obs;

  bool _isSending = false;

  /// Basic sanity check so obviously wrong numbers never trigger a paid SMS.
  /// India (+91): exactly 10 digits starting 6-9. Other countries: digits only, 4-14 long.
  bool _isValidNumber(String countryCode, String number) {
    if (!RegExp(r'^\d+$').hasMatch(number)) return false;
    if (countryCode.trim() == '+91') return RegExp(r'^[6-9]\d{9}$').hasMatch(number);
    return number.length >= 4 && number.length <= 14;
  }

  Future<void> sendCode() async {
    if (_isSending) return; // ignore double-taps
    final number = phoneNUmberEditingController.value.text.trim();
    if (!_isValidNumber(countryCodeEditingController.value.text, number)) {
      ShowToastDialog.showToast("Please enter a valid mobile number");
      return;
    }
    phoneNUmberEditingController.value.text = number; // send exactly what was validated
    _isSending = true;
    try {
      await _sendCode();
    } finally {
      _isSending = false;
    }
  }

  Future<void> _sendCode() async {
    ShowToastDialog.showLoader("Please wait");
    if (TwoFactorOtpService.shouldUse(countryCodeEditingController.value.text)) {
      await _sendCodeViaTwoFactor();
      return;
    }
    await FirebaseAuth.instance
        .verifyPhoneNumber(
            phoneNumber: countryCodeEditingController.value.text + phoneNUmberEditingController.value.text,
            verificationCompleted: (PhoneAuthCredential credential) {},
            verificationFailed: (FirebaseAuthException e) {
              debugPrint("FirebaseAuthException--->${e.message}");
              ShowToastDialog.closeLoader();
              if (e.code == 'invalid-phone-number') {
                ShowToastDialog.showToast("invalid_phone_number");
              } else {
                ShowToastDialog.showToast(e.message);
              }
            },
            codeSent: (String verificationId, int? resendToken) {
              ShowToastDialog.closeLoader();
              Get.to(const OtpScreen(), arguments: {
                "countryCode": countryCodeEditingController.value.text,
                "countryISOCode": countryISOCodeEditingController.value.text,
                "phoneNumber": phoneNUmberEditingController.value.text,
                "verificationId": verificationId,
              });
            },
            codeAutoRetrievalTimeout: (String verificationId) {})
        .catchError((error) {
      debugPrint("catchError--->$error");
      ShowToastDialog.closeLoader();
      ShowToastDialog.showToast("multiple_time_request");
    });
  }

  /// OTP through 2factor.in (Cloud Function). Same screens and arguments as the Firebase flow;
  /// `verificationId` carries the 2factor.in session id.
  Future<void> _sendCodeViaTwoFactor() async {
    try {
      final sessionId = await TwoFactorOtpService.sendOtp(
        countryCodeEditingController.value.text + phoneNUmberEditingController.value.text,
      );
      ShowToastDialog.closeLoader();
      Get.to(const OtpScreen(), arguments: {
        "countryCode": countryCodeEditingController.value.text,
        "countryISOCode": countryISOCodeEditingController.value.text,
        "phoneNumber": phoneNUmberEditingController.value.text,
        "verificationId": sessionId,
        "useTwoFactor": true,
      });
    } on TwoFactorOtpException catch (e) {
      ShowToastDialog.closeLoader();
      ShowToastDialog.showToast(e.message);
    } catch (e) {
      debugPrint("sendCodeViaTwoFactor--->$e");
      ShowToastDialog.closeLoader();
      ShowToastDialog.showToast("Something went wrong. Please try again.");
    }
  }
}

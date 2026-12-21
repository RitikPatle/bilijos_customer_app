import 'dart:async';
import 'dart:convert';

import 'package:customer/constant/constant.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Error from the OTP Cloud Functions. [message] is safe to show to the user.
class TwoFactorOtpException implements Exception {
  final String message;
  final String? status;
  TwoFactorOtpException(this.message, {this.status});

  @override
  String toString() => 'TwoFactorOtpException($status): $message';
}

class TwoFactorVerifyResult {
  final String token;
  final bool isNewUser;
  TwoFactorVerifyResult({required this.token, required this.isNewUser});
}

/// Calls the `sendOtp` / `verifyOtp` Cloud Functions (which use 2factor.in).
///
/// The 2factor.in API key lives only on the server. We call the functions over plain
/// HTTPS using Firebase's callable protocol so no extra Flutter package is needed:
///   POST {"data": {...}}  ->  {"result": {...}}  or  {"error": {"message", "status"}}
class TwoFactorOtpService {
  static const String _region = 'asia-south1';
  static const Duration _timeout = Duration(seconds: 30);

  /// True when this phone's country should use the 2factor.in flow.
  static bool shouldUse(String countryCode) {
    return Constant.useTwoFactorOtp && countryCode.trim() == Constant.twoFactorCountryCode;
  }

  /// Sends an OTP to [phoneE164] (e.g. +919876543210). Returns the session id
  /// (used in place of Firebase's verificationId).
  static Future<String> sendOtp(String phoneE164) async {
    final result = await _call('sendOtp', {'phone': phoneE164});
    final sessionId = result['sessionId'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw TwoFactorOtpException('Could not send OTP. Please try again.');
    }
    return sessionId;
  }

  /// Checks the code. On success returns a Firebase custom token for the user's
  /// existing account (same UID as before) plus whether the account is brand new.
  static Future<TwoFactorVerifyResult> verifyOtp({required String sessionId, required String otp}) async {
    final result = await _call('verifyOtp', {'sessionId': sessionId, 'otp': otp});
    final token = result['token'];
    if (token is! String || token.isEmpty) {
      throw TwoFactorOtpException('Could not verify OTP. Please try again.');
    }
    return TwoFactorVerifyResult(token: token, isNewUser: result['isNewUser'] == true);
  }

  static Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    final projectId = Firebase.app().options.projectId;
    final uri = Uri.parse('https://$_region-$projectId.cloudfunctions.net/$name');

    final headers = <String, String>{'Content-Type': 'application/json'};
    try {
      final appCheckToken = await FirebaseAppCheck.instance.getToken();
      if (appCheckToken != null && appCheckToken.isNotEmpty) {
        headers['X-Firebase-AppCheck'] = appCheckToken;
      }
    } catch (e) {
      // Without a token the server only rejects us if it is set to enforce App Check.
      debugPrint('App Check token unavailable: $e');
    }

    http.Response response;
    try {
      response = await http.post(uri, headers: headers, body: jsonEncode({'data': data})).timeout(_timeout);
    } on TimeoutException {
      throw TwoFactorOtpException('Request timed out. Please try again.');
    } catch (_) {
      throw TwoFactorOtpException('Network error. Please check your connection and try again.');
    }

    Map<String, dynamic>? body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }

    if (response.statusCode == 200 && body != null && body['result'] is Map) {
      return Map<String, dynamic>.from(body['result'] as Map);
    }

    final error = body?['error'];
    if (error is Map) {
      throw TwoFactorOtpException(
        (error['message'] as String?) ?? 'Something went wrong. Please try again.',
        status: error['status'] as String?,
      );
    }
    throw TwoFactorOtpException('Something went wrong. Please try again.');
  }
}

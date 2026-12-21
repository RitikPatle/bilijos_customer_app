
import 'dart:io';

import 'package:country_code_picker/country_code_picker.dart';
import 'package:customer/app/auth_screen/signup_screen.dart';
import 'package:customer/constant/constant.dart';
import 'package:customer/constant/show_toast_dialog.dart';
import 'package:customer/controllers/phone_number_controller.dart';
import 'package:customer/themes/app_them_data.dart';
import 'package:customer/themes/round_button_border.dart';
import 'package:customer/themes/round_button_fill.dart';
import 'package:customer/themes/text_field_widget.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:customer/utils/translation_notifier.dart';
import 'package:customer/widget/translated_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

class PhoneNumberScreen extends StatelessWidget {
  const PhoneNumberScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeChange = Provider.of<DarkThemeProvider>(context);
    final bool isDark = themeChange.getThem();

    final Color backgroundColor = isDark
        ? AppThemeData.surfaceDark
        : AppThemeData.surface;

    final Color textColor =
    isDark ? AppThemeData.grey50 : AppThemeData.grey900;

    final Color subtitleColor =
    isDark ? AppThemeData.grey300 : AppThemeData.grey600;

    return GetBuilder<PhoneNumberController>(
      init: PhoneNumberController(),
      builder: (controller) {
        return Scaffold(
          backgroundColor: backgroundColor,

          appBar: AppBar(
            backgroundColor: backgroundColor,
            elevation: 0,
            scrolledUnderElevation: 0,
          ),

          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TranslatedText(
                          'Welcome To Biljos',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 25,
                            fontFamily: AppThemeData.bold,
                          ),
                        ),

                        const SizedBox(height: 10),

                        TranslatedText(
                          'Sign up to continue enjoying delicious food delivered to your doorstep.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 14,
                            height: 1.5,
                            fontFamily: AppThemeData.regular,
                          ),
                        ),

                        const SizedBox(height: 32),

                        TextFieldWidget(
                          title: 'Phone Number',
                          controller: controller
                              .phoneNUmberEditingController.value,
                          hintText: 'Enter Phone Number',
                          textInputType:
                          const TextInputType.numberWithOptions(
                            signed: true,
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp('[0-9]'),
                            ),
                          ],
                          prefix: ValueListenableBuilder(
                            valueListenable: TranslationNotifier.refresh,
                            builder: (_, __, ___) {
                              return CountryCodePicker(
                                headerText: 'Select Country'.tr,

                                onInit: (value) {
                                  controller
                                      .countryCodeEditingController
                                      .value
                                      .text = value?.dialCode ??
                                      Constant.defaultCountryCode;

                                  controller
                                      .countryISOCodeEditingController
                                      .value
                                      .text = value?.code ??
                                      Constant.defaultCountryCode;
                                },

                                onChanged: (value) {
                                  controller
                                      .countryCodeEditingController
                                      .value
                                      .text = value.dialCode.toString();

                                  controller
                                      .countryISOCodeEditingController
                                      .value
                                      .text = value.code ??
                                      Constant.defaultCountryCode;
                                },

                                dialogTextStyle: TextStyle(
                                  color: textColor,
                                ),

                                dialogBackgroundColor: isDark
                                    ? AppThemeData.grey800
                                    : AppThemeData.grey100,

                                initialSelection: controller
                                    .countryISOCodeEditingController
                                    .value
                                    .text,

                                comparator: (a, b) =>
                                    b.name!.compareTo(a.name.toString()),

                                textStyle: TextStyle(
                                  color: textColor,
                                  fontSize: 14,
                                ),

                                searchDecoration: InputDecoration(
                                  iconColor: textColor,
                                ),

                                searchStyle: TextStyle(
                                  color: textColor,
                                ),
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 22),

                        RoundedButtonFill(
                          title: 'Send OTP',
                          color: AppThemeData.primary300,
                          textColor: AppThemeData.grey50,
                          onPress: () async {
                            if (controller
                                .phoneNUmberEditingController
                                .value
                                .text
                                .isEmpty) {
                              ShowToastDialog.showToast(
                                'Please enter mobile number',
                              );
                            } else {
                              controller.sendCode();
                            }
                          },
                        ),

                        const SizedBox(height: 20),

                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: isDark
                                    ? AppThemeData.grey700
                                    : AppThemeData.grey200,
                              ),
                            ),

                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Text(
                                'or'.tr,
                                style: TextStyle(
                                  color: subtitleColor,
                                  fontSize: 13,
                                ),
                              ),
                            ),

                            Expanded(
                              child: Divider(
                                color: isDark
                                    ? AppThemeData.grey700
                                    : AppThemeData.grey200,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        RoundedButtonBorder(
                          title: 'Continue with Email',
                          textColor: AppThemeData.primary300,
                          icon: SvgPicture.asset(
                            'assets/icons/ic_mail.svg',
                          ),
                          isRight: false,
                          onPress: () async {
                            Get.back();
                          },
                        ),

                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 12,
                bottom: Platform.isAndroid ? 12 : 20,
              ),
              child: ValueListenableBuilder(
                valueListenable: TranslationNotifier.refresh,
                builder: (_, __, ___) {
                  return Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: "Didn't have an account?".tr,
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 14,
                            fontFamily: AppThemeData.regular,
                          ),
                        ),

                        const WidgetSpan(
                          child: SizedBox(width: 6),
                        ),

                        TextSpan(
                          text: 'Sign up'.tr,
                          style: TextStyle(
                            color: AppThemeData.primary300,
                            fontSize: 14,
                            fontFamily: AppThemeData.bold,
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () {
                              Get.to(const SignupScreen());
                            },
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

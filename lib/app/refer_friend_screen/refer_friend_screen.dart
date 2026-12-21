
import 'package:customer/constant/constant.dart';
import 'package:customer/constant/show_toast_dialog.dart';
import 'package:customer/controllers/refer_friend_controller.dart';
import 'package:customer/themes/app_them_data.dart';
import 'package:customer/themes/round_button_fill.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:customer/widget/translated_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

class ReferFriendScreen extends StatelessWidget {
  const ReferFriendScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeChange = Provider.of<DarkThemeProvider>(context);
    final bool isDark = themeChange.getThem();

    final Color backgroundColor =
    isDark ? AppThemeData.surfaceDark : const Color(0xFFF7F8FC);

    final Color cardColor =
    isDark ? const Color(0xFF20202A) : Colors.white;

    final Color primaryText =
    isDark ? Colors.white : const Color(0xFF202033);

    final Color secondaryText =
    isDark ? Colors.white70 : const Color(0xFF737386);

    return GetX(
      init: ReferFriendController(),
      builder: (controller) {
        return Scaffold(
          backgroundColor: backgroundColor,
          body: controller.isLoading.value
              ? Constant.loader()
              : SafeArea(
            child: Column(
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                  child: Row(
                    children: [
                      Material(
                        color: cardColor,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            Get.back();
                          },
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: primaryText,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TranslatedText(
                          'Refer & Earn',
                          style: TextStyle(
                            fontSize: 19,
                            fontFamily: AppThemeData.semiBold,
                            color: primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Main content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Referral banner
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(
                            20,
                            28,
                            20,
                            26,
                          ),
                          decoration: BoxDecoration(
                            color: AppThemeData.primary300,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            children: [
                              SvgPicture.asset(
                                'assets/images/referal_top.svg',
                                height: 125,
                                fit: BoxFit.contain,
                              ),

                              const SizedBox(height: 20),

                              TranslatedText(
                                'Refer your friend and earn',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 21,
                                  color: Colors.white,
                                  fontFamily: AppThemeData.regular,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),

                              const SizedBox(height: 8),

                              Text(
                                '${Constant.amountShow(amount: Constant.referralAmount)} Each',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 30,
                                  color: Colors.white,
                                  fontFamily: AppThemeData.semiBold,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const SizedBox(height: 10),

                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.card_giftcard_rounded,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                    SizedBox(width: 7),
                                    Text(
                                      'Invite • Earn • Repeat',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 25),

                        // Referral instructions
                        TranslatedText(
                          'Invite Friends & Businesses',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            color: primaryText,
                            fontFamily: AppThemeData.semiBold,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 10),

                        TranslatedText(
                          'Invite your friends to sign up with biljos using your code, and you’ll earn',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: secondaryText,
                            fontFamily: AppThemeData.regular,
                          ),
                        ),

                        const SizedBox(height: 6),

                        Text(
                          '${Constant.amountShow(amount: Constant.referralAmount)} after their Success the first order!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: secondaryText,
                            fontFamily: AppThemeData.medium,
                          ),
                        ),

                        const SizedBox(height: 26),

                        // Referral code card
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE9E9F2),
                            ),
                            boxShadow: isDark
                                ? []
                                : [
                              BoxShadow(
                                color: Colors.black.withOpacity(
                                  0.035,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Text(
                                'YOUR REFERRAL CODE',
                                style: TextStyle(
                                  color: secondaryText,
                                  fontSize: 11,
                                  letterSpacing: 1.4,
                                  fontFamily: AppThemeData.semiBold,
                                ),
                              ),

                              const SizedBox(height: 14),

                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withOpacity(0.05)
                                      : const Color(0xFFF5F3FF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppThemeData.primary300
                                        .withOpacity(0.25),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        controller.referralModel.value
                                            .referralCode
                                            .toString(),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: primaryText,
                                          fontSize: 20,
                                          letterSpacing: 1.5,
                                          fontFamily:
                                          AppThemeData.semiBold,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),

                                    const SizedBox(width: 10),

                                    Material(
                                      color: AppThemeData.primary300
                                          .withOpacity(0.12),
                                      borderRadius:
                                      BorderRadius.circular(10),
                                      child: InkWell(
                                        borderRadius:
                                        BorderRadius.circular(10),
                                        onTap: () {
                                          Clipboard.setData(
                                            ClipboardData(
                                              text: controller
                                                  .referralModel
                                                  .value
                                                  .referralCode
                                                  .toString(),
                                            ),
                                          );

                                          ShowToastDialog.showToast(
                                            'Copied',
                                          );
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(
                                            11,
                                          ),
                                          child: Icon(
                                            Icons.copy_rounded,
                                            color:
                                            AppThemeData.primary300,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 10),

                              Text(
                                'Tap the copy icon to copy your code',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: secondaryText,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Share button
                        SizedBox(
                          width: double.infinity,
                          child: RoundedButtonFill(
                            title: 'Share Code',
                            width: double.infinity,
                            color: AppThemeData.primary300,
                            textColor: Colors.white,
                            onPress: () async {
                              await Share.share(
                                "${"Hey there, thanks for choosing biljos. Hope you love our product. If you do, share it with your friends using code"} ${controller.referralModel.value.referralCode.toString()} ${"and get"}${Constant.amountShow(amount: Constant.referralAmount.toString())} ${"when order completed"}",
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 14),

                        Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.verified_user_outlined,
                                size: 15,
                                color: secondaryText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Share Biljos with your friends',
                                style: TextStyle(
                                  color: secondaryText,
                                  fontSize: 12,
                                ),
                              ),
                            ],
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
      },
    );
  }
}

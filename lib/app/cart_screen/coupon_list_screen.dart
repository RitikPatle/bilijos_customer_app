import 'package:customer/constant/constant.dart';
import 'package:customer/constant/show_toast_dialog.dart';
import 'package:customer/controllers/cart_controller.dart';
import 'package:customer/models/coupon_model.dart';
import 'package:customer/themes/responsive.dart';
import 'package:customer/themes/text_field_widget.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:customer/widget/my_separator.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/material.dart';
import 'package:customer/widget/translated_text.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../themes/app_them_data.dart';


class CouponListScreen extends StatelessWidget {
  const CouponListScreen({super.key});

  // ============================================================
  // COUPON SUCCESS POPUP
  // ============================================================

  void showCouponSuccessPopup(
      BuildContext context,
      double savedAmount,
      bool isDark,
      ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(
                  24,
                  34,
                  24,
                  24,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppThemeData.surfaceDark
                      : AppThemeData.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 25,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Celebration emoji
                    const Text(
                      "🎉",
                      style: TextStyle(
                        fontSize: 52,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Hooray
                    Text(
                      "Hooray!",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppThemeData.bold,
                        fontSize: 27,
                        color: AppThemeData.primary300,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // You saved
                    Text(
                      "You saved",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppThemeData.medium,
                        fontSize: 16,
                        color: isDark
                            ? AppThemeData.grey300
                            : AppThemeData.grey600,
                      ),
                    ),

                    const SizedBox(height: 2),

                    // SAVED AMOUNT - BIG
                    Text(
                      Constant.amountShow(
                        amount: savedAmount.toString(),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppThemeData.bold,
                        fontSize: 44,
                        height: 1.1,
                        color: AppThemeData.primary300,
                      ),
                    ),

                    const SizedBox(height: 4),

                    // On this order
                    Text(
                      "on this order",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppThemeData.medium,
                        fontSize: 15,
                        color: isDark
                            ? AppThemeData.grey300
                            : AppThemeData.grey600,
                      ),
                    ),

                    const SizedBox(height: 25),

                    // Awesome button
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: () {
                          Get.back();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppThemeData.primary300,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          "Awesome!",
                          style: TextStyle(
                            fontFamily: AppThemeData.semiBold,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ==================================================
              // CELEBRATION DECORATIONS
              // ==================================================

              Positioned(
                top: -18,
                left: 22,
                child: const Text(
                  "🎊",
                  style: TextStyle(
                    fontSize: 32,
                  ),
                ),
              ),

              Positioned(
                top: -13,
                right: 24,
                child: const Text(
                  "✨",
                  style: TextStyle(
                    fontSize: 30,
                  ),
                ),
              ),

              Positioned(
                bottom: 58,
                left: -8,
                child: const Text(
                  "🎈",
                  style: TextStyle(
                    fontSize: 25,
                  ),
                ),
              ),

              Positioned(
                bottom: 58,
                right: -8,
                child: const Text(
                  "🎉",
                  style: TextStyle(
                    fontSize: 25,
                  ),
                ),
              ),

              Positioned(
                top: 65,
                left: -10,
                child: const Text(
                  "✨",
                  style: TextStyle(
                    fontSize: 22,
                  ),
                ),
              ),

              Positioned(
                top: 70,
                right: -10,
                child: const Text(
                  "🎊",
                  style: TextStyle(
                    fontSize: 22,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final themeChange = Provider.of<DarkThemeProvider>(context);

    return GetX(
      init: CartController(),
      builder: (controller) {
        return Scaffold(
          backgroundColor: themeChange.getThem()
              ? AppThemeData.surfaceDark
              : AppThemeData.surface,
          appBar: AppBar(
            backgroundColor: themeChange.getThem()
                ? AppThemeData.surfaceDark
                : AppThemeData.surface,
            centerTitle: false,
            titleSpacing: 0,
            title: TranslatedText(
              "Coupon Code",
              textAlign: TextAlign.start,
              style: TextStyle(
                fontFamily: AppThemeData.medium,
                fontSize: 16,
                color: themeChange.getThem()
                    ? AppThemeData.grey50
                    : AppThemeData.grey900,
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(55),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ),
                child: TextFieldWidget(
                  hintText: 'Enter coupon code',
                  controller: controller.couponCodeController.value,
                  suffix: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: InkWell(
                      onTap: () {
                        if (controller.allCouponList
                            .where(
                              (p0) =>
                          p0.code!.toLowerCase() ==
                              controller
                                  .couponCodeController
                                  .value
                                  .text
                                  .toLowerCase(),
                        )
                            .isNotEmpty) {
                          CouponModel element =
                          controller.allCouponList.firstWhere(
                                (p0) =>
                            p0.code!.toLowerCase() ==
                                controller
                                    .couponCodeController
                                    .value
                                    .text
                                    .toLowerCase(),
                          );

                          // ======================================
                          // MINIMUM PURCHASE
                          // ======================================

                          double minimumPurchase =
                              double.tryParse(
                                element.minimumPurchase
                                    ?.toString() ??
                                    "0",
                              ) ??
                                  0.0;

                          if (minimumPurchase > 0 &&
                              controller.subTotal.value <
                                  minimumPurchase) {
                            ShowToastDialog.showToast(
                              "Minimum purchase amount is ${Constant.amountShow(
                                amount: minimumPurchase.toString(),
                              )}",
                            );

                            return;
                          }

                          // ======================================
                          // CALCULATE SAVING
                          // ======================================

                          double couponAmount =
                          Constant.calculateDiscount(
                            amount:
                            controller.subTotal.value.toString(),
                            offerModel: element,
                          );

                          // ======================================
                          // APPLY COUPON
                          // ======================================

                          controller.selectedCouponModel.value =
                              element;

                          controller.calculatePrice();

                          // ======================================
                          // CLOSE COUPON SCREEN
                          // ======================================

                          Get.back();

                          // ======================================
                          // SHOW SUCCESS POPUP
                          // ======================================

                          Future.delayed(
                            const Duration(milliseconds: 250),
                                () {
                              if (context.mounted) {
                                showCouponSuccessPopup(
                                  context,
                                  couponAmount,
                                  themeChange.getThem(),
                                );
                              }
                            },
                          );
                        } else {
                          ShowToastDialog.showToast(
                            "Invalid Coupon",
                          );
                        }
                      },
                      child: TranslatedText(
                        "Apply",
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontFamily: AppThemeData.semiBold,
                          fontSize: 16,
                          color: themeChange.getThem()
                              ? AppThemeData.primary300
                              : AppThemeData.primary300,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ======================================================
          // COUPON LIST
          // ======================================================

          body: ListView.builder(
            shrinkWrap: true,
            itemCount: controller.couponList.length,
            itemBuilder: (context, index) {
              CouponModel couponModel =
              controller.couponList[index];

              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Container(
                  height: Responsive.height(
                    16,
                    context,
                  ),
                  decoration: ShapeDecoration(
                    color: themeChange.getThem()
                        ? AppThemeData.grey900
                        : AppThemeData.grey50,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Row(
                    children: [
                      // ==========================================
                      // COUPON IMAGE
                      // ==========================================

                      ClipRRect(
                        borderRadius:
                        const BorderRadius.only(
                          topLeft: Radius.circular(10),
                          bottomLeft: Radius.circular(10),
                        ),
                        child: Stack(
                          children: [
                            Image.asset(
                              "assets/images/ic_coupon_image.png",
                              height: Responsive.height(
                                16,
                                context,
                              ),
                              fit: BoxFit.fill,
                            ),
                            Padding(
                              padding:
                              const EdgeInsets.only(
                                left: 10,
                              ),
                              child: Align(
                                alignment:
                                Alignment.center,
                                child: RotatedBox(
                                  quarterTurns: -1,
                                  child: TranslatedText(
                                    "${couponModel.discountType == "Fix Price" ? Constant.amountShow(amount: couponModel.discount) : "${couponModel.discount}%"} ${'Off'}",
                                    textAlign:
                                    TextAlign.start,
                                    style: TextStyle(
                                      fontFamily:
                                      AppThemeData
                                          .semiBold,
                                      fontSize: 16,
                                      color:
                                      themeChange
                                          .getThem()
                                          ? AppThemeData
                                          .grey50
                                          : AppThemeData
                                          .grey50,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ==========================================
                      // COUPON DETAILS
                      // ==========================================

                      Expanded(
                        child: Padding(
                          padding:
                          const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  DottedBorder(
                                    options:
                                    RoundedRectDottedBorderOptions(
                                      strokeWidth: 1,
                                      radius:
                                      const Radius.circular(
                                        6,
                                      ),
                                      color: themeChange
                                          .getThem()
                                          ? AppThemeData
                                          .grey400
                                          : AppThemeData
                                          .grey500,
                                    ),
                                    child: Padding(
                                      padding:
                                      const EdgeInsets
                                          .symmetric(
                                        horizontal: 16,
                                      ),
                                      child: TranslatedText(
                                        "${couponModel.code}",
                                        textAlign:
                                        TextAlign.start,
                                        style: TextStyle(
                                          fontFamily:
                                          AppThemeData
                                              .semiBold,
                                          fontSize: 16,
                                          color: themeChange
                                              .getThem()
                                              ? AppThemeData
                                              .grey400
                                              : AppThemeData
                                              .grey500,
                                        ),
                                      ),
                                    ),
                                  ),

                                  const Expanded(
                                    child: SizedBox(
                                      height: 10,
                                    ),
                                  ),

                                  // =================================
                                  // TAP TO APPLY
                                  // =================================

                                  InkWell(
                                    onTap: () {
                                      // ==============================
                                      // MINIMUM PURCHASE
                                      // ==============================

                                      double minimumPurchase =
                                          double.tryParse(
                                            couponModel
                                                .minimumPurchase
                                                ?.toString() ??
                                                "0",
                                          ) ??
                                              0.0;

                                      if (minimumPurchase > 0 &&
                                          controller
                                              .subTotal
                                              .value <
                                              minimumPurchase) {
                                        ShowToastDialog
                                            .showToast(
                                          "Minimum purchase amount is ${Constant.amountShow(
                                            amount:
                                            minimumPurchase
                                                .toString(),
                                          )}",
                                        );

                                        return;
                                      }

                                      // ==============================
                                      // CALCULATE SAVING
                                      // ==============================

                                      double couponAmount =
                                      Constant.calculateDiscount(
                                        amount: controller
                                            .subTotal
                                            .value
                                            .toString(),
                                        offerModel:
                                        couponModel,
                                      );

                                      // ==============================
                                      // APPLY COUPON
                                      // ==============================

                                      if (couponAmount <
                                          controller
                                              .subTotal
                                              .value) {
                                        controller
                                            .selectedCouponModel
                                            .value =
                                            couponModel;

                                        controller
                                            .calculatePrice();

                                        // ============================
                                        // CLOSE SCREEN
                                        // ============================

                                        Get.back();

                                        // ============================
                                        // SHOW SUCCESS POPUP
                                        // ============================

                                        Future.delayed(
                                          const Duration(
                                            milliseconds: 250,
                                          ),
                                              () {
                                            if (context.mounted) {
                                              showCouponSuccessPopup(
                                                context,
                                                couponAmount,
                                                themeChange
                                                    .getThem(),
                                              );
                                            }
                                          },
                                        );
                                      } else {
                                        ShowToastDialog
                                            .showToast(
                                          "Coupon code not applied",
                                        );
                                      }
                                    },

                                    child: TranslatedText(
                                      "Tap To Apply",
                                      textAlign:
                                      TextAlign.start,
                                      style: TextStyle(
                                        fontFamily:
                                        AppThemeData.medium,
                                        color: themeChange
                                            .getThem()
                                            ? AppThemeData
                                            .primary300
                                            : AppThemeData
                                            .primary300,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(
                                height: 20,
                              ),

                              // ======================================
                              // SEPARATOR
                              // ======================================

                              MySeparator(
                                color: themeChange.getThem()
                                    ? AppThemeData.grey700
                                    : AppThemeData.grey200,
                              ),

                              const SizedBox(
                                height: 20,
                              ),

                              // ======================================
                              // DESCRIPTION
                              // ======================================

                              TranslatedText(
                                "${couponModel.description}",
                                textAlign: TextAlign.start,
                                style: TextStyle(
                                  fontFamily:
                                  AppThemeData.medium,
                                  fontSize: 16,
                                  color: themeChange.getThem()
                                      ? AppThemeData.grey50
                                      : AppThemeData.grey900,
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
          ),
        );
      },
    );
  }
}
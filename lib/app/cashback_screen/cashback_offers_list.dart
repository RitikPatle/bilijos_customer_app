import 'package:customer/constant/constant.dart';
import 'package:customer/controllers/cashback_controller.dart';
import 'package:customer/themes/app_them_data.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:customer/widget/translated_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

class CashbackOffersListScreen extends StatelessWidget {
  const CashbackOffersListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeChange = Provider.of<DarkThemeProvider>(context);
    final bool isDark = themeChange.getThem();

    final Color backgroundColor =
    isDark ? AppThemeData.surfaceDark : const Color(0xFFF6F7FB);
    final Color cardColor =
    isDark ? AppThemeData.grey900 : Colors.white;
    final Color textColor =
    isDark ? AppThemeData.grey50 : AppThemeData.grey900;
    final Color mutedColor =
    isDark ? Colors.white60 : const Color(0xFF777D8A);
    final Color accentColor = AppThemeData.primary300;

    return GetX<CashbackController>(
      init: CashbackController(),
      builder: (controller) {
        return Scaffold(
          backgroundColor: backgroundColor,
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: false,
            titleSpacing: 20,
            backgroundColor: backgroundColor,
            leading: IconButton(
              onPressed: () => Get.back(),
              icon: Icon(
                Icons.arrow_back_rounded,
                color: textColor,
                size: 23,
              ),
            ),
            title: TranslatedText(
              'Cashback Offers',
              style: TextStyle(
                fontFamily: AppThemeData.semiBold,
                fontSize: 19,
                color: textColor,
              ),
            ),
          ),
          body: controller.isLoading.value
              ? Constant.loader()
              : controller.cashbackList.isEmpty
              ? _buildEmptyState(textColor, mutedColor)
              : ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            children: [
              _buildHeader(
                isDark: isDark,
                textColor: textColor,
                mutedColor: mutedColor,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 20,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 9),
                  TranslatedText(
                    'Available Offers',
                    style: TextStyle(
                      fontFamily: AppThemeData.semiBold,
                      fontSize: 17,
                      color: textColor,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${controller.cashbackList.length} offers',
                      style: TextStyle(
                        fontFamily: AppThemeData.medium,
                        fontSize: 11,
                        color: accentColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...List.generate(
                controller.cashbackList.length,
                    (index) {
                  final offer = controller.cashbackList[index];

                  final String cashbackValue =
                  offer.cashbackType == 'Percent'
                      ? '${offer.cashbackAmount}%'
                      : Constant.amountShow(
                    amount: '${offer.cashbackAmount}',
                  );

                  final String minimumPurchase =
                  Constant.amountShow(
                    amount:
                    '${offer.minimumPurchaseAmount ?? 0.0}',
                  );

                  final String maximumCashback =
                  Constant.amountShow(
                    amount: '${offer.maximumDiscount ?? 0.0}',
                  );

                  final String validTill =
                  offer.endDate == null
                      ? '—'
                      : Constant.timestampToDateTime2(
                    offer.endDate!,
                  );

                  return _buildOfferCard(
                    isDark: isDark,
                    cardColor: cardColor,
                    textColor: textColor,
                    mutedColor: mutedColor,
                    accentColor: accentColor,
                    title: offer.title ?? '',
                    cashbackValue: cashbackValue,
                    minimumPurchase: minimumPurchase,
                    maximumCashback: maximumCashback,
                    validTill: validTill,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader({
    required bool isDark,
    required Color textColor,
    required Color mutedColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
            Color(0xFF353044),
            Color(0xFF252334),
          ]
              : const [
            Color(0xFF362B50),
            Color(0xFF6550A0),
          ],
        ),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF514080).withOpacity(0.18),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            top: -8,
            child: Container(
              width: 105,
              height: 105,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.055),
              ),
            ),
          ),
          Positioned(
            right: 25,
            bottom: -42,
            child: Container(
              width: 85,
              height: 85,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.045),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.card_giftcard_rounded,
                      color: Color(0xFFFFD889),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TranslatedText(
                      'More rewards, more savings',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontFamily: AppThemeData.semiBold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 19),
              TranslatedText(
                'Cashback Offers',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.75),
                  fontFamily: AppThemeData.medium,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 5),
              const TranslatedText(
                'Every order feels more rewarding.',
                style: TextStyle(
                  color: Colors.white,
                  fontFamily: AppThemeData.semiBold,
                  fontSize: 21,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Explore available offers and save on your orders.',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.76),
                  fontFamily: AppThemeData.regular,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOfferCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color accentColor,
    required String title,
    required String cashbackValue,
    required String minimumPurchase,
    required String maximumCashback,
    required String validTill,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.06)
              : const Color(0xFFECECF3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.06 : 0.035),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 18, 17, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF20A875).withOpacity(0.11),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(
                    Icons.savings_rounded,
                    color: Color(0xFF20A875),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: TranslatedText(
                      title,
                      style: TextStyle(
                        fontFamily: AppThemeData.semiBold,
                        fontSize: 15,
                        height: 1.35,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF20A875).withOpacity(0.11),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      TranslatedText(
                        'CASHBACK',
                        style: TextStyle(
                          fontFamily: AppThemeData.semiBold,
                          fontSize: 9,
                          letterSpacing: 0.7,
                          color: const Color(0xFF20A875),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        cashbackValue,
                        style: const TextStyle(
                          fontFamily: AppThemeData.bold,
                          fontSize: 17,
                          color: Color(0xFF20A875),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark
                  ? Colors.white.withOpacity(0.07)
                  : const Color(0xFFF0F0F5),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 17),
            child: Column(
              children: [
                _buildDetailRow(
                  icon: Icons.shopping_bag_outlined,
                  label: 'Minimum spend',
                  value: minimumPurchase,
                  textColor: textColor,
                  mutedColor: mutedColor,
                ),
                const SizedBox(height: 13),
                _buildDetailRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Maximum cashback',
                  value: maximumCashback,
                  textColor: textColor,
                  mutedColor: mutedColor,
                  valueColor: accentColor,
                ),
                const SizedBox(height: 13),
                _buildDetailRow(
                  icon: Icons.event_available_rounded,
                  label: 'Valid till',
                  value: validTill,
                  textColor: textColor,
                  mutedColor: mutedColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    required Color textColor,
    required Color mutedColor,
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 17,
          color: mutedColor,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: TranslatedText(
            label,
            style: TextStyle(
              fontFamily: AppThemeData.regular,
              fontSize: 12,
              color: mutedColor,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontFamily: AppThemeData.semiBold,
              fontSize: 12,
              color: valueColor ?? textColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
      Color textColor,
      Color mutedColor,
      ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: const Color(0xFF20A875).withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.redeem_rounded,
                color: Color(0xFF20A875),
                size: 43,
              ),
            ),
            const SizedBox(height: 22),
            TranslatedText(
              'No cashback offers yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppThemeData.semiBold,
                fontSize: 18,
                color: textColor,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              'Please check again later for new offers.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppThemeData.regular,
                fontSize: 13,
                height: 1.5,
                color: mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
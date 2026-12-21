import 'package:customer/themes/app_them_data.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:customer/widget/translated_text.dart';
import 'package:provider/provider.dart';

class MaintenanceModeScreen extends StatelessWidget {
  const MaintenanceModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeChange = Provider.of<DarkThemeProvider>(context);
    final isDark = themeChange.getThem();
    final background = isDark ? AppThemeData.surfaceDark : AppThemeData.surface;
    final textColor = isDark ? AppThemeData.grey100 : AppThemeData.grey800;
    final cardColor = isDark ? const Color(0xFF202A26) : Colors.white;
    final mutedColor = isDark ? Colors.white70 : const Color(0xFF68736D);
    const brandGreen = Color(0xFF159B62);

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      height: 178,
                      width: 178,
                      decoration: BoxDecoration(
                        color: brandGreen.withOpacity(0.09),
                        shape: BoxShape.circle,
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Image.asset(
                        'assets/images/maintenance.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  TranslatedText(
                    'Delivery temporarily unavailable',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 23,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: TranslatedText(
                      'All delivery partners in your area are currently unavailable. Please try again after some time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: mutedColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Divider(
                          color: isDark ? Colors.white24 : const Color(0xFFE3EAE5),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: TranslatedText(
                          'Restaurants near you',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          color: isDark ? Colors.white24 : const Color(0xFFE3EAE5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  _closedRestaurantCard(
                    name: 'Nearby Restaurant',
                    subtitle: 'Delivery temporarily unavailable',
                    isDark: isDark,
                    cardColor: cardColor,
                    textColor: textColor,
                    mutedColor: mutedColor,
                  ),
                  const SizedBox(height: 10),
                  _closedRestaurantCard(
                    name: 'Popular Food Restaurant',
                    subtitle: 'Delivery temporarily unavailable',
                    isDark: isDark,
                    cardColor: cardColor,
                    textColor: textColor,
                    mutedColor: mutedColor,
                  ),
                  const SizedBox(height: 10),
                  _closedRestaurantCard(
                    name: 'Local Favourite Restaurant',
                    subtitle: 'Delivery temporarily unavailable',
                    isDark: isDark,
                    cardColor: cardColor,
                    textColor: textColor,
                    mutedColor: mutedColor,
                  ),
                  const SizedBox(height: 17),
                  TranslatedText(
                    'Restaurants are shown for browsing only. Ordering is currently unavailable.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: mutedColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _closedRestaurantCard({
    required String name,
    required String subtitle,
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE8EEE9),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withOpacity(0.035),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        children: [
          Container(
            height: 58,
            width: 58,
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : const Color(0xFFF0F7F2),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.restaurant_rounded,
              size: 29,
              color: isDark ? Colors.white60 : const Color(0xFF789184),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TranslatedText(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 5),
                TranslatedText(
                  subtitle,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFEEEE),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'CLOSED',
              style: TextStyle(
                color: Color(0xFFD94A4A),
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

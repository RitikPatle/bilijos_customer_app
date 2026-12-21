
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class ForceUpdateScreen extends StatefulWidget {
  final String latestVersion;
  final String updateMessage;
  final String playStoreUrl;
  final bool configError;
  final Future<void> Function() onRecheck;

  const ForceUpdateScreen({
    super.key,
    required this.latestVersion,
    required this.updateMessage,
    required this.playStoreUrl,
    required this.onRecheck,
    this.configError = false,
  });

  @override
  State<ForceUpdateScreen> createState() =>
      _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends State<ForceUpdateScreen>
    with WidgetsBindingObserver {
  bool isOpeningStore = false;
  bool isChecking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      recheckUpdate();
    }
  }

  Future<void> recheckUpdate() async {
    if (isChecking) return;

    isChecking = true;
    try {
      await widget.onRecheck();
    } finally {
      isChecking = false;
    }
  }

  Future<void> openPlayStore() async {
    if (isOpeningStore) return;

    setState(() => isOpeningStore = true);

    try {
      final uri = Uri.parse(widget.playStoreUrl);

      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open Play Store. Please try again.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Something went wrong. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => isOpeningStore = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF16A34A);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 28,
                vertical: 24,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 112,
                    width: 112,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9F8EF),
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: const Icon(
                      Icons.system_update_rounded,
                      size: 58,
                      color: green,
                    ),
                  ),

                  const SizedBox(height: 30),

                  Text(
                    widget.configError
                        ? 'Connection Required'
                        : 'Update Required',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF17221A),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    widget.configError
                        ? 'We could not verify the app update. Please check your internet connection and try again.'
                        : widget.updateMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: Color(0xFF68736B),
                    ),
                  ),

                  if (!widget.configError) ...[
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F8F3),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            color: green,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Latest Version: ${widget.latestVersion}',
                            style: const TextStyle(
                              color: green,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),

                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: widget.configError
                          ? recheckUpdate
                          : openPlayStore,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: widget.configError
                          ? const Text(
                        'Retry',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                          : isOpeningStore
                          ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                          : const Row(
                        mainAxisAlignment:
                        MainAxisAlignment.center,
                        children: [
                          Icon(Icons.system_update_alt),
                          SizedBox(width: 9),
                          Text(
                            'Update Now',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  const Text(
                    'Please update Biljos to continue using the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF929B94),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

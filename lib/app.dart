import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/ad_policy.dart';
import 'core/analytics.dart';
import 'core/ads.dart';
import 'core/controller.dart';
import 'core/models.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'features/plus.dart';

class CleanerApp extends StatefulWidget {
  const CleanerApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<CleanerApp> createState() => _CleanerAppState();
}

class _CleanerAppState extends State<CleanerApp> with WidgetsBindingObserver {
  late final _router = createRouter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      AdPolicy.noteBackground();
      AppAnalytics.instance.noteBackground();
    }
    if (state == AppLifecycleState.resumed && widget.controller.onboarded) {
      widget.controller.refreshAll();
      if (!widget.controller.premium && widget.controller.consented) {
        AdService.instance.showResumeAppOpen();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ChangeNotifierProvider<AppController>.value(
      value: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final language = controller.language;
          return MaterialApp.router(
            title: 'Phone Cleaner+',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(Brightness.light, controller.accent),
            darkTheme: buildAppTheme(Brightness.dark, controller.accent),
            themeMode: controller.themeMode,
            locale: Locale(language.languageCode, language.countryCode),
            supportedLocales: [
              for (final item in kLanguages) Locale(item.languageCode, item.countryCode),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: _router,
            builder: (context, child) {
              return Directionality(
                textDirection: language.rtl ? TextDirection.rtl : TextDirection.ltr,
                child: AppLockGate(
                  plus: controller.premiumPlus,
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

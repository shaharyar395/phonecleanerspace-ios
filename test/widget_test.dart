import 'package:cleaner/app.dart';
import 'package:cleaner/core/controller.dart';
import 'package:cleaner/core/l10n.dart';
import 'package:cleaner/core/models.dart';
import 'package:cleaner/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('language packs change the shell copy', () {
    expect(tr('es', 'home'), 'Inicio');
    expect(tr('ar', 'settings'), 'الإعدادات');
    expect(tr('ja', 'photos'), '写真');
    expect(tr('missing', 'home'), 'Home');
    for (final language in kLanguages.where((language) => language.id != 'en')) {
      expect(languagePackCovers(language.id), isTrue, reason: language.id);
    }
    final sharp = MediaItem(id: 'a', name: 'a', kind: 'photo', bytes: 10, width: 100, height: 100, dateMs: 1, blur: 400, mean: 120);
    final blurry = MediaItem(id: 'b', name: 'b', kind: 'photo', bytes: 10, width: 4000, height: 3000, dateMs: 1, blur: 12, mean: 120);
    final dark = MediaItem(id: 'c', name: 'c', kind: 'photo', bytes: 10, width: 4000, height: 3000, dateMs: 1, blur: 200, mean: 10);
    final blown = MediaItem(id: 'd', name: 'd', kind: 'photo', bytes: 10, width: 4000, height: 3000, dateMs: 1, blur: 200, mean: 240);
    expect(sharp.isBadQuality, isFalse);
    expect(blurry.isBadQuality, isTrue);
    expect(dark.isBadQuality, isTrue);
    expect(blown.isBadQuality, isTrue);
  });

  test('language list has 31 entries including Arabic', () {
    expect(kLanguages, hasLength(31));
    expect(kLanguages.any((language) => language.id == 'ar' && language.rtl), isTrue);
    expect(kRoutePaths, contains('/home'));
    expect(kRoutePaths, contains('/settings/notifications/:id'));
    expect(kRoutePaths, contains('/photo_grid/:kind'));
  });

  testWidgets('splash shows branding', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    await controller.bootstrap();
    await tester.pumpWidget(CleanerApp(controller: controller));
    expect(find.text('Phone Cleaner+'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('GET STARTED'), findsOneWidget);
  });

  testWidgets('google button keeps a dark label on a light fill', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: Scaffold(body: GoogleAuthButton(onPressed: () {})),
      ),
    );
    final text = tester.widget<Text>(find.text('SIGN IN WITH GOOGLE'));
    expect(text.style?.color, const Color(0xFF1F1F1F));
    final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    final background = button.style?.backgroundColor?.resolve({});
    expect(background, const Color(0xFFFFFFFF));
  });
}

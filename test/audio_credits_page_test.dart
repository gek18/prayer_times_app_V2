import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/audio_credits_page.dart';

void main() {
  for (final language in ['en', 'ar']) {
    testWidgets('audio credits are available and localized in $language',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: SalatTheme.dark(),
        home: const AudioCreditsPage(),
      ));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(AudioCreditsPage)),
      );
      expect(find.text(l10n.audioCreditsTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditMadinahTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditBasrawiTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditKhawajTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditAbdulazizTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditAbdullahTitle), findsOneWidget);
      expect(find.text(l10n.audioCreditNotificationTitle), findsOneWidget);
      expect(find.byType(TextButton), findsNWidgets(12));
      expect(find.text(l10n.audioCreditRightsNote), findsNWidgets(6));
    });
  }
}

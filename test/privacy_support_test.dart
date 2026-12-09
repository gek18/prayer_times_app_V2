import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/config/external_links.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/privacy_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('approved website page URLs are set', () {
    expect(ExternalLinks.privacyPolicy,
        'https://structacode.dev/apps/salat/privacy/');
    expect(ExternalLinks.supportPage,
        'https://structacode.dev/apps/salat/support/');
    expect(ExternalLinks.developerWebsite, 'https://structacode.dev');
  });

  test('support email failure reports false so UI can show copy fallback',
      () async {
    Uri? opened;
    final didOpen = await openSupportEmail(
      launch: (uri) async {
        opened = uri;
        return false;
      },
    );

    expect(didOpen, isFalse);
    expect(opened?.scheme, 'mailto');
    expect(opened?.path, 'support@structacode.dev');
  });

  test('support email launcher exceptions are recoverable', () async {
    final didOpen = await openSupportEmail(
      launch: (_) async => throw PlatformException(code: 'no_handler'),
    );

    expect(didOpen, isFalse);
  });

  testWidgets('copy fallback exposes the email and confirms the copy',
      (tester) async {
    String? copiedEmail;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        extensions: const [SalatDesignTokens.dark],
        splashFactory: NoSplash.splashFactory,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showSupportEmailFallback(
              context,
              copyEmail: (email) async {
                copiedEmail = email;
              },
            ),
            child: const Text('Open fallback'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open fallback'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('support@structacode.dev'),
      findsOneWidget,
    );
    await tester.tap(find.text('Copy email'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(copiedEmail, 'support@structacode.dev');
    expect(tester.takeException(), isNull);
  });
}

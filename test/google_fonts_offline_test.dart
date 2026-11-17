import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  final previousRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    GoogleFonts.config.allowRuntimeFetching = previousRuntimeFetching;
  });

  testWidgets('bundled Arabic, Latin, and clock fonts load without network', (
    tester,
  ) async {
    final styles = <TextStyle>[
      GoogleFonts.tajawal(fontWeight: FontWeight.w300),
      GoogleFonts.tajawal(fontWeight: FontWeight.w400),
      GoogleFonts.tajawal(fontWeight: FontWeight.w500),
      GoogleFonts.tajawal(fontWeight: FontWeight.w600),
      GoogleFonts.tajawal(fontWeight: FontWeight.w700),
      GoogleFonts.robotoMono(fontWeight: FontWeight.w700),
    ];

    await GoogleFonts.pendingFonts(styles);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Text('أوقات الصلاة', style: styles[4]),
              Text('Prayer times', style: styles[2]),
              Text('İstanbul / Türkçe', style: styles[3]),
              Text('12:34', style: styles[5]),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أوقات الصلاة'), findsOneWidget);
    expect(find.text('Prayer times'), findsOneWidget);
    expect(find.text('İstanbul / Türkçe'), findsOneWidget);
    expect(find.text('12:34'), findsOneWidget);
    expect(
      await rootBundle.loadString('assets/fonts/licenses/Tajawal-OFL.txt'),
      contains('SIL Open Font License'),
    );
    expect(
      await rootBundle.loadString(
        'assets/fonts/licenses/RobotoMono-OFL.txt',
      ),
      contains('SIL Open Font License'),
    );
  });
}

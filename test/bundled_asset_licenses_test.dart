import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/bundled_asset_licenses.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('registers bundled font and icon license notices', () async {
    registerBundledAssetLicenses();

    final entries = await LicenseRegistry.licenses.toList();
    final licenses = <String, String>{
      for (final entry in entries)
        for (final package in entry.packages)
          package: entry.paragraphs.map((paragraph) => paragraph.text).join('\n'),
    };

    expect(licenses['Tajawal font'], contains('SIL OPEN FONT LICENSE'));
    expect(licenses['Roboto Mono font'], contains('SIL OPEN FONT LICENSE'));
    expect(licenses['Bootstrap Icons'], contains('MIT License'));
    expect(licenses['Bootstrap Icons'], contains('The Bootstrap Authors'));
    expect(licenses['AndroidX libraries (Android Open Source Project)'], contains('Apache License'));
  });
}

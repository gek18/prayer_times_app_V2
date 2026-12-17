import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds notices for bundled asset licenses not provided by Pub packages.
void registerBundledAssetLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Tajawal font'],
      await rootBundle.loadString('assets/fonts/licenses/Tajawal-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Noto Naskh Arabic font'],
      await rootBundle.loadString('assets/fonts/licenses/NotoNaskhArabic-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Roboto Mono font'],
      await rootBundle.loadString('assets/fonts/licenses/RobotoMono-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Bootstrap Icons'],
      await rootBundle.loadString('assets/icons/LICENSE-bootstrap-icons.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['AndroidX libraries (Android Open Source Project)'],
      await rootBundle.loadString('assets/legal/Apache-2.0.txt'),
    );
  });
}

import 'package:flutter/foundation.dart';

void registerTimezoneBoundaryLicense() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['timezone_finder boundary data'],
      'Time zone boundary data © OpenStreetMap contributors, available under '
      'the Open Database License (ODbL). Boundaries built by Timezone '
      'Boundary Builder (https://github.com/evansiroky/timezone-boundary-builder).\n\n'
      'Boundary database license: https://opendatacommons.org/licenses/odbl/1-0/\n'
      'The timezone_finder source code is licensed separately under MIT.',
    );
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_catalog.dart';

/// One foreground player. Each play replaces any current preview.
abstract interface class AdhanPreview {
  Future<bool> play(AudioCatalogEntry entry);
  Future<void> stop();
}

final adhanPreviewProvider = Provider<AdhanPreview>(
  (ref) => throw UnimplementedError('Missing adhan preview binding'),
);

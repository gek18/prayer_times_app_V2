import 'package:prayer_times_app/data/audio/adhan_preview.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';

class FakeAdhanPreview implements AdhanPreview {
  final events = <String>[];
  bool available = true;
  @override
  Future<bool> play(AudioCatalogEntry entry) async {
    events.add(entry.id);
    return available;
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }
}

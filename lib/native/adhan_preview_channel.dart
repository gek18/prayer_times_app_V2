import 'package:flutter/services.dart';

import '../data/audio/adhan_preview.dart';
import '../data/audio/audio_catalog.dart';

class AdhanPreviewChannel implements AdhanPreview {
  const AdhanPreviewChannel();
  static const _channel = MethodChannel('com.wisam.salatTime/adhan_preview/v1');

  @override
  Future<bool> play(AudioCatalogEntry entry) async {
    try {
      return await _channel.invokeMethod<bool>('play', {
            'android': entry.androidRawResourceName,
            'ios': entry.iosNotificationResource,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException {
      // The native lifecycle also releases the player on pause.
    } on MissingPluginException {
      // No player on unsupported platforms.
    }
  }
}

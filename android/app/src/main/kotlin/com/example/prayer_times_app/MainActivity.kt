package com.wisam.salatTime

import android.content.ActivityNotFoundException
import android.content.Intent
import android.hardware.GeomagneticField
import android.os.Build
import android.provider.Settings
import android.os.Bundle
import com.google.android.gms.ads.MobileAds
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
  private val preview by lazy { AdhanPreview(this) }

  override fun onPause() {
    preview.stop()
    super.onPause()
  }

  private val CHANNEL = "qibla/declination"
  private val ADS_PRIVACY_CHANNEL = "com.wisam.salatTime/ads_privacy"

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
      "com.wisam.salatTime/notification_settings").setMethodCallHandler { call, result ->
      if (call.method != "open") {
        result.notImplemented()
      } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
        result.success(false)
      } else {
        try {
          startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
          result.success(true)
        } catch (_: ActivityNotFoundException) {
          result.success(false)
        } catch (_: SecurityException) {
          result.success(false)
        }
      }
    }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
      "com.wisam.salatTime/adhan_preview/v1").setMethodCallHandler { call, result ->
      when (call.method) {
        "play" -> result.success(preview.play(call.argument<String>("android")))
        "stop" -> { preview.stop(); result.success(null) }
        else -> result.notImplemented()
      }
    }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      if (call.method == "getDeclination") {
        val lat = (call.argument<Double>("lat") ?: 0.0).toFloat()
        val lon = (call.argument<Double>("lon") ?: 0.0).toFloat()
        val alt = (call.argument<Double>("alt") ?: 0.0).toFloat()
        val time = call.argument<Long>("time") ?: System.currentTimeMillis()

        val geo = GeomagneticField(lat, lon, alt, time)
        result.success(geo.declination.toDouble()) 
      } else {
        result.notImplemented()
      }
    }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ADS_PRIVACY_CHANNEL).setMethodCallHandler { call, result ->
      if (call.method == "disablePublisherFirstPartyId") {
        val persisted = MobileAds.putPublisherFirstPartyIdEnabled(false)
        if (persisted) {
          result.success(null)
        } else {
          result.error(
            "privacy_configuration_failed",
            "Publisher first-party ID opt-out was not persisted",
            null
          )
        }
      } else {
        result.notImplemented()
      }
    }
  }
}

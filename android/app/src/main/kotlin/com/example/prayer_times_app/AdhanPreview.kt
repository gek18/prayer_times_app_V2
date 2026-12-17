package com.wisam.salatTime

import android.app.Activity
import android.media.MediaPlayer

internal class AdhanPreview(private val activity: Activity) {
  private var player: MediaPlayer? = null

  fun stop() {
    val previous = player
    player = null
    previous?.release()
  }

  fun play(name: String?): Boolean {
    stop()
    if (name == null || !name.matches(Regex("[a-z0-9_]+")) || !activity.hasWindowFocus()) return false
    val id = activity.resources.getIdentifier(name, "raw", activity.packageName)
    if (id == 0) return false
    return try {
      val next = MediaPlayer.create(activity, id) ?: return false
      player = next
      next.setOnCompletionListener { if (player === it) stop() }
      next.setOnErrorListener { failed, _, _ ->
        if (player === failed) stop()
        true
      }
      next.start()
      true
    } catch (_: RuntimeException) {
      stop()
      false
    }
  }
}

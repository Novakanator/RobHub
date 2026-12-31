package com.edde746.plezy

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Public Plex links only. Neither a server URL nor a Plex access token belongs here. */
internal object PlexLiveTvChannel {
  private const val PACKAGE = "com.plexapp.android"
  private val path = Regex("/live-tv(?:/(?:channel|category)/[a-z0-9-]+)?")

  fun register(activity: Activity, messenger: BinaryMessenger) {
    MethodChannel(messenger, "com.novakanator.robhub/live_tv").setMethodCallHandler { call, result ->
      try {
        val intent = when (call.method) {
          "openLink" -> {
            val target = call.arguments as? String
            if (target == null || !path.matches(target)) {
              result.success(false)
              return@setMethodCallHandler
            }
            Intent(Intent.ACTION_VIEW, Uri.parse("https://watch.plex.tv" + target))
              .setPackage(PACKAGE)
              .addCategory(Intent.CATEGORY_BROWSABLE)
          }
          "openApp" -> activity.packageManager.getLeanbackLaunchIntentForPackage(PACKAGE)
            ?: activity.packageManager.getLaunchIntentForPackage(PACKAGE)
          else -> {
            result.notImplemented()
            return@setMethodCallHandler
          }
        }
        if (intent != null) activity.startActivity(intent)
        result.success(intent != null)
      } catch (_: ActivityNotFoundException) {
        result.success(false)
      } catch (_: SecurityException) {
        result.success(false)
      }
    }
  }
}

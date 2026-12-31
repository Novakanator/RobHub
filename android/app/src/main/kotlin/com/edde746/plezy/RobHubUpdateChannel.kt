package com.edde746.plezy

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Only a verified in-place upgrade of this app may reach Android's confirmation UI. */
@Suppress("DEPRECATION")
internal object RobHubUpdateChannel {
  private val executor = Executors.newSingleThreadExecutor()
  private val digestPattern = Regex("[0-9a-f]{64}")
  private val flags: Int
    get() = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES

  private fun PackageInfo.code(): Long =
    if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()

  private fun ByteArray.hex(): String = joinToString("") { "%02x".format(it.toInt() and 255) }

  // RobHub releases have one signer. Do not accept an older signer from a lineage.
  private fun PackageInfo.signer(): String {
    val signers = if (Build.VERSION.SDK_INT >= 28) signingInfo?.apkContentsSigners else signatures
    val signer = requireNotNull(signers?.singleOrNull())
    return MessageDigest.getInstance("SHA-256").digest(signer.toByteArray()).hex()
  }

  private fun verify(activity: Activity, apk: File, code: Long, name: String, sha: String, size: Long) {
    require(digestPattern.matches(sha) && size in 1L..536870912L && apk.length() == size)
    val hash = MessageDigest.getInstance("SHA-256")
    apk.inputStream().buffered().use { stream ->
      val block = ByteArray(131072)
      while (true) {
        val count = stream.read(block)
        if (count == -1) break
        hash.update(block, 0, count)
      }
    }
    require(hash.digest().hex() == sha)
    val pm = activity.packageManager
    val current = pm.getPackageInfo(activity.packageName, flags)
    val candidate = requireNotNull(pm.getPackageArchiveInfo(apk.path, flags))
    require(candidate.packageName == activity.packageName && candidate.packageName == "com.novakanator.robhub")
    require(candidate.code() == code && code > current.code() && candidate.versionName == name)
    require(candidate.signer() == current.signer())
  }

  fun register(activity: Activity, messenger: BinaryMessenger) {
    val channel = MethodChannel(messenger, "com.novakanator.robhub/updates")
    val directory = File(activity.cacheDir, "robhub-updates")
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "installed" -> {
          try {
            val current = activity.packageManager.getPackageInfo(activity.packageName, flags)
            result.success(mapOf(
              "versionCode" to current.code(),
              "versionName" to current.versionName,
              "certificateSha256" to current.signer(),
              "directory" to directory.absolutePath,
            ))
          } catch (_: Exception) {
            result.error("identity", "Cannot check this installation.", null)
          }
        }
        "settings" -> {
          try {
            if (Build.VERSION.SDK_INT >= 26) {
              activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.fromParts("package", activity.packageName, null)))
            } else {
              activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
            }
            result.success(null)
          } catch (_: Exception) {
            result.error("settings", "Open Install unknown apps in Android settings.", null)
          }
        }
        "install" -> {
          val code = call.argument<Number>("versionCode")?.toLong() ?: -1L
          val size = call.argument<Number>("size")?.toLong() ?: -1L
          val name = call.argument<String>("versionName").orEmpty()
          val sha = call.argument<String>("sha256").orEmpty()
          val apk = File(directory, "RobHub.apk")
          executor.execute {
            try {
              verify(activity, apk, code, name, sha, size)
            } catch (_: Exception) {
              apk.delete()
              activity.runOnUiThread { result.error("invalid", "Update verification failed.", null) }
              return@execute
            }
            activity.runOnUiThread {
              try {
                if (activity.isFinishing || activity.isDestroyed || !activity.hasWindowFocus()) {
                  result.success("saved")
                } else if (Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()) {
                  result.success("permission")
                } else {
                  val uri = FileProvider.getUriForFile(activity, activity.packageName + ".fileprovider", apk)
                  val install = Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                  activity.startActivity(install)
                  result.success("launched")
                }
              } catch (_: Exception) {
                result.error("installer", "Android could not open the installer.", null)
              }
            }
          }
        }
        else -> result.notImplemented()
      }
    }
  }
}

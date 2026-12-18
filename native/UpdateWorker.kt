package com.aichat.ai_chat

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.FileProvider
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.Constraints
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/** فحص تحديثات GitHub وتنزيلها في الخلفية حتى والتطبيق مغلق، ثم إشعار "اضغط للتثبيت". */
class UpdateWorker(ctx: Context, p: WorkerParameters) : Worker(ctx, p) {

    override fun doWork(): Result {
        val c = applicationContext
        val sp = c.getSharedPreferences("upd", Context.MODE_PRIVATE)
        val repo = sp.getString("repo", "") ?: ""
        if (repo.isEmpty()) return Result.success()
        return try {
            val j = JSONObject(get("https://api.github.com/repos/$repo/releases/latest") ?: return Result.success())
            val tag = j.optString("tag_name")
            val n = Regex("(\\d+)$").find(tag)?.value?.toIntOrNull() ?: return Result.success()
            var url: String? = null
            val assets = j.optJSONArray("assets")
            if (assets != null) {
                for (i in 0 until assets.length()) {
                    val a = assets.getJSONObject(i)
                    if (a.optString("name").endsWith(".apk")) {
                        url = a.optString("browser_download_url")
                        break
                    }
                }
            }
            if (url == null) return Result.success()
            val pi = c.packageManager.getPackageInfo(c.packageName, 0)
            @Suppress("DEPRECATION")
            val cur = if (Build.VERSION.SDK_INT >= 28) pi.longVersionCode.toInt() else pi.versionCode
            if (n <= cur) return Result.success()

            val dir = File(c.cacheDir, "updates").apply { mkdirs() }
            val apk = File(dir, "update-$n.apk")
            dir.listFiles()?.forEach { if (it.name != apk.name) it.delete() }
            if (!apk.exists() || apk.length() == 0L) {
                if (!download(url, apk)) return Result.retry()
            }
            if (sp.getInt("notified", 0) != n) {
                notify(c, apk, j.optString("name", tag))
                sp.edit().putInt("notified", n).apply()
            }
            Result.success()
        } catch (e: Exception) {
            Result.retry()
        }
    }

    private fun get(u: String): String? {
        val cn = URL(u).openConnection() as HttpURLConnection
        cn.connectTimeout = 20000
        cn.readTimeout = 20000
        cn.setRequestProperty("Accept", "application/vnd.github+json")
        return try {
            if (cn.responseCode != 200) null else cn.inputStream.bufferedReader().readText()
        } finally {
            cn.disconnect()
        }
    }

    private fun download(u: String, dst: File): Boolean {
        val part = File(dst.parentFile, dst.name + ".part")
        val cn = URL(u).openConnection() as HttpURLConnection
        cn.connectTimeout = 30000
        cn.readTimeout = 60000
        cn.instanceFollowRedirects = true
        try {
            if (cn.responseCode != 200) return false
            val total = cn.contentLengthLong
            var got = 0L
            cn.inputStream.use { ins ->
                part.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val r = ins.read(buf)
                        if (r < 0) break
                        out.write(buf, 0, r)
                        got += r
                    }
                }
            }
            if (total > 0 && got != total) {
                part.delete()
                return false
            }
            return part.renameTo(dst)
        } finally {
            cn.disconnect()
        }
    }

    private fun notify(c: Context, apk: File, title: String) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel("updates", "Updates", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val uri = FileProvider.getUriForFile(c, c.packageName + ".updates", apk)
        val i = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val pi = PendingIntent.getActivity(
            c, 7, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(c, "updates")
        else @Suppress("DEPRECATION") android.app.Notification.Builder(c)
        b.setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("AI Chat — تحديث جاهز / Update ready")
            .setContentText("$title — اضغط للتثبيت / Tap to install")
            .setContentIntent(pi)
            .setAutoCancel(true)
        nm.notify(7001, b.build())
    }

    companion object {
        fun schedule(c: Context, repo: String, enabled: Boolean) {
            c.getSharedPreferences("upd", Context.MODE_PRIVATE).edit().putString("repo", repo).apply()
            val wm = WorkManager.getInstance(c)
            if (!enabled || repo.isEmpty()) {
                wm.cancelUniqueWork("auto_update")
                return
            }
            val req = PeriodicWorkRequestBuilder<UpdateWorker>(6, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build()
            wm.enqueueUniquePeriodicWork("auto_update", ExistingPeriodicWorkPolicy.UPDATE, req)
        }
    }
}

/** مزوّد ملفات خاص بالتحديث حتى لا يتعارض مع مزوّدات الإضافات الأخرى. */
class UpdateFileProvider : FileProvider()

package com.aichat.ai_chat

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Environment
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var player: MediaPlayer? = null
    private var tts: TextToSpeech? = null

    // نطق جملة بصوت الجهاز العربي؛ يُرجع false إن لم يتوفر صوت عربي.
    private fun speakArabic(text: String, result: MethodChannel.Result) {
        var replied = false
        fun reply(v: Boolean) {
            if (!replied) {
                replied = true
                runOnUiThread { result.success(v) }
            }
        }
        try {
            tts?.shutdown()
            tts = TextToSpeech(applicationContext) { status ->
                val t = tts
                if (status != TextToSpeech.SUCCESS || t == null) {
                    reply(false)
                    return@TextToSpeech
                }
                val ar = Locale("ar")
                val r = t.setLanguage(ar)
                if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) {
                    reply(false)
                    return@TextToSpeech
                }
                t.setSpeechRate(0.9f)
                t.setPitch(0.85f)
                t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) { reply(true) }
                    override fun onDone(id: String?) {}
                    @Deprecated("Deprecated in Java")
                    override fun onError(id: String?) { reply(false) }
                })
                val q = t.speak(text, TextToSpeech.QUEUE_FLUSH, null, "welcome")
                if (q != TextToSpeech.SUCCESS) reply(false)
            }
        } catch (e: Exception) {
            reply(false)
        }
    }

    override fun onDestroy() {
        try { tts?.shutdown() } catch (_: Exception) {}
        super.onDestroy()
    }

    private fun contactsGranted(): Boolean {
        return Build.VERSION.SDK_INT < 23 ||
            checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasAllFiles(): Boolean {
        return if (Build.VERSION.SDK_INT >= 30) {
            Environment.isExternalStorageManager()
        } else {
            Build.VERSION.SDK_INT < 23 ||
                checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun launch(i: Intent): Boolean {
        return try {
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun saveToDownloads(path: String, name: String): String {
        val src = File(path)
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("insert failed")
            contentResolver.openOutputStream(uri)?.use { out ->
                src.inputStream().use { it.copyTo(out) }
            } ?: throw IllegalStateException("open failed")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "Download/" + name
        }
        // أندرويد 9 وأقدم: مجلد التطبيق الخارجي (لا يحتاج صلاحية).
        val dir = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: filesDir
        dir.mkdirs()
        val dst = File(dir, name)
        src.copyTo(dst, overwrite = true)
        return dst.absolutePath
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wa")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enabled" -> {
                        val s = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: ""
                        result.success(s.contains(packageName))
                    }
                    "settings" -> {
                        val i = Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "battery" -> {
                        val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "playSound" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.success(false)
                        } else {
                            try {
                                player?.release()
                                val mp = MediaPlayer()
                                mp.setDataSource(path)
                                mp.setVolume(0.7f, 0.7f)
                                mp.setOnPreparedListener { it.start() }
                                mp.setOnCompletionListener { done ->
                                    done.release()
                                    if (player === done) player = null
                                }
                                player = mp
                                mp.prepareAsync()
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "scheduleUpdate" -> {
                        val repo = call.argument<String>("repo") ?: ""
                        val on = call.argument<Boolean>("enabled") ?: false
                        if (on && Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 77)
                        }
                        UpdateWorker.schedule(applicationContext, repo, on)
                        result.success(true)
                    }
                    "speak" -> {
                        val text = call.argument<String>("text")
                        if (text.isNullOrBlank()) result.success(false) else speakArabic(text, result)
                    }
                    "nativeDir" -> result.success(applicationInfo.nativeLibraryDir)
                    "filesAccess" -> result.success(hasAllFiles())
                    "requestFilesAccess" -> {
                        if (hasAllFiles()) {
                            result.success(true)
                        } else {
                            val uri = android.net.Uri.parse("package:" + packageName)
                            val i = if (Build.VERSION.SDK_INT >= 30) {
                                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, uri)
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)
                            }
                            if (!launch(i)) {
                                launch(Intent(Settings.ACTION_SETTINGS))
                            }
                            result.success(false)
                        }
                    }
                    "extRoot" -> result.success(Environment.getExternalStorageDirectory().absolutePath)
                    "apps" -> {
                        val pm = packageManager
                        val q = Intent(Intent.ACTION_MAIN)
                        q.addCategory(Intent.CATEGORY_LAUNCHER)
                        val list = pm.queryIntentActivities(q, 0).map { it.loadLabel(pm).toString() + "|" + it.activityInfo.packageName }
                        result.success(list)
                    }
                    "openApp" -> {
                        val pkg = call.argument<String>("package") ?: ""
                        val li = packageManager.getLaunchIntentForPackage(pkg)
                        result.success(if (li == null) false else launch(li))
                    }
                    "openUrl" -> {
                        val u = call.argument<String>("url") ?: ""
                        result.success(launch(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(u))))
                    }
                    "alarm" -> {
                        val i = Intent(AlarmClock.ACTION_SET_ALARM)
                        i.putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hour") ?: 0)
                        i.putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minute") ?: 0)
                        i.putExtra(AlarmClock.EXTRA_MESSAGE, call.argument<String>("label") ?: "")
                        result.success(launch(i))
                    }
                    "timer" -> {
                        val i = Intent(AlarmClock.ACTION_SET_TIMER)
                        i.putExtra(AlarmClock.EXTRA_LENGTH, call.argument<Int>("seconds") ?: 60)
                        i.putExtra(AlarmClock.EXTRA_MESSAGE, call.argument<String>("label") ?: "")
                        result.success(launch(i))
                    }
                    "sms" -> {
                        val n = call.argument<String>("number") ?: ""
                        val i = Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("smsto:" + n))
                        i.putExtra("sms_body", call.argument<String>("body") ?: "")
                        result.success(launch(i))
                    }
                    "email" -> {
                        val to = call.argument<String>("to") ?: ""
                        val i = Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:" + to))
                        i.putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject") ?: "")
                        i.putExtra(Intent.EXTRA_TEXT, call.argument<String>("body") ?: "")
                        result.success(launch(i))
                    }
                    "settingsScreen" -> {
                        val action = when (call.argument<String>("name") ?: "main") {
                            "wifi" -> Settings.ACTION_WIFI_SETTINGS
                            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
                            "display" -> Settings.ACTION_DISPLAY_SETTINGS
                            "sound" -> Settings.ACTION_SOUND_SETTINGS
                            "location" -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
                            "battery" -> Settings.ACTION_BATTERY_SAVER_SETTINGS
                            "apps" -> Settings.ACTION_APPLICATION_SETTINGS
                            "storage" -> Settings.ACTION_INTERNAL_STORAGE_SETTINGS
                            "date" -> Settings.ACTION_DATE_SETTINGS
                            "language" -> Settings.ACTION_LOCALE_SETTINGS
                            "airplane" -> Settings.ACTION_AIRPLANE_MODE_SETTINGS
                            else -> Settings.ACTION_SETTINGS
                        }
                        result.success(launch(Intent(action)))
                    }
                    "dial" -> {
                        val n = call.argument<String>("number") ?: ""
                        val i = Intent(Intent.ACTION_DIAL, android.net.Uri.fromParts("tel", n, null))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "saveDownload" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        if (path == null || name == null) {
                            result.error("args", "missing arguments", null)
                        } else {
                            try {
                                result.success(saveToDownloads(path, name))
                            } catch (e: Exception) {
                                result.error("save", e.message, null)
                            }
                        }
                    }
                    "contacts" -> result.success(contactsGranted())
                    "requestContacts" -> {
                        if (contactsGranted()) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= 23) {
                            pending = result
                            requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), 77)
                        } else {
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 77) {
            pending?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
            pending = null
        }
    }
}

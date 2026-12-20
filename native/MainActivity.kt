package com.aichat.ai_chat

import android.Manifest
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.os.Build
import android.os.Environment
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import android.speech.RecognizerIntent
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var player: MediaPlayer? = null
    private var tts: TextToSpeech? = null
    private var voiceCh: MethodChannel? = null
    private var listenResult: MethodChannel.Result? = null
    private var tts2: TextToSpeech? = null
    private var tts2Ready = false
    private val mediaExec = Executors.newSingleThreadExecutor()

    private fun scaleBitmap(b: Bitmap, maxSide: Int): Bitmap {
        val m = maxOf(b.width, b.height)
        if (m <= maxSide) return b
        val k = maxSide.toFloat() / m
        return Bitmap.createScaledBitmap(b, maxOf(1, (b.width * k).toInt()), maxOf(1, (b.height * k).toInt()), true)
    }

    private fun saveJpeg(b: Bitmap, f: File) {
        f.parentFile?.mkdirs()
        FileOutputStream(f).use { b.compress(Bitmap.CompressFormat.JPEG, 82, it) }
    }

    private fun decodeImage(path: String, maxSide: Int): Bitmap? {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, o)
        if (o.outWidth <= 0 || o.outHeight <= 0) return null
        var sample = 1
        while (maxOf(o.outWidth, o.outHeight) / (sample * 2) >= maxSide) sample *= 2
        var b = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        val deg = try {
            when (ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
                6 -> 90
                3 -> 180
                8 -> 270
                else -> 0
            }
        } catch (e: Exception) { 0 }
        if (deg != 0) {
            val m = Matrix()
            m.postRotate(deg.toFloat())
            b = Bitmap.createBitmap(b, 0, 0, b.width, b.height, m, true)
        }
        return scaleBitmap(b, maxSide)
    }

    private var lastUtt = ""
    private var uttN = 0

    // تقسيم النص الطويل عند حدود الجمل حتى لا يتجاوز حدّ محرّك النطق.
    private fun splitText(t: String, max: Int): List<String> {
        val out = ArrayList<String>()
        var rest = t
        while (rest.length > max) {
            var cut = rest.lastIndexOfAny(charArrayOf('.', '!', '?', '؟', '\n', '،', ','), max)
            if (cut < max / 2) cut = rest.lastIndexOf(' ', max)
            if (cut < 1) cut = max
            out.add(rest.substring(0, cut + 1).trim())
            rest = rest.substring(cut + 1)
        }
        if (rest.isNotBlank()) out.add(rest.trim())
        return out
    }

    private fun speakText(text: String, lang: String, result: MethodChannel.Result) {
        var replied = false
        fun reply(v: String) {
            if (!replied) {
                replied = true
                runOnUiThread { result.success(v) }
            }
        }
        fun go() {
            val t = tts2
            if (t == null) { reply("fail"); return }
            val r = t.setLanguage(Locale(lang))
            if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) {
                reply("nolang")
                return
            }
            t.setSpeechRate(0.95f)
            val max = (TextToSpeech.getMaxSpeechInputLength() - 100).coerceAtLeast(500)
            val parts = splitText(text, max)
            t.stop()
            uttN++
            lastUtt = "u$uttN-last"
            parts.forEachIndexed { idx, c ->
                val id = if (idx == parts.size - 1) lastUtt else "u$uttN-$idx"
                t.speak(c, if (idx == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, id)
            }
            reply("ok")
        }
        try {
            if (tts2Ready) {
                go()
            } else {
                tts2 = TextToSpeech(applicationContext) { status ->
                    if (status == TextToSpeech.SUCCESS) {
                        tts2Ready = true
                        tts2?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                            override fun onStart(id: String?) {}
                            override fun onDone(id: String?) {
                                if (id == lastUtt) runOnUiThread { voiceCh?.invokeMethod("done", null) }
                            }
                            @Deprecated("Deprecated in Java")
                            override fun onError(id: String?) {
                                if (id == lastUtt) runOnUiThread { voiceCh?.invokeMethod("done", null) }
                            }
                        })
                        runOnUiThread { go() }
                    } else {
                        reply("fail")
                    }
                }
            }
        } catch (e: Exception) {
            reply("fail")
        }
    }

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
        try { tts2?.shutdown() } catch (_: Exception) {}
        mediaExec.shutdown()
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "media").setMethodCallHandler { call, result ->
            when (call.method) {
                "imageScaled" -> {
                    val src = call.argument<String>("src") ?: ""
                    val out = call.argument<String>("out") ?: ""
                    val max = call.argument<Int>("max") ?: 1280
                    mediaExec.execute {
                        try {
                            val b = decodeImage(src, max)
                            if (b == null) {
                                runOnUiThread { result.success(null) }
                            } else {
                                saveJpeg(b, File(out))
                                runOnUiThread { result.success(out) }
                            }
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("img", e.message ?: "image error", null) }
                        }
                    }
                }
                "analyzeImage" -> {
                    val src = call.argument<String>("src") ?: ""
                    mediaExec.execute {
                        try {
                            val bmp = decodeImage(src, 1280)
                            if (bmp == null) {
                                runOnUiThread { result.success(null) }
                            } else {
                                val img = InputImage.fromBitmap(bmp, 0)
                                val labeler = ImageLabeling.getClient(ImageLabelerOptions.DEFAULT_OPTIONS)
                                val labels = Tasks.await(labeler.process(img)).map {
                                    mapOf("text" to it.text, "conf" to it.confidence.toDouble())
                                }
                                labeler.close()
                                val rec = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                                val txt = try { Tasks.await(rec.process(img)).text } catch (e: Throwable) { "" }
                                rec.close()
                                val res = mapOf("labels" to labels, "text" to txt)
                                runOnUiThread { result.success(res) }
                            }
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("analyze", e.message ?: "analysis error", null) }
                        }
                    }
                }
                "videoFrames" -> {
                    val src = call.argument<String>("src") ?: ""
                    val dir = call.argument<String>("dir") ?: ""
                    val count = (call.argument<Int>("count") ?: 8).coerceIn(1, 16)
                    val max = call.argument<Int>("max") ?: 768
                    val fromMs = (call.argument<Number>("fromMs") ?: 0).toLong()
                    val toMs = (call.argument<Number>("toMs") ?: 0).toLong()
                    mediaExec.execute {
                        val r = MediaMetadataRetriever()
                        try {
                            if (src.startsWith("http://") || src.startsWith("https://")) {
                                r.setDataSource(src, HashMap<String, String>())
                            } else {
                                r.setDataSource(src)
                            }
                            val dur = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
                            var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
                            var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
                            val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
                            if (rot == 90 || rot == 270) { val t = w; w = h; h = t }
                            if (dur <= 0L) throw IllegalStateException("could not read the video (unsupported format or empty)")
                            val from = fromMs.coerceIn(0L, dur)
                            val to = if (toMs <= 0L || toMs > dur) dur else toMs
                            if (to <= from) throw IllegalStateException("invalid time range")
                            File(dir).mkdirs()
                            val frames = ArrayList<Map<String, Any>>()
                            for (i in 0 until count) {
                                val t = from + (to - from) * (2L * i + 1) / (2L * count)
                                val bmp = r.getFrameAtTime(t * 1000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: continue
                                val f = File(dir, "f$i.jpg")
                                saveJpeg(scaleBitmap(bmp, max), f)
                                frames.add(mapOf("path" to f.absolutePath, "timeMs" to t))
                            }
                            if (frames.isEmpty()) throw IllegalStateException("no frames could be extracted")
                            val res = mapOf("durationMs" to dur, "width" to w, "height" to h, "frames" to frames)
                            runOnUiThread { result.success(res) }
                        } catch (e: Throwable) {
                            runOnUiThread { result.error("video", e.message ?: "video error", null) }
                        } finally {
                            try { r.release() } catch (_: Throwable) {}
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        voiceCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "voice")
        voiceCh?.setMethodCallHandler { call, result ->
            when (call.method) {
                "listen" -> {
                    if (listenResult != null) {
                        result.success(null)
                    } else {
                        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE, call.argument<String>("lang") ?: "ar-EG")
                            putExtra(RecognizerIntent.EXTRA_PROMPT, call.argument<String>("prompt") ?: "")
                        }
                        try {
                            listenResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(i, 91)
                        } catch (e: Exception) {
                            listenResult = null
                            result.error("no_recognizer", "no recognizer", null)
                        }
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val lang = call.argument<String>("lang") ?: "ar"
                    if (text.isBlank()) result.success("fail") else speakText(text, lang, result)
                }
                "stop" -> {
                    try { tts2?.stop() } catch (_: Exception) {}
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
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

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 91) {
            val r = listenResult
            listenResult = null
            val list = if (resultCode == RESULT_OK) data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS) else null
            r?.success(list?.firstOrNull())
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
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

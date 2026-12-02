package com.aichat.ai_chat

import android.Manifest
import android.app.Notification
import android.app.RemoteInput
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.ContactsContract
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

class WaService : NotificationListenerService() {
    private val history = HashMap<String, MutableList<Pair<String, String>>>()
    private val seen = LinkedHashSet<String>()
    private val sent = LinkedHashSet<String>()
    private val replyTimes = HashMap<String, MutableList<Long>>()

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        if (Build.VERSION.SDK_INT >= 24) {
            try {
                requestRebind(ComponentName(this, WaService::class.java))
            } catch (_: Throwable) {
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            handle(sbn)
        } catch (_: Throwable) {
        }
    }

    private fun parseList(s: String?): List<String> =
        (s ?: "").split(",", "،", ";", "\n").map { it.trim() }.filter { it.isNotEmpty() }

    private fun digits(s: String): String = s.filter { it.isDigit() }

    private fun sameNumber(a: String, b: String): Boolean {
        val n = minOf(a.length, b.length, 9)
        return n >= 7 && a.takeLast(n) == b.takeLast(n)
    }

    private fun contactName(number: String): String? {
        if (Build.VERSION.SDK_INT >= 23 &&
            checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED
        ) return null
        val uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
        val c = contentResolver.query(uri, arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME), null, null, null)
            ?: return null
        c.use {
            if (it.moveToFirst()) return it.getString(0)
        }
        return null
    }

    private fun isAllowed(title: String, entries: List<String>): Boolean {
        val titleDigits = digits(title)
        val tl = title.trim().lowercase()
        for (e in entries) {
            val d = digits(e)
            if (d.length >= 7) {
                if (titleDigits.length >= 7 && sameNumber(d, titleDigits)) return true
                val name = contactName(e.trim())
                if (name != null && name.trim().lowercase() == tl) return true
            } else if (e.trim().lowercase() == tl) {
                return true
            }
        }
        return false
    }

    private fun handle(sbn: StatusBarNotification) {
        if (sbn.packageName != "com.whatsapp" && sbn.packageName != "com.whatsapp.w4b") return
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.wa_on", false)) return
        val allMode = prefs.getBoolean("flutter.wa_all", false)
        val entries = parseList(prefs.getString("flutter.wa_allowed", ""))
        val blocked = parseList(prefs.getString("flutter.wa_block", ""))
        if (!allMode && entries.isEmpty()) return

        val n = sbn.notification
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        val extras = n.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: return
        if (allMode) {
            if (extras.getBoolean("android.isGroupConversation", false) ||
                extras.getCharSequence("android.conversationTitle") != null
            ) return
            if (blocked.isNotEmpty() && isAllowed(title, blocked)) return
        } else if (!isAllowed(title, entries)) {
            return
        }

        val texts = ArrayList<String>()
        val keys = ArrayList<String>()
        val msgs = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        if (msgs != null && msgs.isNotEmpty()) {
            val minTime = System.currentTimeMillis() - 120000
            for (m in msgs) {
                val b = m as? Bundle ?: continue
                val t = b.getCharSequence("text")?.toString()?.trim()
                if (t.isNullOrEmpty()) continue
                val time = b.getLong("time", n.`when`)
                if (time < minTime) continue
                texts.add(t)
                keys.add("$title|$time|$t")
            }
        } else {
            val t = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()
            if (!t.isNullOrEmpty()) {
                texts.add(t)
                keys.add("$title|${n.`when`}|$t")
            }
        }
        if (texts.isEmpty()) return

        val fresh = ArrayList<String>()
        synchronized(this) {
            for (i in texts.indices) {
                if (sent.contains(texts[i])) continue
                if (seen.add(keys[i])) fresh.add(texts[i])
            }
            while (seen.size > 300) seen.remove(seen.first())
        }
        if (fresh.isEmpty()) return
        val userText = fresh.joinToString("\n")

        val action = findReply(n) ?: return
        synchronized(this) {
            val now = System.currentTimeMillis()
            val l = replyTimes.getOrPut(title) { mutableListOf() }
            l.removeAll { it < now - 600000 }
            if (l.size >= 6) return
            l.add(now)
        }
        Thread {
            try {
                val cfg = JSONObject(prefs.getString("flutter.cfg", "{}") ?: "{}")
                val reply = ask(cfg, title, userText) ?: return@Thread
                val out = if (reply.length > 4000) reply.substring(0, 4000) else reply
                synchronized(this) {
                    sent.add(out)
                    while (sent.size > 50) sent.remove(sent.first())
                }
                send(action, out)
            } catch (_: Throwable) {
            }
        }.start()
    }

    private fun findReply(n: Notification): Notification.Action? {
        val acts = n.actions
        if (acts != null) {
            for (a in acts) {
                val ri = a.remoteInputs
                if (ri != null && ri.isNotEmpty()) return a
            }
        }
        for (a in Notification.WearableExtender(n).actions) {
            val ri = a.remoteInputs
            if (ri != null && ri.isNotEmpty()) return a
        }
        return null
    }

    private fun send(a: Notification.Action, reply: String) {
        val inputs = a.remoteInputs
        val intent = Intent()
        val b = Bundle()
        b.putCharSequence(inputs[0].resultKey, reply)
        RemoteInput.addResultsToIntent(inputs, intent, b)
        a.actionIntent.send(this, 0, intent)
    }

    private fun ask(cfg: JSONObject, chat: String, userText: String): String? {
        val base = cfg.optString("baseUrl").trim().trimEnd('/')
        val model = cfg.optString("model").trim()
        if (base.isEmpty() || model.isEmpty()) return null

        val msgs = JSONArray()
        val sys = cfg.optString("system").trim()
        if (sys.isNotEmpty()) msgs.put(JSONObject().put("role", "system").put("content", sys))
        val h = synchronized(history) {
            val l = history.getOrPut(chat) { mutableListOf() }
            l.add(Pair("user", userText))
            while (l.size > 20) l.removeAt(0)
            l.toList()
        }
        for (p in h) msgs.put(JSONObject().put("role", p.first).put("content", p.second))

        val body = JSONObject()
            .put("model", model)
            .put("messages", msgs)
            .put("temperature", cfg.optDouble("temp", 0.7))
            .toString()

        val conn = URL("$base/chat/completions").openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 20000
            conn.readTimeout = 90000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
            val key = cfg.optString("apiKey").trim()
            if (key.isNotEmpty()) conn.setRequestProperty("Authorization", "Bearer $key")
            conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            if (conn.responseCode != 200) return null
            val resp = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            val out = JSONObject(resp).getJSONArray("choices").getJSONObject(0)
                .getJSONObject("message").optString("content").trim()
            if (out.isEmpty()) return null
            synchronized(history) { history[chat]?.add(Pair("assistant", out)) }
            return out
        } finally {
            conn.disconnect()
        }
    }
}

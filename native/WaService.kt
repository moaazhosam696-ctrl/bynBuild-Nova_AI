package com.aichat.ai_chat

import android.app.Notification
import android.app.RemoteInput
import android.content.Intent
import android.os.Bundle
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

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            handle(sbn)
        } catch (_: Throwable) {
        }
    }

    private fun handle(sbn: StatusBarNotification) {
        if (sbn.packageName != "com.whatsapp" && sbn.packageName != "com.whatsapp.w4b") return
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        if (!prefs.getBoolean("flutter.wa_on", false)) return
        val allowed = (prefs.getString("flutter.wa_allowed", "") ?: "")
            .split(",", "،")
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() }
        if (allowed.isEmpty()) return

        val n = sbn.notification
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        val extras = n.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: return
        if (title.lowercase() !in allowed) return

        var text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        var time = n.`when`
        val msgs = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        if (msgs != null && msgs.isNotEmpty()) {
            val last = msgs[msgs.size - 1] as? Bundle
            val t = last?.getCharSequence("text")?.toString()
            if (!t.isNullOrBlank()) {
                text = t
                time = last.getLong("time", time)
            }
        }
        val msg = text?.trim()
        if (msg.isNullOrEmpty()) return

        synchronized(this) {
            if (sent.contains(msg)) return
            val key = "$title|$time|$msg"
            if (!seen.add(key)) return
            if (seen.size > 200) seen.remove(seen.first())
        }

        val action = findReply(n) ?: return
        Thread {
            try {
                val cfg = JSONObject(prefs.getString("flutter.cfg", "{}") ?: "{}")
                val reply = ask(cfg, title, msg) ?: return@Thread
                val out = if (reply.length > 4000) reply.substring(0, 4000) else reply
                synchronized(this) {
                    sent.add(out)
                    if (sent.size > 50) sent.remove(sent.first())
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

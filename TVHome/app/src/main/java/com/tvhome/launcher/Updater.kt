package com.tvhome.launcher

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * In-app updates: GitHub builds every push into the "latest" release. This checks its version.json,
 * downloads the APK and hands it to Android's own installer (you confirm "Install" on screen).
 * Progress goes to the page as window.__upd({...}).
 */
class Updater(private val act: Activity, private val js: (String) -> Unit) {
    private val base = "https://github.com/Ollyisgreat/iptv-home/releases/latest/download/"
    private val apkName = when (BuildConfig.FLAVOR) {
        "tablet" -> "TVHome-Tablet.apk"
        "share" -> "TVHome-Share.apk"   // a shared copy only ever updates to the shared build
        else -> "TVHome.apk"
    }
    private val action = act.packageName + ".UPDATE_STATUS"
    @Volatile private var busy = false

    private fun send(o: JSONObject) = js("window.__upd&&window.__upd(${o})")
    private fun status(st: String, vararg kv: Pair<String, Any>) =
        send(JSONObject().put("st", st).apply { kv.forEach { put(it.first, it.second) } })

    private fun open(url: String): HttpURLConnection {
        var u = url
        repeat(8) {
            val c = URL(u).openConnection() as HttpURLConnection
            c.instanceFollowRedirects = false
            c.connectTimeout = 15000; c.readTimeout = 30000
            c.setRequestProperty("User-Agent", "TVHome-updater")
            c.setRequestProperty("Cache-Control", "no-cache")
            val code = c.responseCode
            if (code in 300..399) { u = URL(URL(u), c.getHeaderField("Location")).toString(); c.disconnect(); return@repeat }
            if (code != 200) throw Exception("GitHub said HTTP $code")
            return c
        }
        throw Exception("Too many redirects")
    }

    /** what's on GitHub: {code, name} */
    fun check() {
        Thread {
            try {
                val txt = open(base + "version.json?t=" + System.currentTimeMillis()).inputStream.bufferedReader().readText()
                val j = JSONObject(txt)
                status("check", "code" to j.optInt("code"), "name" to j.optString("name"), "mine" to BuildConfig.VERSION_CODE)
            } catch (e: Exception) {
                status("error", "msg" to ("Couldn't check for updates: " + (e.message ?: "offline")))
            }
        }.start()
    }

    fun install() {
        if (busy) return
        // Android 8+: TV Home needs "install unknown apps" switched on once
        if (Build.VERSION.SDK_INT >= 26 && !act.packageManager.canRequestPackageInstalls()) {
            status("perm")
            act.runOnUiThread {
                try {
                    act.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + act.packageName))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (_: Exception) {
                    try { act.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
                }
            }
            return
        }
        busy = true
        Thread {
            try {
                val dir = File(act.cacheDir, "update").apply { mkdirs() }
                val apk = File(dir, apkName)
                val c = open(base + apkName)
                val total = c.contentLength.toLong()
                var got = 0L; var last = 0L
                c.inputStream.use { inp ->
                    apk.outputStream().use { out ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = inp.read(buf); if (n < 0) break
                            out.write(buf, 0, n); got += n
                            val now = System.currentTimeMillis()
                            if (now - last > 300) { last = now; status("dl", "got" to got, "total" to total) }
                        }
                    }
                }
                status("installing")
                val pi = act.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(act.packageName)
                val id = pi.createSession(params)
                pi.openSession(id).use { s ->
                    s.openWrite("tvhome.apk", 0, apk.length()).use { out -> apk.inputStream().use { it.copyTo(out) }; s.fsync(out) }
                    registerReceiver()
                    val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                    val pending = PendingIntent.getBroadcast(act, id, Intent(action).setPackage(act.packageName), flags)
                    s.commit(pending.intentSender)
                }
            } catch (e: Exception) {
                busy = false
                status("error", "msg" to ("Update failed: " + (e.message ?: e.javaClass.simpleName)))
            }
        }.start()
    }

    private var receiver: BroadcastReceiver? = null
    private fun registerReceiver() {
        if (receiver != null) return
        val r = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, i: Intent) {
                when (val st = i.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        @Suppress("DEPRECATION")
                        val confirm = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                        if (confirm != null) {
                            status("confirm")
                            try { act.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (e: Exception) {
                                busy = false; status("error", "msg" to "Couldn't open the installer")
                            }
                        }
                    }
                    PackageInstaller.STATUS_SUCCESS -> { busy = false; status("done") }
                    else -> {
                        busy = false
                        val msg = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "status $st"
                        status("error", "msg" to (if (st == PackageInstaller.STATUS_FAILURE_ABORTED) "Update cancelled" else "Update failed: $msg"))
                    }
                }
            }
        }
        receiver = r
        if (Build.VERSION.SDK_INT >= 33) act.registerReceiver(r, IntentFilter(action), Context.RECEIVER_NOT_EXPORTED)
        else act.registerReceiver(r, IntentFilter(action))
    }

    fun release() { receiver?.let { try { act.unregisterReceiver(it) } catch (_: Exception) {} }; receiver = null }
}

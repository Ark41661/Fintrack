package com.fintrack.fintrack

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * 100% Offline Notification Listener untuk menangkap notifikasi transaksi
 * dari bank & e-wallet Indonesia ke Draft Inbox lokal (SharedPreferences).
 * Tidak ada data yang pernah dikirim ke server/internet.
 */
class FinTrackNotificationListener : NotificationListenerService() {

    companion object {
        const val PREFS_NAME = "fintrack_native_prefs"
        const val KEY_AUTO_CAPTURE_ENABLED = "auto_capture_enabled"
        const val KEY_PENDING_DRAFTS = "pending_drafts_json"
        private const val MAX_DRAFTS = 30

        private val FINANCIAL_PACKAGE_HINTS = listOf(
            "bca",
            "mandiri",
            "livin",
            "bri",
            "brimo",
            "bni",
            "wondr",
            "seabank",
            "jago",
            "blu",
            "gojek",
            "gopay",
            "ovo",
            "dana",
            "shopee",
            "linkaja",
            "flip",
            "cimb",
            "octo",
            "permata",
            "jenius",
            "danamon",
            "bsi"
        )

        private val CURRENCY_REGEX = Regex("(?:rp\\.?|idr)\\s*[0-9][0-9.,]{2,}", RegexOption.IGNORE_CASE)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val prefs = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_AUTO_CAPTURE_ENABLED, false)) return

        val pkg = sbn.packageName?.lowercase() ?: return
        if (pkg == applicationContext.packageName.lowercase()) return
        if (FINANCIAL_PACKAGE_HINTS.none { pkg.contains(it) }) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim()
            ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()
            ?: ""

        val combined = "$title $text".trim()
        if (combined.isEmpty() || !CURRENCY_REGEX.containsMatchIn(combined)) return

        synchronized(FinTrackNotificationListener::class.java) {
            val raw = prefs.getString(KEY_PENDING_DRAFTS, "[]") ?: "[]"
            val arr = try {
                JSONArray(raw)
            } catch (_: Exception) {
                JSONArray()
            }

            // Deduplicate identical notifications posted within 15 seconds
            val nowTs = sbn.postTime
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                if (item.optString("pkg") == sbn.packageName &&
                    item.optString("body") == text &&
                    kotlin.math.abs(nowTs - item.optLong("ts")) < 15_000L
                ) {
                    return
                }
            }

            val obj = JSONObject().apply {
                put("id", UUID.randomUUID().toString())
                put("pkg", sbn.packageName ?: "")
                put("title", title)
                put("body", text)
                put("ts", nowTs)
            }

            val updated = JSONArray()
            updated.put(obj)
            val limit = kotlin.math.min(arr.length(), MAX_DRAFTS - 1)
            for (i in 0 until limit) {
                updated.put(arr.get(i))
            }

            prefs.edit().putString(KEY_PENDING_DRAFTS, updated.toString()).apply()
        }
    }
}

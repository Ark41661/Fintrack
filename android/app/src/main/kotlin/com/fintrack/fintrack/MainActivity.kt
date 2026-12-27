package com.fintrack.fintrack

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File

class MainActivity : FlutterFragmentActivity() {

    companion object {
        const val CHANNEL_NAME = "com.fintrack.fintrack/native"
        const val ACTION_QUICK_RECORD = "com.fintrack.fintrack.ACTION_QUICK_RECORD"
        const val EXTRA_LAUNCH_ACTION = "launch_action"
    }

    private var pendingLaunchAction: String? = null
    private var methodChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchAction(intent)
        val action = pendingLaunchAction
        if (action != null) {
            methodChannel?.invokeMethod("onLaunchAction", action)
        }
    }

    private fun captureLaunchAction(intent: Intent?) {
        if (intent == null) return
        val extra = intent.getStringExtra(EXTRA_LAUNCH_ACTION)
        if (!extra.isNullOrBlank()) {
            pendingLaunchAction = extra
        } else if (intent.action == ACTION_QUICK_RECORD) {
            pendingLaunchAction = "quick_record"
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            val prefs = applicationContext.getSharedPreferences(
                FinTrackNotificationListener.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            when (call.method) {
                "isNotificationListenerEnabled" -> {
                    val flat = Settings.Secure.getString(
                        contentResolver,
                        "enabled_notification_listeners"
                    ) ?: ""
                    val target = ComponentName(this, FinTrackNotificationListener::class.java)
                        .flattenToString()
                    result.success(flat.contains(target) || flat.contains(packageName))
                }
                "openNotificationListenerSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "openAppDetailsSettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null)
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "setPrivacyScreenEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                }
                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        try {
                            val file = File(filePath)
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(installIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }
                }
                "setAutoCaptureEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    prefs.edit()
                        .putBoolean(FinTrackNotificationListener.KEY_AUTO_CAPTURE_ENABLED, enabled)
                        .apply()
                    result.success(true)
                }
                "getPendingDrafts" -> {
                    val raw = prefs.getString(
                        FinTrackNotificationListener.KEY_PENDING_DRAFTS,
                        "[]"
                    ) ?: "[]"
                    result.success(raw)
                }
                "removeDraft" -> {
                    val id = call.argument<String>("id") ?: ""
                    val raw = prefs.getString(
                        FinTrackNotificationListener.KEY_PENDING_DRAFTS,
                        "[]"
                    ) ?: "[]"
                    val arr = try { JSONArray(raw) } catch (_: Exception) { JSONArray() }
                    val next = JSONArray()
                    for (i in 0 until arr.length()) {
                        val obj = arr.optJSONObject(i) ?: continue
                        if (obj.optString("id") != id) {
                            next.put(obj)
                        }
                    }
                    prefs.edit()
                        .putString(FinTrackNotificationListener.KEY_PENDING_DRAFTS, next.toString())
                        .apply()
                    result.success(true)
                }
                "clearAllDrafts" -> {
                    prefs.edit()
                        .putString(FinTrackNotificationListener.KEY_PENDING_DRAFTS, "[]")
                        .apply()
                    result.success(true)
                }
                "consumeLaunchAction" -> {
                    val action = pendingLaunchAction
                    pendingLaunchAction = null
                    result.success(action)
                }
                else -> result.notImplemented()
            }
        }
    }
}

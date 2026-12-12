package com.babygo.babygo_front

import android.app.ActivityManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 番茄专注设备管控通道，以及 APK 应用内安装。
 */
class MainActivity : FlutterActivity() {
    private val lockChannelName = "com.babygo.app/device_lock"
    private val updaterChannelName = "com.babygo.app/updater"
    private val guardChannelName = "com.babygo.app/app_guard"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureGuardChannel(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, lockChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startLockTask" -> {
                        try {
                            startLockTask()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "stopLockTask" -> {
                        try {
                            stopLockTask()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "isLockTaskMode" -> {
                        result.success(isInLockTaskMode())
                    }
                    "keepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    "getDeviceInfo" -> {
                        val info = hashMapOf(
                            "platform" to "android",
                            "lockSupported" to true,
                            "manufacturer" to Build.MANUFACTURER,
                            "model" to Build.MODEL,
                            "sdk" to Build.VERSION.SDK_INT,
                            "inLockTask" to isInLockTaskMode()
                        )
                        result.success(info)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("NO_PATH", "缺少安装包路径", null)
                        return@setMethodCallHandler
                    }
                    try {
                        result.success(installApk(path))
                    } catch (e: Exception) {
                        result.error("INSTALL_FAILED", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun installApk(path: String): Map<String, Any> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                .setData(Uri.parse("package:$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            return hashMapOf("needPermission" to true, "ok" to false)
        }

        val file = File(path)
        if (!file.exists()) {
            throw IllegalArgumentException("安装包不存在")
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return hashMapOf("needPermission" to false, "ok" to true)
    }

    private fun configureGuardChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, guardChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "authorizationStatus" -> result.success(mapOf(
                        "ok" to true,
                        "status" to if (AppGuardStore.hasUsageAccess(this)) "granted" else "notDetermined"
                    ))
                    "requestAuthorization" -> {
                        AppGuardStore.openUsageAccessSettings(this)
                        result.success(mapOf("ok" to true))
                    }
                    "applyCommitment" -> {
                        val id = call.argument<Int>("commitment_id") ?: -1
                        val rules = call.argument<String>("rules") ?: "{}"
                        val blocked = try {
                            val obj = org.json.JSONObject(rules)
                            obj.optJSONArray("blocked_packages")?.toString() ?: "[]"
                        } catch (e: Exception) { "[]" }
                        AppGuardStore.prefs(this).edit()
                            .putString("commitment_rules_$id", rules)
                            .putString("blocked_packages", blocked)
                            .apply()
                        val intent = Intent(this, AppGuardService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(mapOf("ok" to true))
                    }
                    "revokeCommitment" -> {
                        val id = call.argument<Int>("commitment_id") ?: -1
                        AppGuardStore.prefs(this).edit().remove("commitment_rules_$id").apply()
                        stopService(Intent(this, AppGuardService::class.java))
                        result.success(mapOf("ok" to true))
                    }
                    "activeCommitments" -> {
                        val prefs = AppGuardStore.prefs(this)
                        val ids = prefs.all.keys.filter { it.startsWith("commitment_rules_") }
                            .mapNotNull { it.removePrefix("commitment_rules_").toIntOrNull() }
                        result.success(mapOf("ok" to true, "ids" to ids))
                    }
                    "usageMinutes" -> {
                        val days = call.argument<Int>("days") ?: 1
                        val minutes = mutableMapOf<String, Int>()
                        if (AppGuardStore.hasUsageAccess(this)) {
                            val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
                            val end = System.currentTimeMillis()
                            val start = end - days * 24 * 60 * 60 * 1000L
                            usm?.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
                                ?.forEach { stat ->
                                    val m = (stat.totalTimeInForeground / 60000L).toInt()
                                    if (m > 0) minutes[stat.packageName] = m
                                }
                        }
                        result.success(mapOf("ok" to true, "minutes" to minutes))
                    }
                    "listInstalledApps" -> {
                        // 只返回用户可手动打开的应用（带 launcher 入口），排除自身。
                        // iOS 端由系统 FamilyActivityPicker 承担，不会走这里。
                        val pm = packageManager
                        val apps = pm.getInstalledApplications(0)
                            .filter { app ->
                                app.packageName != packageName &&
                                    pm.getLaunchIntentForPackage(app.packageName) != null
                            }
                            .map { app ->
                                mapOf(
                                    "package" to app.packageName,
                                    "name" to app.loadLabel(pm).toString(),
                                    "system" to ((app.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0)
                                )
                            }
                            .sortedBy { (it["name"] as? String ?: "").lowercase() }
                        result.success(mapOf("ok" to true, "apps" to apps))
                    }
                    "guardAlive" -> {
                        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val alive = am.getRunningServices(Int.MAX_VALUE)
                            ?.any { it.service.className == AppGuardService::class.java.name } ?: false
                        result.success(mapOf("ok" to true, "alive" to alive))
                    }
                    "openSettings" -> {
                        AppGuardStore.openUsageAccessSettings(this)
                        result.success(mapOf("ok" to true))
                    }
                    "getPushToken" -> {
                        // 系统推送 token 由集成的厂商 SDK（极光/个推等）写入本地。
                        // 未集成时返回空，前端优雅降级，不影响主流程。
                        val token = AppGuardStore.prefs(this).getString("push_token", "") ?: ""
                        result.success(mapOf("ok" to true, "token" to token, "platform" to "android"))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isInLockTaskMode(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
        } else {
            @Suppress("DEPRECATION")
            am.isInLockTaskMode
        }
    }
}

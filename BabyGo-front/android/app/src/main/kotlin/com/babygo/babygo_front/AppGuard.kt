package com.babygo.babygo_front

import android.app.*
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat

private const val PREFS = "babygo_app_guard"
private const val KEY_RULES = "commitment_rules"      // Map<int, String(rules json)>
private const val KEY_BLOCKED = "blocked_packages"     // JSON 数组字符串
private const val CHANNEL_ID = "babygo_guard"

object AppGuardStore {
    fun prefs(ctx: Context): SharedPreferences = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun hasUsageAccess(ctx: Context): Boolean {
        return try {
            val appOps = ctx.getSystemService(Context.APP_OPS_SERVICE) as android.app.AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                    android.os.Process.myUid(), ctx.packageName
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                    android.os.Process.myUid(), ctx.packageName
                )
            }
            mode == android.app.AppOpsManager.MODE_ALLOWED
        } catch (e: Exception) {
            false
        }
    }

    fun openUsageAccessSettings(ctx: Context) {
        try {
            ctx.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            ctx.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    fun findTopPackage(ctx: Context): String? {
        if (!hasUsageAccess(ctx)) return null
        val usm = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return null
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - 2000, now) ?: return null
        val ev = UsageEvents.Event()
        var top: String? = null
        while (events.hasNextEvent()) {
            events.getNextEvent(ev)
            if (ev.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) top = ev.packageName
        }
        return top
    }
}

/** 前台服务：轮询前台 App，命中黑名单则弹出拦截页。保活失败时 App 会主动上报 service_off。 */
class AppGuardService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var lastQuery = 0L
    private var lastTop: String? = null

    private val poll = object : Runnable {
        override fun run() {
            try {
                val top = AppGuardStore.findTopPackage(this@AppGuardService)
                // 关键：queryEvents 返回事件而非状态，只有拿到事件才更新，否则沿用 lastTop
                if (top != null) lastTop = top
                val blocked = org.json.JSONArray(
                    AppGuardStore.prefs(this@AppGuardService)
                        .getString(KEY_BLOCKED, "[]") ?: "[]"
                )
                val current = lastTop
                if (current != null && current != packageName && isBlocked(current, blocked)) {
                    val intent = Intent(this@AppGuardService, GuardActivity::class.java).apply {
                        putExtra("package", current)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    }
                    startActivity(intent)
                }
            } catch (e: Exception) {
                Log.w("AppGuard", "poll error", e)
            }
            handler.postDelayed(this, 900L)
        }
    }

    private fun isBlocked(pkg: String, arr: org.json.JSONArray): Boolean {
        for (i in 0 until arr.length()) if (arr.optString(i) == pkg) return true
        return false
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(1, buildNotification())
        handler.removeCallbacks(poll)
        handler.post(poll)
        return START_STICKY
    }

    private fun buildNotification(): Notification {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(CHANNEL_ID, "自律守护", NotificationManager.IMPORTANCE_LOW)
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(ch)
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setContentTitle("自律守护中")
            .setContentText("承诺期间正在限制娱乐应用")
            .setOngoing(true)
            .build()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        handler.removeCallbacks(poll)
        super.onDestroy()
    }
}

/** 拦截页：显示在被限制 App 之上。提供「返回桌面」与「我已知晓」。 */
class GuardActivity : android.app.Activity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        val pkg = intent?.getStringExtra("package") ?: ""
        val tv = android.widget.TextView(this).apply {
            text = "当前处于自律承诺期间\n该应用已被限制\n\n如需解除，请回到小成长星完成承诺"
            textSize = 18f
            gravity = android.view.Gravity.CENTER
            setPadding(48, 96, 48, 48)
        }
        val btn = android.widget.Button(this).apply {
            text = "我知道了"
            setOnClickListener { finish() }
        }
        val box = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            addView(tv, android.widget.LinearLayout.LayoutParams(
                android.widget.LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))
            addView(btn, android.widget.LinearLayout.LayoutParams(
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT,
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT))
        }
        setContentView(box)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // 不回到被拦截的 App，回桌面
        val home = Intent(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_HOME) }
        startActivity(home)
    }
}

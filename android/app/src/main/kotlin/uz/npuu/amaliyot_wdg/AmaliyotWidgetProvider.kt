package uz.npuu.amaliyot_wdg

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Bundle
import android.widget.RemoteViews
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.math.max

/**
 * Bosh ekran widgeti — o'lchamga qarab 3 ko'rinish:
 *  kichik (2x2): bugungi davomat + 7 kunlik diagramma
 *  o'rta  (4x2): 6 ta ikonali ko'rsatkich
 *  katta  (4x3+): davomat diagrammasi + 6 ko'rsatkich + xavf ulushi
 * Ma'lumot: Flutter (home_widget) yozadi, ilova yopiq bo'lsa WorkManager o'zi oladi.
 */
class AmaliyotWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        render(ctx)
        enqueue(ctx, now = false)
    }

    override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, newOptions: Bundle) {
        render(ctx) // o'lcham o'zgarganda mos ko'rinishga o'tish
    }

    override fun onEnabled(ctx: Context) = enqueue(ctx, now = true)

    override fun onDisabled(ctx: Context) {
        WorkManager.getInstance(ctx).cancelUniqueWork(PERIODIC)
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        if (intent.action == ACTION_REFRESH) enqueue(ctx, now = true)
    }

    private enum class Size { SMALL, MEDIUM, LARGE }

    companion object {
        const val ACTION_REFRESH = "uz.npuu.amaliyot_wdg.ACTION_REFRESH"
        private const val PERIODIC = "amaliyot_periodic"
        private const val ONCE = "amaliyot_once"
        private const val PREFS = "HomeWidgetPreferences" // home_widget paketi bilan bir xil

        private val MEDIUM_KEYS = listOf("students", "internships", "companies", "attendance", "submissions", "risk")
        private val LARGE_KEYS = listOf("students", "groups", "internships", "companies", "submissions", "risk")

        private val VAL_IDS = mapOf(
            "students" to R.id.val_students, "groups" to R.id.val_groups,
            "internships" to R.id.val_internships, "companies" to R.id.val_companies,
            "attendance" to R.id.val_attendance, "submissions" to R.id.val_submissions,
            "risk" to R.id.val_risk,
        )

        private const val GREEN = 0xFF10B981.toInt()
        private const val RED = 0xFFEF4444.toInt()
        private const val AMBER = 0xFFF59E0B.toInt()
        private const val WHITE = 0xFFF1F5F9.toInt()
        private const val MUTED = 0xFF8A97AD.toInt()

        fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun enqueue(ctx: Context, now: Boolean) {
            val net = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
            val wm = WorkManager.getInstance(ctx)
            wm.enqueueUniquePeriodicWork(
                PERIODIC, ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<AmaliyotUpdateWorker>(30, TimeUnit.MINUTES).setConstraints(net).build()
            )
            if (now) wm.enqueueUniqueWork(
                ONCE, ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<AmaliyotUpdateWorker>().setConstraints(net).build()
            )
        }

        fun render(ctx: Context) {
            val mgr = AppWidgetManager.getInstance(ctx)
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, AmaliyotWidgetProvider::class.java))
            for (id in ids) {
                try {
                    mgr.updateAppWidget(id, build(ctx, mgr.getAppWidgetOptions(id)))
                } catch (_: Exception) { }
            }
        }

        private fun sizeOf(o: Bundle): Triple<Size, Int, Int> {
            // Portret: minWidth = kenglik, maxHeight = balandlik (dp)
            val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 320).takeIf { it > 0 } ?: 320
            val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180).takeIf { it > 0 } ?: 180
            val s = when {
                w < 230 -> Size.SMALL
                h >= 250 -> Size.LARGE
                else -> Size.MEDIUM
            }
            return Triple(s, w, h)
        }

        private fun build(ctx: Context, options: Bundle): RemoteViews {
            val (size, wDp, hDp) = sizeOf(options)
            val layout = when (size) {
                Size.SMALL -> R.layout.amaliyot_widget_small
                Size.MEDIUM -> R.layout.amaliyot_widget
                Size.LARGE -> R.layout.amaliyot_widget_large
            }
            val v = RemoteViews(ctx.packageName, layout)
            val p = prefs(ctx)
            val token = p.getString("token", "") ?: ""
            val json = p.getString("dashboard", null)?.let { runCatching { JSONObject(it) }.getOrNull() }

            // Bosish: umumiy — ilovani ochish, ⟳ — yangilash
            v.setOnClickPendingIntent(R.id.root, PendingIntent.getActivity(
                ctx, 1, Intent(ctx, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            v.setOnClickPendingIntent(R.id.btn_refresh, PendingIntent.getBroadcast(
                ctx, 0, Intent(ctx, AmaliyotWidgetProvider::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))

            if (token.isEmpty() || json == null) {
                v.setTextViewText(R.id.updated, if (token.isEmpty()) "Token kiriting" else "Yuklanmoqda…")
                return v
            }

            val values = HashMap<String, Long?>()
            json.optJSONArray("metrics")?.let { arr ->
                for (i in 0 until arr.length()) {
                    val m = arr.getJSONObject(i)
                    values[m.getString("key")] = if (m.isNull("value")) null else m.getLong("value")
                }
            }
            val att = json.optJSONArray("attendance7")?.let { a ->
                (0 until a.length()).map { if (a.isNull(it)) null else a.getLong(it) }
            } ?: emptyList()
            val students = values["students"] ?: json.optLong("students").takeIf { it > 0 }

            // Holat qatori
            val t = SimpleDateFormat("HH:mm", Locale.US).format(Date(json.optLong("updatedAt")))
            val err = json.optString("error").takeIf { it.isNotEmpty() && it != "null" }
            v.setTextViewText(R.id.updated, if (err != null) "⚠ $t" else t)
            v.setTextColor(R.id.updated, if (err != null) RED else MUTED)

            // Ko'rsatkich kartalari
            val keys = when (size) { Size.MEDIUM -> MEDIUM_KEYS; Size.LARGE -> LARGE_KEYS; else -> emptyList() }
            for (k in keys) {
                val id = VAL_IDS[k] ?: continue
                v.setTextViewText(id, fmt(values[k]))
                v.setTextColor(id, if (k == "risk") AMBER else WHITE)
            }

            // Davomat bloki (kichik va katta)
            if (size != Size.MEDIUM) {
                val today = values["attendance"] ?: att.lastOrNull()
                v.setTextViewText(R.id.hero_value, fmt(today))
                val prev = if (att.size >= 2) att[att.size - 2] else null
                if (today != null && prev != null && prev > 0) {
                    val d = (today - prev) * 100.0 / prev
                    v.setTextViewText(R.id.hero_delta, "${if (d >= 0) "▲" else "▼"} ${pct(kotlin.math.abs(d))} kechaga nisbatan")
                    v.setTextColor(R.id.hero_delta, if (d >= 0) GREEN else RED)
                } else {
                    v.setTextViewText(R.id.hero_delta, "")
                }
                if (size == Size.LARGE) {
                    v.setTextViewText(R.id.hero_sub,
                        if (today != null && students != null && students > 0) "talabalarning ${pct(today * 100.0 / students)}" else "")
                }
                val density = ctx.resources.displayMetrics.density
                val (cw, ch) = when (size) {
                    Size.SMALL -> Pair(wDp - 24, max(40, hDp - 110))
                    else -> Pair(wDp - 24 - 20 - 12 - 120, 64)
                }
                if (att.any { it != null } && cw > 40) {
                    v.setImageViewBitmap(R.id.chart, barChart(att, (cw * density).toInt(), (ch * density).toInt(), density))
                }
            }

            // Xavf ulushi (katta)
            if (size == Size.LARGE) {
                val risk = values["risk"]
                if (risk != null && students != null && students > 0) {
                    val r = risk * 100.0 / students
                    v.setProgressBar(R.id.risk_bar, 1000, (r * 10).toInt().coerceIn(0, 1000), false)
                    v.setTextViewText(R.id.risk_pct, pct(r))
                }
            }
            return v
        }

        /** 7 kunlik davomat ustunlari: bugungi — to'liq yashil, avvalgilar — xira; ostida hafta kunlari */
        private fun barChart(values: List<Long?>, w: Int, h: Int, density: Float): Bitmap {
            val bmp = Bitmap.createBitmap(max(w, 1), max(h, 1), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val labelH = 13 * density
            val chartH = h - labelH
            val n = values.size
            val gap = w * 0.035f
            val bw = (w - gap * (n - 1)) / n
            val maxV = max(1L, values.filterNotNull().maxOrNull() ?: 1L)
            val r = bw * 0.28f

            val track = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x10FFFFFF }
            val bar = Paint(Paint.ANTI_ALIAS_FLAG)
            val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 9 * density
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
            }
            val days = arrayOf("Ya", "Du", "Se", "Ch", "Pa", "Ju", "Sh")
            val cal = Calendar.getInstance()

            for (i in 0 until n) {
                val x = i * (bw + gap)
                c.drawRoundRect(RectF(x, 0f, x + bw, chartH), r, r, track)
                val v = values[i] ?: 0L
                val bh = max(chartH * 0.06f, chartH * v / maxV)
                val last = i == n - 1
                bar.color = if (last) GREEN else 0x8010B981.toInt()
                c.drawRoundRect(RectF(x, chartH - bh, x + bw, chartH), r, r, bar)

                val dayCal = (cal.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, i - (n - 1)) }
                text.color = if (last) WHITE else MUTED
                c.drawText(days[dayCal.get(Calendar.DAY_OF_WEEK) - 1], x + bw / 2, h - 2 * density, text)
            }
            return bmp
        }

        private fun fmt(n: Long?): String =
            n?.toString()?.reversed()?.chunked(3)?.joinToString(" ")?.reversed() ?: "—"

        private fun pct(v: Double): String =
            if (v < 10) String.format(Locale.US, "%.1f%%", v) else String.format(Locale.US, "%.0f%%", v)
    }
}

/** Ilova yopiq bo'lganda ham API'dan ma'lumot oladi (Flutter'dagi api.dart bilan bir xil mantiq). */
class AmaliyotUpdateWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {

    private val base = "https://amaliyot.uznpu.uz/ai/api"

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val p = AmaliyotWidgetProvider.prefs(applicationContext)
        val token = p.getString("token", "") ?: ""
        if (token.isNotEmpty()) {
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val days = (6 downTo 0).map { back ->
                fmt.format(Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -back) }.time)
            }
            val defs = listOf(
                Triple("students", "Talabalar", "/students"),
                Triple("groups", "Guruhlar", "/groups"),
                Triple("internships", "Amaliyotlar", "/internships"),
                Triple("companies", "Amaliyot joylari", "/companies"),
                Triple("attendance", "Bugungi davomat", "/attendance?date=${days.last()}"),
                Triple("submissions", "Topshiriqlar", "/submissions"),
                Triple("risk", "Xavf guruhi", "/reports/risk"),
            )
            var lastError: String? = null
            val results = coroutineScope {
                defs.map { (_, _, path) -> async { runCatching { countOf(get(path, token)) } } }.awaitAll()
            }
            val att = coroutineScope {
                days.map { d -> async { runCatching { countOf(get("/attendance?date=$d", token)) }.getOrNull() } }.awaitAll()
            }
            val arr = JSONArray()
            var ok = 0
            defs.forEachIndexed { i, (k, l, _) ->
                val r = results[i]
                if (r.isSuccess) ok++ else lastError = r.exceptionOrNull()?.message
                arr.put(JSONObject().put("key", k).put("label", l)
                    .put("value", r.getOrNull() ?: JSONObject.NULL).put("warn", k == "risk"))
            }
            if (ok > 0) {
                val attArr = JSONArray().apply { att.forEach { put(it ?: JSONObject.NULL) } }
                p.edit().putString("dashboard", JSONObject()
                    .put("metrics", arr)
                    .put("attendance7", attArr)
                    .put("updatedAt", System.currentTimeMillis())
                    .put("error", JSONObject.NULL).toString()).apply()
            } else if (p.getString("dashboard", null) != null) {
                val o = JSONObject(p.getString("dashboard", "{}")!!).put("error", lastError ?: "Tarmoq xatosi")
                p.edit().putString("dashboard", o.toString()).apply()
            }
        }
        AmaliyotWidgetProvider.render(applicationContext)
        Result.success()
    }

    private fun get(path: String, token: String): Any? {
        val sep = if (path.contains("?")) "&" else "?"
        val conn = URL("$base$path${sep}pageSize=10&compact=1").openConnection() as HttpURLConnection
        conn.requestMethod = "GET"
        conn.connectTimeout = 15000
        conn.readTimeout = 20000
        conn.setRequestProperty("Authorization", "Bearer $token")
        conn.setRequestProperty("X-AI-Client", "AmaliyotWidget")
        conn.setRequestProperty("Accept", "application/json")
        try {
            val code = conn.responseCode
            if (code == 401 || code == 403) throw Exception("Token noto'g'ri")
            if (code !in 200..299) throw Exception("HTTP $code")
            val json = JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
            return if (json.has("data")) json.get("data") else json
        } finally {
            conn.disconnect()
        }
    }

    private fun countOf(d: Any?): Long? = when (d) {
        is JSONArray -> d.length().toLong()
        is JSONObject -> when {
            d.has("total") && d.opt("total") is Number -> d.getLong("total")
            d.optJSONArray("items") != null -> d.getJSONArray("items").length().toLong()
            else -> listOf("count", "atRisk", "risk", "high", "totalStudents")
                .firstOrNull { d.opt(it) is Number }?.let { d.getLong(it) }
        }
        else -> null
    }
}

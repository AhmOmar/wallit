package com.wallit.wallit.backup

import android.content.Context
import android.content.SharedPreferences
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * النسخ الاحتياطي التلقائي: ينسخ ملف قاعدة البيانات لفولدر اختاره المستخدم
 * (على الموبايل أو أي تطبيق تخزين سحابي بيظهر في اختيار الفولدر) حسب الجدول.
 * الإعدادات محفوظة هنا في أندرويد عشان الـ Worker يشتغل في الخلفية من غير Flutter.
 */
object AutoBackup {
    private const val PREFS = "wallit_auto_backup"
    private const val WORK_NAME = "wallit-auto-backup"
    const val FILE_PREFIX = "wallit-auto-"
    const val FILE_EXT = ".wallit"

    fun prefs(ctx: Context): SharedPreferences = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun schedule(p: SharedPreferences) = BackupSchedule(
        p.getString("frequency", BackupSchedule.WEEKLY)!!,
        p.getInt("weekday", Calendar.FRIDAY),
        p.getInt("dayOfMonth", 1),
    )

    /** الإعدادات والحالة لشاشة Flutter. */
    fun config(ctx: Context): Map<String, Any?> {
        val p = prefs(ctx)
        val last = p.getLong("lastRun", 0L)
        val enabled = p.getBoolean("enabled", false)
        return mapOf(
            "enabled" to enabled,
            "folderUri" to p.getString("folderUri", null),
            "folderName" to p.getString("folderName", null),
            "frequency" to p.getString("frequency", BackupSchedule.WEEKLY),
            "weekday" to p.getInt("weekday", Calendar.FRIDAY),
            "dayOfMonth" to p.getInt("dayOfMonth", 1),
            "keep" to p.getInt("keep", 10),
            "lastRun" to if (last == 0L) null else last,
            "lastFile" to p.getString("lastFile", null),
            "lastError" to p.getString("lastError", null),
            "nextRun" to if (enabled) schedule(p).nextRun(Calendar.getInstance(), last).timeInMillis else null,
        )
    }

    fun update(ctx: Context, args: Map<*, *>) {
        prefs(ctx).edit().apply {
            (args["enabled"] as? Boolean)?.let { putBoolean("enabled", it) }
            (args["frequency"] as? String)?.let { putString("frequency", it) }
            (args["weekday"] as? Number)?.let { putInt("weekday", it.toInt()) }
            (args["dayOfMonth"] as? Number)?.let { putInt("dayOfMonth", it.toInt()) }
            (args["keep"] as? Number)?.let { putInt("keep", it.toInt()) }
            (args["dbPath"] as? String)?.let { putString("dbPath", it) }
        }.commit()
        ensureScheduled(ctx)
    }

    fun setFolder(ctx: Context, uri: Uri) {
        val name = DocumentFile.fromTreeUri(ctx, uri)?.name ?: uri.lastPathSegment
        prefs(ctx).edit().putString("folderUri", uri.toString()).putString("folderName", name).remove("lastError").commit()
    }

    /** يشغّل/يوقف الفحص الدوري في الخلفية حسب الإعدادات. */
    fun ensureScheduled(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        if (prefs(ctx).getBoolean("enabled", false)) {
            val req = PeriodicWorkRequestBuilder<BackupWorker>(4, TimeUnit.HOURS).build()
            wm.enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, req)
        } else {
            wm.cancelUniqueWork(WORK_NAME)
        }
    }

    /** يعمل نسخة لو جه ميعادها. يرجع true لو اتعملت نسخة. */
    @Synchronized
    fun runIfDue(ctx: Context): Boolean {
        val p = prefs(ctx)
        if (!p.getBoolean("enabled", false)) return false
        if (!schedule(p).isDue(Calendar.getInstance(), p.getLong("lastRun", 0L))) return false
        runNow(ctx)
        return true
    }

    /** يعمل نسخة دلوقتي. يرمي استثناء برسالة عربية لو فشل، ويسجّلها كآخر خطأ. */
    @Synchronized
    fun runNow(ctx: Context): String {
        val p = prefs(ctx)
        try {
            val name = backupTo(ctx, p)
            p.edit().putLong("lastRun", System.currentTimeMillis()).putString("lastFile", name).remove("lastError").commit()
            return name
        } catch (e: Exception) {
            p.edit().putString("lastError", e.message ?: "تعذر عمل النسخة").commit()
            throw e
        }
    }

    private fun backupTo(ctx: Context, p: SharedPreferences): String {
        val dbPath = p.getString("dbPath", null) ?: throw IllegalStateException("افتح التطبيق مرة الأول")
        val dbFile = File(dbPath)
        if (!dbFile.exists()) throw IllegalStateException("ملف البيانات مش موجود")
        val folderUri = p.getString("folderUri", null) ?: throw IllegalStateException("اختار فولدر النسخ الأول")
        val dir = DocumentFile.fromTreeUri(ctx, Uri.parse(folderUri))
        if (dir == null || !dir.canWrite()) throw IllegalStateException("مش قادر أكتب في الفولدر، اختاره تاني")

        checkpoint(dbPath)
        val stamp = SimpleDateFormat("yyyy-MM-dd_HH-mm", Locale.US).format(System.currentTimeMillis())
        val name = "$FILE_PREFIX$stamp$FILE_EXT"
        dir.findFile(name)?.delete()
        val out = dir.createFile("application/octet-stream", name)
            ?: throw IllegalStateException("مش قادر أعمل ملف في الفولدر")
        try {
            ctx.contentResolver.openOutputStream(out.uri, "w")!!.use { o -> dbFile.inputStream().use { it.copyTo(o) } }
        } catch (e: Exception) {
            out.delete()
            throw IllegalStateException("فشل حفظ النسخة في الفولدر")
        }
        prune(dir, p.getInt("keep", 10))
        return out.name ?: name
    }

    /** يكتب أي تعديلات لسه في ملف WAL جوه الملف الأساسي قبل النسخ. */
    private fun checkpoint(dbPath: String) {
        if (!File("$dbPath-wal").exists()) return
        try {
            SQLiteDatabase.openDatabase(dbPath, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                db.rawQuery("PRAGMA wal_checkpoint(FULL)", null).use { it.moveToFirst() }
            }
        } catch (_: Exception) {
        }
    }

    /** يمسح النسخ التلقائية القديمة ويسيب آخر [keep] نسخة (0 = يسيب الكل). */
    private fun prune(dir: DocumentFile, keep: Int) {
        if (keep <= 0) return
        dir.listFiles()
            .filter { it.isFile && (it.name ?: "").let { n -> n.startsWith(FILE_PREFIX) && n.endsWith(FILE_EXT) } }
            .sortedByDescending { it.name }
            .drop(keep)
            .forEach { it.delete() }
    }
}
